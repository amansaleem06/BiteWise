/**
 * Cascade cleanup when a Firebase Auth user is deleted.
 *
 * The client deletes Auth + best-effort personal Firestore data. This trigger
 * finishes server-side cleanup clients cannot safely do (posts, storage, etc.).
 */
import { FieldValue, getFirestore, Query } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import * as functions from "firebase-functions/v1";

const db = () => getFirestore();

async function deleteQueryBatch(
  query: Query,
  batchSize = 300,
): Promise<void> {
  const snap = await query.limit(batchSize).get();
  if (snap.empty) return;

  const batch = db().batch();
  for (const doc of snap.docs) {
    batch.delete(doc.ref);
  }
  await batch.commit();

  if (snap.size >= batchSize) {
    await deleteQueryBatch(query, batchSize);
  }
}

/** Deletes the profile and everything stored under it, nutrition included. */
async function deleteProfile(uid: string): Promise<void> {
  await db().recursiveDelete(db().doc(`users/${uid}`));
  await db().doc(`publicProfiles/${uid}`).delete();
}

async function deleteStories(uid: string): Promise<void> {
  const stories = await db()
    .collection("stories")
    .where("authorId", "==", uid)
    .get();
  for (const story of stories.docs) {
    await db().recursiveDelete(story.ref);
  }
}

/** Removes comments and any copy of them shown as a post's preview. */
async function deleteComments(uid: string): Promise<void> {
  const comments = await db()
    .collectionGroup("comments")
    .where("authorId", "==", uid)
    .get();
  for (const comment of comments.docs) {
    const parent = comment.ref.parent.parent;
    const text = comment.data().text;
    await comment.ref.delete();
    if (!parent) continue;
    await db().runTransaction(async (tx) => {
      const snap = await tx.get(parent);
      if (!snap.exists) return;
      const data = snap.data() ?? {};
      const updates: Record<string, unknown> = {};
      // Post counts are recalculated by the comment trigger; stories have none.
      if (parent.parent.id === "stories") {
        updates.commentCount = Math.max(0, Number(data.commentCount ?? 0) - 1);
      }
      if (text && data.latestCommentText === text) {
        updates.latestCommentAuthor = FieldValue.delete();
        updates.latestCommentText = FieldValue.delete();
      }
      if (Object.keys(updates).length > 0) tx.update(parent, updates);
    });
  }
}

/** Removes sent messages and their files; the other person keeps their own. */
async function deleteSentMessages(uid: string): Promise<void> {
  const chats = await db()
    .collection("chats")
    .where("participants", "array-contains", uid)
    .get();
  for (const chat of chats.docs) {
    await deleteQueryBatch(
      chat.ref.collection("messages").where("senderId", "==", uid),
    );
    const updates: Record<string, unknown> = {
      [`participantInfo.${uid}`]: { name: "Deleted user", photoUrl: null },
    };
    if (chat.data().lastMessage?.senderId === uid) {
      updates["lastMessage.text"] = "Message deleted";
    }
    await chat.ref.update(updates);
    await deleteFiles(`chats/${chat.id}/${uid}/`);
  }
}

/** Keeps the restaurant's booking record without the guest's details. */
async function anonymizeReservations(uid: string): Promise<void> {
  const reservations = await db()
    .collection("reservations")
    .where("userId", "==", uid)
    .get();
  for (const reservation of reservations.docs) {
    const { status } = reservation.data();
    await reservation.ref.update({
      userId: "deleted",
      userName: "Deleted user",
      userPhotoUrl: null,
      note: null,
      ...(status === "pending" || status === "confirmed"
        ? { status: "cancelled", updatedAt: FieldValue.serverTimestamp() }
        : {}),
    });
  }
}

async function anonymizePosts(uid: string): Promise<void> {
  const posts = await db()
    .collection("posts")
    .where("authorId", "==", uid)
    .limit(300)
    .get();

  if (posts.empty) return;

  const batch = db().batch();
  for (const doc of posts.docs) {
    batch.update(doc.ref, {
      authorId: "deleted",
      authorName: "Deleted user",
      authorPhotoUrl: null,
      caption: "",
      companionId: FieldValue.delete(),
      companionName: FieldValue.delete(),
      tableMembers: FieldValue.delete(),
    });
  }
  await batch.commit();

  if (posts.size >= 300) {
    await anonymizePosts(uid);
  }
}

/** Deletes Connect plans and tag requests, and untags friends' posts. */
async function deleteConnects(uid: string): Promise<void> {
  const requests = db().collection("tagRequests");
  await deleteQueryBatch(
    db().collection("connects").where("members", "array-contains", uid),
  );
  await deleteQueryBatch(requests.where("companionId", "==", uid));
  await deleteQueryBatch(requests.where("authorId", "==", uid));
  const tagged = await db()
    .collection("posts")
    .where("companionId", "==", uid)
    .get();
  for (const post of tagged.docs) {
    await post.ref.update({
      companionId: FieldValue.delete(),
      companionName: FieldValue.delete(),
      tableMembers: FieldValue.delete(),
    });
  }
}

async function deleteFiles(prefix: string): Promise<void> {
  await getStorage().bucket().deleteFiles({ prefix, force: true });
}

/** Runs every step even if one fails, then reports the failures. */
export async function deleteAccountData(uid: string): Promise<void> {
  const steps: Record<string, Promise<void>> = {
    profile: deleteProfile(uid),
    posts: anonymizePosts(uid),
    stories: deleteStories(uid),
    comments: deleteComments(uid),
    messages: deleteSentMessages(uid),
    reservations: anonymizeReservations(uid),
    connects: deleteConnects(uid),
    avatarFiles: deleteFiles(`avatars/${uid}/`),
    storyFiles: deleteFiles(`stories/${uid}/`),
    otherFiles: deleteFiles(`users/${uid}/`),
  };
  const names = Object.keys(steps);
  const results = await Promise.allSettled(Object.values(steps));
  const failed = results.flatMap((result, i) => {
    if (result.status === "fulfilled") return [];
    console.error(`Account deletion step failed: ${names[i]}`, result.reason);
    return [names[i]];
  });
  if (failed.length > 0) {
    throw new Error(`Account deletion incomplete: ${failed.join(", ")}`);
  }
}

export const onAuthUserDeleted = functions
  .runWith({ timeoutSeconds: 540 })
  .auth.user()
  .onDelete((user) => deleteAccountData(user.uid));
