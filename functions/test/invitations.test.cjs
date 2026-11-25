const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { after, test } = require('node:test');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

const projectId = process.env.GCLOUD_PROJECT || 'agape-bb2de';
const app = initializeApp({ projectId });
const auth = getAuth(app);
const db = getFirestore(app);
const createdUids = [];

async function createVerifiedUser(email, role = 'usuario') {
  const user = await auth.createUser({
    email,
    password: 'test-password-123',
    emailVerified: true,
  });
  createdUids.push(user.uid);
  if (role !== 'usuario') {
    await auth.setCustomUserClaims(user.uid, { role });
  }
  await db.collection('users').doc(user.uid).set({
    uid: user.uid,
    email,
    role,
    status: 'activo',
    emailVerified: true,
  });
  return user;
}

async function signIn(email) {
  const response = await fetch(
    `http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email,
        password: 'test-password-123',
        returnSecureToken: true,
      }),
    },
  );
  const body = await response.json();
  assert.equal(response.ok, true, JSON.stringify(body));
  return body.idToken;
}

async function invoke(name, token, data) {
  const response = await fetch(
    `http://127.0.0.1:5001/${projectId}/us-central1/${name}`,
    {
      method: 'POST',
      headers: {
        Authorization: token ? `Bearer ${token}` : '',
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ data }),
    },
  );
  return { statusCode: response.status, body: await response.json() };
}

after(async () => {
  await Promise.all(
    createdUids.map(async (uid) => {
      await auth.deleteUser(uid);
      await db.collection('users').doc(uid).delete();
    }),
  );
  await app.delete();
});

test('staff invitation is email-bound, verified, one-use, and admin-created', async () => {
  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2)}`;
  const adminEmail = `admin-${suffix}@example.test`;
  const inviteeEmail = `invitee-${suffix}@example.test`;
  const otherEmail = `other-${suffix}@example.test`;
  const moderatorEmail = `moderator-${suffix}@example.test`;

  const admin = await createVerifiedUser(adminEmail, 'admin');
  const invitee = await createVerifiedUser(inviteeEmail);
  const otherUser = await createVerifiedUser(otherEmail);
  const moderator = await createVerifiedUser(moderatorEmail, 'moderador');

  const anonymousResult = await invoke('createStaffInvite', null, {
    email: inviteeEmail,
    role: 'moderador',
  });
  assert.equal(anonymousResult.body.error.status, 'UNAUTHENTICATED');

  const moderatorToken = await signIn(moderatorEmail);
  const moderatorResult = await invoke('createStaffInvite', moderatorToken, {
    email: inviteeEmail,
    role: 'admin',
  });
  assert.equal(moderatorResult.body.error.status, 'PERMISSION_DENIED');

  const adminToken = await signIn(adminEmail);
  const created = await invoke('createStaffInvite', adminToken, {
    email: inviteeEmail,
    role: 'moderador',
  });
  assert.equal(created.statusCode, 200);
  const { code } = created.body.result;

  const wrongAccountToken = await signIn(otherEmail);
  const wrongAccount = await invoke('acceptStaffInvite', wrongAccountToken, {
    code,
  });
  assert.equal(wrongAccount.body.error.status, 'PERMISSION_DENIED');

  const inviteeToken = await signIn(inviteeEmail);
  const accepted = await invoke('acceptStaffInvite', inviteeToken, { code });
  assert.equal(accepted.statusCode, 200);
  assert.equal(accepted.body.result.role, 'moderador');
  assert.equal((await auth.getUser(invitee.uid)).customClaims.role, 'moderador');
  assert.equal(
    (await db.collection('users').doc(invitee.uid).get()).data().role,
    'moderador',
  );

  const inviteId = createHash('sha256').update(code).digest('hex');
  const invite = (await db.collection('staffInvites').doc(inviteId).get()).data();
  assert.equal(invite.status, 'accepted');
  assert.equal(Object.hasOwn(invite, 'code'), false);

  const reusedByOther = await invoke('acceptStaffInvite', wrongAccountToken, {
    code,
  });
  assert.equal(reusedByOther.body.error.status, 'PERMISSION_DENIED');

  assert.ok(admin.uid && moderator.uid && otherUser.uid);
});
