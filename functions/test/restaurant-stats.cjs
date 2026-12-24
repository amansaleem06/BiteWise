// Firestore emulator only (FIRESTORE_EMULATOR_HOST must be set). Run after `npm run build`.
const assert = require('node:assert/strict');
if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run this against the Firestore emulator.');
process.env.GCLOUD_PROJECT = 'demo-tastewise-tests';
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
initializeApp({ projectId: 'demo-tastewise-tests' });
const db = getFirestore();
const { onPostCreatedFn, onPostDeletedFn } = require('../lib/counters.js');

const id = 'stats-cafe';
const stats = async () => {
  const d = (await db.doc(`restaurants/${id}`).get()).data();
  return [d.postCount, d.ratingCount, d.ratingSum, d.ratingAvg];
};
async function add(postId, rating) {
  const ref = db.doc(`posts/${postId}`);
  await ref.set({ authorId: 'stats-author', restaurantId: id, rating });
  await onPostCreatedFn.run({ data: await ref.get(), params: { postId } });
}
async function remove(postId) {
  const ref = db.doc(`posts/${postId}`);
  const before = await ref.get();
  await ref.delete();
  await onPostDeletedFn.run({ data: before, params: { postId } });
}

async function main() {
  // Totals inflated by the old double count.
  await db.doc(`restaurants/${id}`).set({ postCount: 6, ratingCount: 4, ratingSum: 20, ratingAvg: 5 });
  await db.doc('users/stats-author').set({ postCount: 0 });

  await add('stats-1', 4);
  assert.deepEqual(await stats(), [1, 1, 4, 4], 'one post counts once and old totals are corrected');
  await Promise.all([add('stats-2', 5), add('stats-3', null)]);
  assert.deepEqual(await stats(), [3, 2, 9, 4.5], 'posts at the same time are all counted');
  assert.equal((await db.doc('users/stats-author').get()).data().postCount, 3);

  // An app on 1.0.1 or older adds its own count before the server runs.
  await db.doc(`restaurants/${id}`).update({ postCount: 4, ratingCount: 3, ratingSum: 12 });
  await add('stats-4', 3);
  assert.deepEqual(await stats(), [4, 3, 12, 4], 'an older app does not cause a double count');

  for (const n of [1, 2, 4]) await remove(`stats-${n}`);
  assert.deepEqual(await stats(), [1, 0, 0, null], 'deleting removes each post once');
  console.log('Restaurant totals checks passed.');
}
main().catch((e) => { console.error(e); process.exitCode = 1; });
