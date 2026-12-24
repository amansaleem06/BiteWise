// Firestore emulator only (FIRESTORE_EMULATOR_HOST must be set). Run after `npm run build`.
const assert = require('node:assert/strict');
if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run this against the Firestore emulator.');

// Record the storage folders that would be cleared instead of calling Storage.
const deletedPrefixes = [];
const storagePath = require.resolve('firebase-admin/storage');
require.cache[storagePath] = {
  id: storagePath, filename: storagePath, loaded: true,
  exports: { getStorage: () => ({ bucket: () => ({
    deleteFiles: async ({ prefix }) => { deletedPrefixes.push(prefix); },
  }) }) },
};

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
initializeApp({ projectId: 'demo-tastewise-tests' });
const db = getFirestore();
const { deleteAccountData } = require('../lib/account_deletion.js');

async function main() {
  const exists = async (path) => (await db.doc(path).get()).exists;
  const seed = {
    'users/gone': { displayName: 'Gone' },
    'users/gone/private/nutrition': { heightCm: 170 },
    'users/gone/aiPlans/plan': { goal: 'x' },
    'users/gone/tokens/t': {},
    'publicProfiles/gone': { displayName: 'Gone' },
    'users/stays/private/nutrition': { heightCm: 180 },
    'posts/theirs': { authorId: 'gone', authorName: 'Gone', caption: 'hi', media: [{ url: 'u' }] },
    'posts/other': { authorId: 'stays', caption: 'keep', commentCount: 2, latestCommentAuthor: 'Gone', latestCommentText: 'bye' },
    'posts/other/comments/a': { authorId: 'gone', text: 'bye' },
    'posts/other/comments/b': { authorId: 'stays', text: 'keep' },
    'stories/theirs': { authorId: 'gone' },
    'stories/theirs/comments/c': { authorId: 'stays', text: 'nice' },
    'stories/other': { authorId: 'stays', commentCount: 1 },
    'stories/other/comments/d': { authorId: 'gone', text: 'yum' },
    'chats/gone_stays': {
      participants: ['gone', 'stays'],
      participantInfo: { gone: { name: 'Gone', photoUrl: 'p' }, stays: { name: 'Stays' } },
      lastMessage: { senderId: 'gone', text: 'secret' },
    },
    'chats/gone_stays/messages/1': { senderId: 'gone', text: 'secret' },
    'chats/gone_stays/messages/2': { senderId: 'stays', text: 'mine' },
    'connects/gone_stays_cafe': { members: ['gone', 'stays'], fromId: 'gone', toId: 'stays' },
    'tagRequests/tagged': { authorId: 'stays', companionId: 'gone' },
    'posts/tagged': { authorId: 'stays', caption: 'us', companionId: 'gone', companionName: 'Gone', tableMembers: ['stays', 'gone'] },
    'reservations/active': { userId: 'gone', userName: 'Gone', note: 'allergy', status: 'confirmed' },
    'reservations/past': { userId: 'gone', userName: 'Gone', note: null, status: 'completed' },
  };
  await Promise.all(Object.entries(seed).map(([path, data]) => db.doc(path).set(data)));

  await deleteAccountData('gone');

  for (const path of [
    'users/gone', 'users/gone/private/nutrition', 'users/gone/aiPlans/plan',
    'users/gone/tokens/t', 'publicProfiles/gone', 'posts/other/comments/a',
    'stories/theirs', 'stories/theirs/comments/c', 'stories/other/comments/d',
    'chats/gone_stays/messages/1', 'connects/gone_stays_cafe', 'tagRequests/tagged',
  ]) assert.equal(await exists(path), false, `${path} should be deleted`);
  for (const path of [
    'users/stays/private/nutrition', 'posts/theirs', 'posts/other/comments/b',
    'stories/other', 'chats/gone_stays/messages/2',
  ]) assert.equal(await exists(path), true, `${path} should be kept`);

  const get = async (path) => (await db.doc(path).get()).data();
  const post = await get('posts/theirs');
  assert.equal(post.authorName, 'Deleted user');
  assert.equal(post.caption, '');
  assert.equal((await get('posts/other')).latestCommentText, undefined);
  assert.equal((await get('stories/other')).commentCount, 0);
  assert.deepEqual(await get('posts/tagged'), { authorId: 'stays', caption: 'us' });
  const chat = await get('chats/gone_stays');
  assert.equal(chat.participantInfo.gone.name, 'Deleted user');
  assert.equal(chat.participantInfo.stays.name, 'Stays');
  assert.equal(chat.lastMessage.text, 'Message deleted');
  const active = await get('reservations/active');
  assert.deepEqual([active.status, active.userName, active.note], ['cancelled', 'Deleted user', null]);
  assert.equal((await get('reservations/past')).status, 'completed');
  assert.deepEqual(deletedPrefixes.sort(), [
    'avatars/gone/', 'chats/gone_stays/gone/', 'stories/gone/', 'users/gone/',
  ]);

  await deleteAccountData('gone'); // Safe to run twice.
  console.log('Account deletion checks passed.');
}

main().catch((e) => { console.error(e); process.exitCode = 1; });
