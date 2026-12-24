// Run after deploying privacy rules. Dry-run unless --apply is supplied.
// Preserves files and stories while retiring bearer download links.
const { initializeApp, applicationDefault, getApps } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');

if (getApps().length === 0) {
  initializeApp({ credential: applicationDefault(), projectId: 'bitewise-1d266' });
}

async function main() {
  const apply = process.argv.includes('--apply');
  const db = getFirestore();
  let count = 0;
  for await (const document of db.collection('stories').stream()) {
    const story = document.data();
    const url = new URL(story.mediaUrl);
    let bucket;
    let object;
    if (url.protocol === 'gs:') {
      bucket = url.hostname;
      object = decodeURIComponent(url.pathname.slice(1));
    } else {
      const match = url.pathname.match(/^\/v0\/b\/([^/]+)\/o\/(.+)$/);
      if (!match || url.hostname !== 'firebasestorage.googleapis.com') {
        throw new Error('Unrecognized media location for ' + document.id);
      }
      bucket = match[1];
      object = decodeURIComponent(match[2]);
    }
    if (!object.startsWith('stories/' + story.authorId + '/')) {
      throw new Error('Unexpected story media owner for ' + document.id);
    }
    // Restrict migration to this production project's existing buckets.
    if (!['bitewise-1d266.appspot.com', 'bitewise-1d266.firebasestorage.app'].includes(bucket)) {
      throw new Error('Unexpected storage bucket');
    }
    const file = getStorage().bucket(bucket).file(object);
    if (!(await file.exists())[0]) continue;
    let restaurantId = null;
    if (story.asRestaurantId) {
      const restaurant = await db.doc('restaurants/' + story.asRestaurantId).get();
      if (restaurant.data()?.ownerId === story.authorId) {
        restaurantId = story.asRestaurantId;
      }
    }
    if (apply) {
      await file.setMetadata({
        metadata: {
          firebaseStorageDownloadTokens: null,
          asRestaurantId: restaurantId,
        },
      });
    }
    count++;
  }
  console.log((apply ? 'Secured ' : 'Would secure ') + count + ' story media files.');
}

module.exports = { main };
if (require.main === module) {
  main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
  });
}
