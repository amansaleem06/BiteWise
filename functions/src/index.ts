/**
 * BiteWise Cloud Functions entry point.
 *
 * Modules:
 *  - counters:        all denormalized counts (likes, comments, follows,
 *                     post counts, restaurant rating aggregates)
 *  - denormalization: profile identity sync to recent posts
 *  - trending:        hourly time-decayed trending scores
 */
import { initializeApp } from "firebase-admin/app";

initializeApp();

export {
  onPostLikeWritten,
  onPostCommentWritten,
  onRestaurantFollowerWritten,
  onUserFollowingWritten,
  onPostCreatedFn,
  onPostDeletedFn,
} from "./counters";

export { onUserProfileUpdated } from "./denormalization";

export { computeTrendingScores } from "./trending";

// Like/comment/follow notification docs are created by the Flutter client
// so the in-app bell works without waiting on function deploy. Keep only
// the FCM fan-out for push delivery.
export { onNotificationPush } from "./notifications";

export { onChatMessagePush } from "./messaging";

export {
  onReservationStatusChanged,
  onReservationRequested,
} from "./reservations";

export { sendConnectFollowUps } from "./connect";

export { onAuthUserDeleted } from "./account_deletion";

export { onClaimRequestApproved } from "./claims";

export { resolveReport } from "./moderation";
