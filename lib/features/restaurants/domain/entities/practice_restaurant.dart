import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../auth/domain/entities/app_user.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../reservations/domain/entities/reservation.dart';
import 'claim_status.dart';
import 'restaurant.dart';

/// Id the restaurant screens use for the owner's private practice page.
const practiceRestaurantId = 'practice';

/// Whether [id] belongs to something on the practice page: the page itself, a
/// practice post, or an example booking or review.
bool isPracticeId(String? id) =>
    id != null && (id == practiceRestaurantId || id.startsWith('practice-'));

/// A restaurant page only its owner can see.
///
/// Every restaurant account has one until its restaurant is verified, so all
/// owner tools work from sign-up without a public page that could pose as a
/// real restaurant. Guests, bookings and reviews on it are examples.
class PracticeRestaurant {
  PracticeRestaurant({
    required this.owner,
    required this.data,
    DateTime? now,
  }) : _now = now ?? DateTime.now();

  final AppUser owner;

  /// The saved practice document. Empty for a new account.
  final Map<String, dynamic> data;
  final DateTime _now;

  String? _text(String key) {
    final value = (data[key] as String?)?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  Map<String, dynamic> _map(String key) =>
      (data[key] as Map?)?.cast<String, dynamic>() ?? const {};

  String get name {
    final business = owner.businessName?.trim() ?? '';
    return _text('name') ?? (business.isEmpty ? 'Your restaurant' : business);
  }

  Restaurant get restaurant {
    final reviewRatings = [for (final review in reviews) review.rating ?? 0];
    return Restaurant(
      id: practiceRestaurantId,
      name: name,
      ownerId: owner.uid,
      claimStatus: (owner.pendingClaimRestaurantId?.isNotEmpty ?? false)
          ? ClaimStatus.pending
          : ClaimStatus.unclaimed,
      description: _text('description'),
      city: _text('city'),
      address: _text('address') ?? owner.businessAddress,
      phone: _text('phone') ?? owner.businessPhone,
      website: _text('website'),
      menuNotes: _text('menuNotes'),
      logoUrl: _text('logoUrl'),
      coverUrl: _text('coverUrl'),
      cuisines:
          (data['cuisines'] as List?)?.whereType<String>().toList() ?? const [],
      guestFeedMode: GuestFeedMode.fromKey(data['guestFeedMode'] as String?),
      ratingCount: reviewRatings.length,
      ratingSum: reviewRatings.fold(0, (total, rating) => total + rating),
    );
  }

  /// Posts, offers and menu updates the owner saved, newest first.
  List<Post> get pagePosts {
    final saved = (data['posts'] as List?)?.whereType<Map<dynamic, dynamic>>();
    final posts = [
      for (final raw in saved ?? const <Map<dynamic, dynamic>>[])
        Post(
          id: raw['id'] as String? ?? 'practice-post',
          authorId: owner.uid,
          authorName: name,
          restaurantId: practiceRestaurantId,
          restaurantName: name,
          asRestaurantId: practiceRestaurantId,
          pageKind: PagePostKind.fromKey(raw['pageKind'] as String?),
          dishName: raw['dishName'] as String?,
          caption: raw['caption'] as String? ?? '',
          media: [
            for (final url in (raw['photos'] as List?) ?? const <dynamic>[])
              if (url is String) PostMedia(url: url, type: MediaType.image),
          ],
          createdAt: (raw['createdAt'] as Timestamp?)?.toDate(),
          expiresAt: (raw['expiresAt'] as Timestamp?)?.toDate(),
        ),
    ];
    return posts.reversed.toList();
  }

  /// Example posts from guests who tagged the restaurant.
  List<Post> get taggedPosts {
    final choices = _map('tags');
    return [
      for (final (id, guest, caption) in const [
        ('practice-tag-1', 'Mia (example)', 'Best pasta in town tonight!'),
        ('practice-tag-2', 'Leo (example)', 'Birthday dinner with friends.'),
      ])
        _guestPost(
          id,
          guest,
          caption,
          shown: choices[id] == 'show',
          hidden: choices[id] == 'hide',
        ),
    ];
  }

  /// Example reviews to practise replying to.
  List<Post> get reviews => [
        _guestPost(
          'practice-review-1',
          'Sara (example)',
          'Lovely evening and friendly staff.',
          rating: 5,
        ),
        _guestPost(
          'practice-review-2',
          'Tom (example)',
          'Great food, but we waited a while for the bill.',
          rating: 3.5,
        ),
      ];

  Post _guestPost(
    String id,
    String guest,
    String caption, {
    double? rating,
    bool shown = false,
    bool hidden = false,
  }) =>
      Post(
        id: id,
        authorId: id,
        authorName: guest,
        restaurantId: practiceRestaurantId,
        restaurantName: name,
        media: const [],
        caption: caption,
        rating: rating,
        mentionApproved: shown,
        mentionHidden: hidden,
        createdAt: _now,
      );

  /// Example bookings with the answers the owner gave them.
  List<Reservation> get bookings {
    final answers = _map('bookings');
    return [
      for (final (id, guest, party, days, hour, note) in const [
        ('practice-booking-1', 'Anna (example)', 2, 1, 19, 'Window table'),
        ('practice-booking-2', 'Ben (example)', 4, 2, 20, null),
        ('practice-booking-3', 'Clara (example)', 6, 4, 18, 'Nut allergy'),
      ])
        Reservation(
          id: id,
          restaurantId: practiceRestaurantId,
          restaurantName: name,
          userId: id,
          userName: guest,
          partySize: party,
          dateTime: DateTime(_now.year, _now.month, _now.day + days, hour),
          note: note,
          status: ReservationStatus.fromKey(answers[id] as String?),
        ),
    ];
  }

  String? replyTo(String reviewId) => _map('replies')[reviewId] as String?;

  /// Whether the owner filled in anything worth copying to a verified page.
  bool get hasDetails => const [
        'description',
        'website',
        'phone',
        'menuNotes',
        'logoUrl',
        'coverUrl',
      ].any((key) => _text(key) != null);
}
