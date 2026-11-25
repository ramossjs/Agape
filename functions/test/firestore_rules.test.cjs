const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {
  after,
  before,
  beforeEach,
  test,
} = require('node:test');
const {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  serverTimestamp,
  setLogLevel,
  updateDoc,
} = require('firebase/firestore');

setLogLevel('silent');

const projectId = process.env.GCLOUD_PROJECT || 'agape-bb2de';
const rules = fs.readFileSync(
  path.resolve(__dirname, '../../firestore.rules'),
  'utf8',
);
let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId,
    firestore: { rules },
  });
});

after(async () => {
  await environment.cleanup();
});

beforeEach(async () => {
  await environment.clearFirestore();
});

async function seedInstitutionalAccount(uid, emailVerified = true) {
  await environment.withSecurityRulesDisabled(async (context) => {
    await context.firestore().doc(`users/${uid}`).set({
      uid,
      role: 'restaurante',
      status: 'pendiente_revision',
      emailVerified,
      reviewReason: '',
    });
  });
}

function reviewUpdate(uid, status, reason = '') {
  return updateDoc(doc(environment.authenticatedContext(
    uid,
    { role: 'admin', email_verified: true },
  ).firestore(), 'users/restaurant-1'), {
    status,
    reviewStatus: status === 'activo' ? 'aprobado' : 'rechazado',
    reviewedBy: uid,
    reviewedAt: serverTimestamp(),
    reviewReason: reason,
    updatedAt: serverTimestamp(),
  });
}

test('verified institutional account can be approved by an admin only', async () => {
  await seedInstitutionalAccount('restaurant-1');

  await assertSucceeds(reviewUpdate('admin-1', 'activo'));

  let account;
  await environment.withSecurityRulesDisabled(async (context) => {
    account = await getDoc(context.firestore().doc('users/restaurant-1'));
  });
  assert.equal(account.data().status, 'activo');
  assert.equal(account.data().reviewStatus, 'aprobado');
});

test('moderators and account owners cannot change review metadata', async () => {
  await seedInstitutionalAccount('restaurant-1');

  const moderator = environment.authenticatedContext('moderator-1', {
    role: 'moderador',
    email_verified: true,
  }).firestore();
  await assertFails(
    updateDoc(doc(moderator, 'users/restaurant-1'), {
      status: 'activo',
      reviewStatus: 'aprobado',
    }),
  );

  const owner = environment.authenticatedContext('restaurant-1', {
    email_verified: true,
  }).firestore();
  await assertFails(
    updateDoc(doc(owner, 'users/restaurant-1'), {
      status: 'activo',
      reviewStatus: 'aprobado',
      reviewedBy: 'restaurant-1',
    }),
  );
});

test('admins cannot approve unverified accounts or change their role', async () => {
  await seedInstitutionalAccount('restaurant-1', false);

  await assertFails(reviewUpdate('admin-1', 'activo'));

  const admin = environment.authenticatedContext('admin-1', {
    role: 'admin',
    email_verified: true,
  }).firestore();
  await assertFails(
    updateDoc(doc(admin, 'users/restaurant-1'), {
      role: 'admin',
      status: 'activo',
    }),
  );
});

test('admin rejection requires a reason and records the reviewer', async () => {
  await seedInstitutionalAccount('restaurant-1', false);

  await assertFails(reviewUpdate('admin-1', 'rechazado'));
  await assertSucceeds(
    reviewUpdate('admin-1', 'rechazado', 'Falta el documento sanitario.'),
  );
});
