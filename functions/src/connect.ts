/**
 * Connect: after a planned visit, ask both people to share the memory.
 *
 * Invites, answers and tags are written by the app under the security rules,
 * so Connect works without this function; only the reminder depends on it.
 */
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";

const db = () => getFirestore();

const HOUR = 60 * 60 * 1000;

/** Asks once per plan, from two hours to two days after the planned time. */
export async function askHowItWas(now = Date.now()): Promise<number> {
  const plans = await db()
    .collection("connects")
    .where("status", "==", "accepted")
    .where("proposedAt", ">=", Timestamp.fromMillis(now - 48 * HOUR))
    .where("proposedAt", "<=", Timestamp.fromMillis(now - 2 * HOUR))
    .get();

  let asked = 0;
  for (const plan of plans.docs) {
    const sent = await db().runTransaction(async (tx) => {
      const current = (await tx.get(plan.ref)).data();
      if (!current || current.status !== "accepted" || current.followUpSentAt) {
        return false;
      }
      tx.update(plan.ref, { followUpSentAt: FieldValue.serverTimestamp() });
      for (const [uid, otherId, otherName] of [
        [current.fromId, current.toId, current.toName],
        [current.toId, current.fromId, current.fromName],
      ]) {
        tx.create(db().collection(`users/${uid}/notifications`).doc(), {
          type: "connect",
          actorId: otherId,
          actorName: otherName,
          actorPhotoUrl: null,
          postId: null,
          postMediaUrl: null,
          connectId: plan.id,
          text: `and you had a plan at ${current.restaurantName}. How was it?`,
          read: false,
          createdAt: FieldValue.serverTimestamp(),
        });
      }
      return true;
    });
    if (sent) asked++;
  }
  return asked;
}

export const sendConnectFollowUps = onSchedule("every 60 minutes", async () => {
  await askHowItWas();
});
