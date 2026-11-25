const {
  applicationDefault,
  getApps,
  initializeApp,
} = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { FieldValue, getFirestore } = require('firebase-admin/firestore');

function parseArguments(args) {
  let email;
  let projectId;
  for (let index = 0; index < args.length; index += 1) {
    if (args[index] === '--project') {
      projectId = args[index + 1];
      index += 1;
    } else if (!email) {
      email = args[index];
    } else {
      throw new Error(`Argumento desconocido: ${args[index]}`);
    }
  }
  if (!email || !projectId) {
    throw new Error(
      'Uso: npm run bootstrap-admin -- <correo-verificado> --project <firebase-project-id>',
    );
  }
  return { email: email.trim().toLowerCase(), projectId };
}

async function main() {
  const { email, projectId } = parseArguments(process.argv.slice(2));
  const app = initializeApp({
    credential: applicationDefault(),
    projectId,
  });
  const auth = getAuth(app);
  const db = getFirestore(app);
  const user = await auth.getUserByEmail(email);
  if (!user.emailVerified) {
    throw new Error('El correo debe estar verificado antes del bootstrap.');
  }

  const profileRef = db.collection('users').doc(user.uid);
  const profile = await profileRef.get();
  if (!profile.exists || profile.data()?.status !== 'activo') {
    throw new Error('Se requiere un perfil Usuario verificado y activo.');
  }
  if (!['usuario', 'cliente'].includes(profile.data()?.role)) {
    throw new Error('El perfil inicial debe ser Usuario (o Cliente heredado).');
  }

  const bootstrapRef = db.doc('system/staffBootstrap');
  const alreadyComplete = await db.runTransaction(async (transaction) => {
    const [bootstrap, existingAdmins] = await Promise.all([
      transaction.get(bootstrapRef),
      transaction.get(db.collection('users').where('role', '==', 'admin').limit(1)),
    ]);
    if (bootstrap.exists) {
      const state = bootstrap.data();
      if (state?.uid === user.uid && state?.status === 'complete') {
        return true;
      }
      if (state?.uid !== user.uid || state?.status !== 'pending') {
        throw new Error('El bootstrap inicial ya fue utilizado.');
      }
      return false;
    }
    if (!existingAdmins.empty) {
      throw new Error('Ya existe un perfil administrador; bootstrap cancelado.');
    }

    transaction.create(bootstrapRef, {
      uid: user.uid,
      email,
      status: 'pending',
      startedAt: FieldValue.serverTimestamp(),
    });
    return false;
  });

  if (alreadyComplete) {
    console.log(`El bootstrap de ${email} ya estaba completado.`);
    await app.delete();
    return;
  }

  await auth.setCustomUserClaims(user.uid, {
    ...user.customClaims,
    role: 'admin',
  });
  await profileRef.set(
    {
      role: 'admin',
      status: 'activo',
      emailVerified: true,
      privilegedRoleUpdatedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    },
    { merge: true },
  );
  await bootstrapRef.update({
    status: 'complete',
    completedAt: FieldValue.serverTimestamp(),
  });

  console.log(`Bootstrap de administrador completado para ${email}.`);
  await app.delete();
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : error);
  return Promise.all(
    getApps().map(async (app) => {
      try {
        await app.delete();
      } catch (cleanupError) {
        console.error('No se pudo cerrar el cliente de Firebase:', cleanupError);
      }
    }),
  ).finally(() => {
    process.exitCode = 1;
  });
});
