// Firestore emulator only (FIRESTORE_EMULATOR_HOST must be set). Run after `npm run build`.
const assert = require('node:assert/strict');
if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run this against the Firestore emulator.');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
initializeApp({ projectId: 'demo-tastewise-tests' });
const db = getFirestore();
const { askHowItWas } = require('../lib/connect.js');

async function main() {
  const now = Date.now();
  const plan = (id, hoursAgo, status) => db.doc(`connects/${id}`).set({
    members: [`${id}-a`, `${id}-b`], fromId: `${id}-a`, toId: `${id}-b`,
    fromName: 'Ana', toName: 'Ben', restaurantName: 'Cafe', status,
    proposedAt: Timestamp.fromMillis(now - hoursAgo * 3600000),
  });
  await Promise.all([
    plan('due', 3, 'accepted'), plan('now', 1, 'accepted'), plan('old', 80, 'accepted'),
    plan('done', 3, 'completed'), plan('open', 3, 'pending'),
  ]);
  const alerts = async (uid) =>
    (await db.collection(`users/${uid}/notifications`).get()).docs.map((d) => d.data());

  assert.equal(await askHowItWas(now), 1);
  const [ana] = await alerts('due-a');
  assert.deepEqual(
    [ana.type, ana.actorName, ana.connectId, ana.text],
    ['connect', 'Ben', 'due', 'and you had a plan at Cafe. How was it?'],
  );
  assert.equal((await alerts('due-b'))[0].actorName, 'Ana');
  for (const id of ['now', 'old', 'done', 'open']) assert.equal((await alerts(`${id}-a`)).length, 0, id);

  assert.equal(await askHowItWas(now), 0, 'asks only once');
  assert.equal((await alerts('due-a')).length, 1);
  console.log('Connect follow-up checks passed.');
}
main().catch((e) => { console.error(e); process.exitCode = 1; });
