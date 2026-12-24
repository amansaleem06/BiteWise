/**
 * Counter maintenance for denormalized counts. The mobile client updates post
 * like/comment counts with each edge write; these triggers reconcile the
 * aggregate rather than incrementing it a second time.
 */
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import {
  onDocumentCreated,
  onDocumentDeleted,
  onDocumentWritten,
} from "firebase-functions/v2/firestore";

const db = () => getFirestore();

/** Reconcile the count because the mobile client also updates it atomically. */
export const onPostLikeWritten = onDocumentWritten(
  "posts/{postId}/likes/{uid}",
  async (event) => {
    const before = event.data?.before.exists ?? false;
    const after = event.data?.after.exists ?? false;
    if (before === after) return;
    const post = db().doc(`posts/${event.params.postId}`);
    const aggregate = await post.collection("likes").count().get();
    await post
      .update({ likeCount: aggregate.data().count })
      .catch(() => undefined); // post may have been deleted
  },
);

/** Reconcile the count because the mobile client also updates it atomically. */
export const onPostCommentWritten = onDocumentWritten(
  "posts/{postId}/comments/{commentId}",
  async (event) => {
    const before = event.data?.before.exists ?? false;
    const after = event.data?.after.exists ?? false;
    if (before === after) return;
    const post = db().doc(`posts/${event.params.postId}`);
    const aggregate = await post.collection("comments").count().get();
    await post
      .update({ commentCount: aggregate.data().count })
      .catch(() => undefined);
  },
);

/** restaurants/{restaurantId}/followers/{uid} → restaurants.followerCount */
export const onRestaurantFollowerWritten = onDocumentWritten(
  "restaurants/{restaurantId}/followers/{uid}",
  async (event) => {
    const before = event.data?.before.exists ?? false;
    const after = event.data?.after.exists ?? false;
    if (before === after) return;
    await db()
      .doc(`restaurants/${event.params.restaurantId}`)
      .update({ followerCount: FieldValue.increment(after ? 1 : -1) })
      .catch(() => undefined);
  },
);

/**
 * users/{uid}/following/{targetUid} is the canonical follow edge the client
 * writes. This trigger mirrors the reverse edge (followers) and maintains
 * both counters, making a follow a single client write.
 */
export const onUserFollowingWritten = onDocumentWritten(
  "users/{uid}/following/{targetUid}",
  async (event) => {
    const before = event.data?.before.exists ?? false;
    const after = event.data?.after.exists ?? false;
    if (before === after) return;

    const { uid, targetUid } = event.params;
    const batch = db().batch();
    const followerRef = db().doc(`users/${targetUid}/followers/${uid}`);

    if (after) {
      batch.set(followerRef, { createdAt: FieldValue.serverTimestamp() });
      batch.update(db().doc(`users/${uid}`), {
        followingCount: FieldValue.increment(1),
      });
      batch.update(db().doc(`users/${targetUid}`), {
        followerCount: FieldValue.increment(1),
      });
    } else {
      batch.delete(followerRef);
      batch.update(db().doc(`users/${uid}`), {
        followingCount: FieldValue.increment(-1),
      });
      batch.update(db().doc(`users/${targetUid}`), {
        followerCount: FieldValue.increment(-1),
      });
    }
    await batch.commit().catch(() => undefined);
  },
);

/**
 * Post lifecycle: author postCount, plus restaurant postCount and ratings.
 */
export const onPostCreatedFn = onDocumentCreated(
  "posts/{postId}",
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    await Promise.all([
      changeAuthorPostCount(data.authorId, 1),
      recomputeRestaurantStats(data.restaurantId),
    ]);
  },
);

export const onPostDeletedFn = onDocumentDeleted(
  "posts/{postId}",
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    await Promise.all([
      changeAuthorPostCount(data.authorId, -1),
      recomputeRestaurantStats(data.restaurantId),
    ]);

    await db().doc(`tagRequests/${event.params.postId}`).delete();

    // Clean up subcollections (likes + comments) in pages.
    const postRef = db().doc(`posts/${event.params.postId}`);
    for (const sub of ["likes", "comments"]) {
      // eslint-disable-next-line no-constant-condition
      while (true) {
        const page = await postRef.collection(sub).limit(200).get();
        if (page.empty) break;
        const cleanup = db().batch();
        page.docs.forEach((d) => cleanup.delete(d.ref));
        await cleanup.commit();
        if (page.size < 200) break;
      }
    }
  },
);

async function changeAuthorPostCount(
  authorId: unknown,
  change: number,
): Promise<void> {
  if (typeof authorId !== "string" || !authorId) return;
  // The author may have deleted their account.
  await db()
    .doc(`users/${authorId}`)
    .update({ postCount: FieldValue.increment(change) })
    .catch(() => undefined);
}

/**
 * Counts the restaurant's posts and ratings from the posts themselves. App
 * versions up to 1.0.1 also add to these totals, so incrementing here would
 * count a post twice. Counting again also corrects totals already inflated.
 */
export async function recomputeRestaurantStats(
  restaurantId: unknown,
): Promise<void> {
  if (typeof restaurantId !== "string" || !restaurantId) return;
  const ref = db().doc(`restaurants/${restaurantId}`);
  const posts = db()
    .collection("posts")
    .where("restaurantId", "==", restaurantId)
    .select("rating");
  await db().runTransaction(async (tx) => {
    const [restaurant, snap] = await Promise.all([tx.get(ref), tx.get(posts)]);
    if (!restaurant.exists) return;
    const ratings = snap.docs
      .map((doc) => doc.get("rating"))
      .filter((rating): rating is number => typeof rating === "number");
    const ratingSum = ratings.reduce((sum, rating) => sum + rating, 0);
    tx.update(ref, {
      postCount: snap.size,
      ratingSum,
      ratingCount: ratings.length,
      ratingAvg: ratings.length > 0
        ? Math.round((ratingSum / ratings.length) * 100) / 100
        : null,
    });
  });
}
