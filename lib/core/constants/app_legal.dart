/// Public URLs for App Store / Play Store legal disclosures.
///
/// Hosted via GitHub Pages from `/docs` (see NO_MAC_RELEASE.md).
abstract final class AppLegal {
  static const termsVersion = '2026-09-21';
  static const _pagesBase = 'https://amansaleem06.github.io/BiteWise';

  static const privacyPolicyUrl = '$_pagesBase/privacy.html';
  static const termsOfServiceUrl = '$_pagesBase/terms.html';
  static const supportUrl = '$_pagesBase/support.html';
  static const supportEmail = 'tastewise2026@gmail.com';
  static const supportMailto =
      'mailto:tastewise2026@gmail.com?subject=TasteBump%20support';

  static const privacyPolicyMarkdown = '''
# Privacy Policy

**Last updated:** December 24, 2026

TasteBump ("we", "our") helps you discover restaurants and share food experiences. This policy explains what we collect and why.

## Information we collect
- **Account data:** name, email, profile photo, bio.
- **Content you create:** posts, photos, stories, comments, ratings, messages (including photos and voice notes), and reservations.
- **Food preferences:** dietary preferences you choose, and any nutrition details (such as height, weight, or goals) you saved in an earlier version of the app.
- **Location:** when you allow it, to show nearby restaurants on the map.
- **Device data:** push notification tokens and basic diagnostics needed to run the app.

## How we use information
- Provide authentication, feeds, messaging, reservations, and notifications.
- Check that photos you add to a post show food, using Google's Gemini AI.
- Improve reliability and prevent abuse.
- Comply with law when required.

## Sharing
We use trusted processors such as Google Firebase (Auth, Firestore, Storage, Messaging) and Google Maps. When you publish a post, smaller copies of its photos are sent to Google's Gemini AI service, which checks that they show food. We do not sell your personal information.

## Your choices
- Update or remove profile content in the app.
- Revoke location, camera, or notification permission in system settings.
- **Delete your account** anytime under Profile → Settings → Delete account. This removes your login, profile, saved food and nutrition details, stories, comments, and messages you sent. Shared posts are anonymized.

## Contact
Questions about privacy or support: tastewise2026@gmail.com
''';

  static const termsOfServiceMarkdown = '''
# Terms of Service

**Last updated:** August 10, 2026

By creating an account, signing in, or continuing to use TasteBump, you agree to these Terms of Use / End User License Agreement (EULA).

## Eligibility
You must be able to form a binding contract in your country. If you are under 13 (or the digital-consent age where you live), you may not use the app.

## Your account
You are responsible for your login and for content you post. Do not share your password. You may delete your account at any time in Settings.

## Acceptable use
TasteBump has zero tolerance for objectionable content or abusive users. Do not post illegal, hateful, harassing, sexually explicit, threatening, or infringing content. Do not spam, scrape, or attempt to disrupt TasteBump. You can report content or block another user from a post, profile, or chat. We review reports and may remove content or suspend accounts that violate these terms.

## Content license
You keep ownership of your content. You grant TasteBump a non-exclusive license to host and display it so the service can function. You can remove content or delete your account to stop ongoing display of personal profile data.

## Reservations & third parties
Restaurant availability and reservation outcomes depend on restaurant partners. Maps and location features depend on Google Maps / device location services.

## Disclaimers
TasteBump is provided “as is.” We do not guarantee uninterrupted service or the accuracy of user-generated restaurant content.

## Termination
We may suspend accounts that violate these terms. You may stop using TasteBump and delete your account at any time.

## Contact
Support and legal: tastewise2026@gmail.com
''';
}
