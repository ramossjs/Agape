import { createHash, randomBytes } from 'node:crypto';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import {
  FieldValue,
  Timestamp,
  getFirestore,
} from 'firebase-admin/firestore';
import {
  HttpsError,
  onCall,
  type CallableRequest,
} from 'firebase-functions/v2/https';

initializeApp();

const db = getFirestore();
const auth = getAuth();
const publicRoles = ['usuario', 'cliente', 'restaurante', 'banco'];
const staffRoles = ['admin', 'moderador'];
const inviteLifetimeMs = 48 * 60 * 60 * 1000;
const recentAuthLifetimeSeconds = 5 * 60;

function hashInviteCode(code: string): string {
  return createHash('sha256').update(code).digest('hex');
}

async function requireAdministrator(
  request: CallableRequest<unknown>,
): Promise<string> {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Debes iniciar sesión.');
  }

  if (
    request.auth?.token.email_verified !== true ||
    request.auth.token.role !== 'admin'
  ) {
    throw new HttpsError(
      'permission-denied',
      'Se requiere una cuenta admin verificada.',
    );
  }

  const authTime = Number(request.auth.token.auth_time);
  if (
    !Number.isFinite(authTime) ||
    Math.floor(Date.now() / 1000) - authTime > recentAuthLifetimeSeconds
  ) {
    throw new HttpsError(
      'failed-precondition',
      'Vuelve a iniciar sesión antes de gestionar invitaciones.',
    );
  }

  const profile = await db.collection('users').doc(uid).get();
  if (profile.data()?.role !== 'admin' || profile.data()?.status !== 'activo') {
    throw new HttpsError('permission-denied', 'El perfil no tiene rol admin activo.');
  }

  return uid;
}

export const createStaffInvite = onCall(async (request) => {
  const createdBy = await requireAdministrator(request);
  const email =
    typeof request.data?.email === 'string'
      ? request.data.email.trim().toLowerCase()
      : '';
  const role = request.data?.role;

  if (
    email.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) ||
    typeof role !== 'string' ||
    !staffRoles.includes(role)
  ) {
    throw new HttpsError('invalid-argument', 'Correo o rol de invitación inválido.');
  }

  try {
    const existing = await auth.getUserByEmail(email);
    if (staffRoles.includes(String(existing.customClaims?.role ?? ''))) {
      throw new HttpsError(
        'already-exists',
        'Ese correo ya tiene acceso de administrador o moderador.',
      );
    }
  } catch (error) {
    if (
      error instanceof HttpsError ||
      (error as { code?: string }).code !== 'auth/user-not-found'
    ) {
      throw error;
    }
  }

  const code = randomBytes(32).toString('base64url');
  const inviteId = hashInviteCode(code);
  const inviteRef = db.collection('staffInvites').doc(inviteId);
  const auditRef = db.collection('staffAudit').doc();
  const expiresAt = Timestamp.fromMillis(Date.now() + inviteLifetimeMs);

  await db.runTransaction(async (transaction) => {
    transaction.create(inviteRef, {
      email,
      role,
      status: 'pending',
      createdBy,
      createdAt: FieldValue.serverTimestamp(),
      expiresAt,
    });
    transaction.create(auditRef, {
      action: 'invite-created',
      email,
      role,
      actorUid: createdBy,
      inviteId,
      createdAt: FieldValue.serverTimestamp(),
    });
  });

  return {
    code,
    email,
    role,
    expiresAt: expiresAt.toDate().toISOString(),
  };
});

export const acceptStaffInvite = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Inicia sesión con el correo invitado.');
  }

  const code =
    typeof request.data?.code === 'string' ? request.data.code.trim() : '';
  if (code.length < 40 || code.length > 64) {
    throw new HttpsError('invalid-argument', 'El código de invitación no es válido.');
  }

  const account = await auth.getUser(uid);
  const email = account.email?.trim().toLowerCase();
  if (!account.emailVerified || !email) {
    throw new HttpsError(
      'failed-precondition',
      'Verifica primero el correo de la cuenta invitada.',
    );
  }

  const inviteId = hashInviteCode(code);
  const inviteRef = db.collection('staffInvites').doc(inviteId);
  const profileRef = db.collection('users').doc(uid);
  const role = await db.runTransaction(async (transaction) => {
    const [inviteSnapshot, profileSnapshot] = await Promise.all([
      transaction.get(inviteRef),
      transaction.get(profileRef),
    ]);
    if (!inviteSnapshot.exists) {
      throw new HttpsError('not-found', 'La invitación no existe o ya no es válida.');
    }

    const invite = inviteSnapshot.data()!;
    if (invite.email !== email) {
      throw new HttpsError(
        'permission-denied',
        'La invitación fue emitida para otro correo.',
      );
    }
    if (!staffRoles.includes(invite.role)) {
      throw new HttpsError('failed-precondition', 'El rol de invitación no es válido.');
    }

    if (invite.status === 'accepted' && invite.acceptedUid === uid) {
      return invite.role as string;
    }
    if (invite.status === 'processing' && invite.acceptedUid === uid) {
      return invite.role as string;
    }
    if (invite.status !== 'pending') {
      throw new HttpsError(
        'failed-precondition',
        'La invitación ya fue utilizada o no está disponible.',
      );
    }
    if (
      !(invite.expiresAt instanceof Timestamp) ||
      invite.expiresAt.toMillis() <= Date.now()
    ) {
      throw new HttpsError('deadline-exceeded', 'La invitación ha vencido.');
    }

    const profile = profileSnapshot.data();
    if (
      !profileSnapshot.exists ||
      profile?.status !== 'activo' ||
      !publicRoles.includes(String(profile?.role ?? ''))
    ) {
      throw new HttpsError(
        'failed-precondition',
        'Necesitas una cuenta pública verificada y activa para aceptar la invitación.',
      );
    }

    transaction.update(inviteRef, {
      status: 'processing',
      acceptedUid: uid,
      processingAt: FieldValue.serverTimestamp(),
    });
    return invite.role as string;
  });

  await auth.setCustomUserClaims(uid, {
    ...account.customClaims,
    role,
  });

  const auditRef = db.collection('staffAudit').doc();
  await db.runTransaction(async (transaction) => {
    const inviteSnapshot = await transaction.get(inviteRef);
    const invite = inviteSnapshot.data();
    if (
      !inviteSnapshot.exists ||
      invite?.acceptedUid !== uid ||
      !['processing', 'accepted'].includes(String(invite?.status))
    ) {
      throw new HttpsError(
        'failed-precondition',
        'No se pudo completar la invitación; contacta a un administrador.',
      );
    }

    if (invite.status === 'accepted') return;

    transaction.update(profileRef, {
      role,
      status: 'activo',
      emailVerified: true,
      privilegedRoleUpdatedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    transaction.update(inviteRef, {
      status: 'accepted',
      acceptedAt: FieldValue.serverTimestamp(),
    });
    transaction.create(auditRef, {
      action: 'invite-accepted',
      email,
      role,
      actorUid: uid,
      inviteId,
      createdAt: FieldValue.serverTimestamp(),
    });
  });

  return { role };
});
