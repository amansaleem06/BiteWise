import 'package:image_picker/image_picker.dart';

import '../../../connect/domain/connect_plan.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../restaurants/domain/entities/restaurant_ref.dart';
import '../../../../core/services/places_search_service.dart';

/// Contract for composing and publishing a post.
abstract interface class CreatePostRepository {
  /// Prefix search over restaurant names already in Firestore.
  Future<List<RestaurantRef>> searchRestaurants(String query);

  /// Creates a minimal unclaimed restaurant document so the post has a real
  /// restaurantId to anchor to. Owners can claim it later.
  Future<RestaurantRef> createRestaurantStub(String name);

  /// Upserts a restaurant from a Google Places suggestion (by placeId).
  Future<RestaurantRef> upsertRestaurantFromPlace(PlaceSuggestion place);

  /// Uploads media then writes the post document.
  ///
  /// With a [plan], the friend from that plan is asked before the post names
  /// them, and the plan is marked as shared.
  Future<void> publishPost({
    required List<XFile> images,
    RestaurantRef? restaurant,
    String? dishName,
    required String caption,
    double? rating,
    double? price,
    String? currencyCode,
    required List<String> tags,
    bool asRestaurantPage = false,
    PagePostKind pageKind = PagePostKind.plate,
    DateTime? expiresAt,
    ConnectPlan? plan,
    void Function(double progress)? onProgress,
  });
}
