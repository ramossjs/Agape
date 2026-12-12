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
  GeoPoint,
  getDoc,
  serverTimestamp,
  setLogLevel,
  setDoc,
  writeBatch,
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

test('publications accept an omitted weight and reject more than five images', async () => {
  await environment.withSecurityRulesDisabled(async (context) => {
    await context.firestore().doc('users/publisher-1').set({
      uid: 'publisher-1',
      role: 'usuario',
      status: 'activo',
    });
  });

  const firestore = environment.authenticatedContext('publisher-1', {
    email_verified: true,
  }).firestore();
  const offer = {
    ownerUid: 'publisher-1',
    publisherRole: 'usuario',
    status: 'donation',
    name: 'Alimentos',
    category: 'Panadería',
    units: '1 caja',
    allergens: 'Ninguno',
    storage: 'Refrigerado',
    address: 'Punto de retiro',
    kg: 0,
    price: 0,
    original: 0,
    imageUrls: [
      'https://example.com/image-1.jpg',
      'https://example.com/image-2.jpg',
      'https://example.com/image-3.jpg',
      'https://example.com/image-4.jpg',
      'https://example.com/image-5.jpg',
    ],
    approximateLocation: new GeoPoint(0.29, -0.07),
  };

  await assertSucceeds(setDoc(doc(firestore, 'offers/offer-valid'), offer));
  await assertFails(
    setDoc(doc(firestore, 'offers/offer-too-many-images'), {
      ...offer,
      imageUrls: [...offer.imageUrls, 'https://example.com/image-6.jpg'],
    }),
  );
});

async function seedChatAccountsAndOffer() {
  await environment.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await firestore.doc('users/seller-1').set({
      uid: 'seller-1',
      role: 'restaurante',
      status: 'activo',
    });
    await firestore.doc('users/buyer-1').set({
      uid: 'buyer-1',
      role: 'usuario',
      status: 'activo',
    });
    await firestore.doc('offers/offer-1').set({
      ownerUid: 'seller-1',
      status: 'donation',
    });
  });
}

function chatData() {
  return {
    offerId: 'offer-1',
    offerName: 'Pan del día',
    offerImageUrl: '',
    buyerUid: 'buyer-1',
    sellerUid: 'seller-1',
    buyerName: 'Persona compradora',
    sellerName: 'Panadería',
    participantUids: ['buyer-1', 'seller-1'],
    lastMessage: '',
    lastMessageBy: '',
    lastMessageId: '',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

test('claims create chats and delivery requires the publisher to submit the code', async () => {
  await seedChatAccountsAndOffer();
  const buyerDb = environment.authenticatedContext('buyer-1', {
    email_verified: true,
  }).firestore();
  const sellerDb = environment.authenticatedContext('seller-1', {
    email_verified: true,
  }).firestore();
  const outsiderDb = environment.authenticatedContext('outsider-1', {
    email_verified: true,
  }).firestore();

  const chatRef = doc(buyerDb, 'chats/offer-1_buyer-1');
  await assertSucceeds(getDoc(chatRef));
  await assertFails(getDoc(doc(outsiderDb, 'chats/offer-1_buyer-1')));
  const claimWithoutChat = writeBatch(buyerDb);
  claimWithoutChat.update(doc(buyerDb, 'offers/offer-1'), {
    status: 'claimed',
    reservedBy: 'buyer-1',
    operationId: 'operation-without-chat',
    updatedAt: serverTimestamp(),
  });
  claimWithoutChat.set(doc(buyerDb, 'operations/operation-without-chat'), {
    offerId: 'offer-1',
    code: '123456',
    kind: 'donation',
    price: 0,
    status: 'pending',
    requesterUid: 'buyer-1',
    publisherUid: 'seller-1',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  await assertFails(claimWithoutChat.commit());

  const claimBatch = writeBatch(buyerDb);
  claimBatch.update(doc(buyerDb, 'offers/offer-1'), {
    status: 'claimed',
    reservedBy: 'buyer-1',
    operationId: 'operation-1',
    updatedAt: serverTimestamp(),
  });
  claimBatch.set(doc(buyerDb, 'operations/operation-1'), {
    offerId: 'offer-1',
    code: '123456',
    kind: 'donation',
    price: 0,
    status: 'pending',
    requesterUid: 'buyer-1',
    publisherUid: 'seller-1',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  claimBatch.set(chatRef, chatData());
  await assertSucceeds(claimBatch.commit());
  await assertSucceeds(getDoc(doc(sellerDb, 'chats/offer-1_buyer-1')));
  await assertFails(getDoc(doc(outsiderDb, 'chats/offer-1_buyer-1')));

  const batch = writeBatch(buyerDb);
  const messageRef = doc(chatRef, 'messages/message-1');
  batch.set(messageRef, {
    senderUid: 'buyer-1',
    text: '¿A qué hora puedo recoger?',
    createdAt: serverTimestamp(),
  });
  batch.update(chatRef, {
    lastMessage: '¿A qué hora puedo recoger?',
    lastMessageBy: 'buyer-1',
    lastMessageId: 'message-1',
    updatedAt: serverTimestamp(),
  });
  await assertSucceeds(batch.commit());

  const invalidDelivery = writeBatch(sellerDb);
  invalidDelivery.update(doc(sellerDb, 'operations/operation-1'), {
    status: 'delivered',
    submittedCode: '000000',
    updatedAt: serverTimestamp(),
  });
  invalidDelivery.update(doc(sellerDb, 'offers/offer-1'), {
    status: 'delivered',
    updatedAt: serverTimestamp(),
  });
  await assertFails(invalidDelivery.commit());
  assert.equal(
    (await getDoc(doc(sellerDb, 'operations/operation-1'))).data().status,
    'pending',
  );
  assert.equal(
    (await getDoc(doc(sellerDb, 'offers/offer-1'))).data().status,
    'claimed',
  );

  const validDelivery = writeBatch(sellerDb);
  validDelivery.update(doc(sellerDb, 'operations/operation-1'), {
    status: 'delivered',
    submittedCode: '123456',
    updatedAt: serverTimestamp(),
  });
  validDelivery.update(doc(sellerDb, 'offers/offer-1'), {
    status: 'delivered',
    updatedAt: serverTimestamp(),
  });
  await assertSucceeds(validDelivery.commit());
  assert.equal(
    (await getDoc(doc(sellerDb, 'operations/operation-1'))).data().status,
    'delivered',
  );
  assert.equal(
    (await getDoc(doc(sellerDb, 'offers/offer-1'))).data().status,
    'delivered',
  );

  await assertSucceeds(getDoc(doc(sellerDb, 'chats/offer-1_buyer-1/messages/message-1')));
  await assertFails(
    setDoc(doc(outsiderDb, 'chats/offer-1_buyer-1/messages/forbidden'), {
      senderUid: 'outsider-1',
      text: 'No soy participante',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(sellerDb, 'chats/offer-1_buyer-1/messages/message-1'), {
      text: 'Mensaje editado',
    }),
  );
  await assertFails(
    updateDoc(doc(outsiderDb, 'chats/offer-1_buyer-1'), {
      participantUids: ['outsider-1'],
    }),
  );
});
