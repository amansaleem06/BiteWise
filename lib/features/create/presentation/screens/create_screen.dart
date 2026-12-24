import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/constants/cuisines.dart';
import '../../../../core/utils/locale_currency.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../connect/domain/connect_plan.dart';
import '../../../connect/presentation/widgets/table_plate.dart';
import '../../../feed/domain/entities/post.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../restaurants/domain/entities/restaurant_ref.dart';
import '../../../restaurants/presentation/providers/restaurant_providers.dart';
import '../../../stories/presentation/screens/story_edit_screen.dart';
import '../../data/create_draft_store.dart';
import '../providers/create_post_providers.dart';
import '../widgets/currency_picker_sheet.dart';
import '../widgets/media_picker_grid.dart';
import '../widgets/restaurant_picker_sheet.dart';
import '../widgets/star_rating_input.dart';

/// Compose a post: photos → restaurant → details → publish.
class CreateScreen extends ConsumerStatefulWidget {
  const CreateScreen({super.key, this.plan});

  /// Set when sharing the memory of a Connect visit.
  final ConnectPlan? plan;

  @override
  ConsumerState<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends ConsumerState<CreateScreen> {
  final _dish = TextEditingController();
  final _caption = TextEditingController();
  final _price = TextEditingController();
  final _tags = TextEditingController();
  final _cuisines = <String>{};
  var _pageKind = 'plate';
  DateTime? _promotionExpiresAt;
  var _currency = LocaleCurrency.deviceDefault;
  final _drafts = CreateDraftStore();
  Timer? _draftTimer;
  var _hydrated = false;

  @override
  void initState() {
    super.initState();
    _dish.addListener(_scheduleDraftSave);
    _caption.addListener(_scheduleDraftSave);
    _price.addListener(_scheduleDraftSave);
    _tags.addListener(_scheduleDraftSave);
    final plan = widget.plan;
    if (plan == null) {
      _restoreDraft();
    } else {
      // A shared memory starts clean and leaves the saved draft alone.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(createPostControllerProvider.notifier).setRestaurant(
              RestaurantRef(id: plan.restaurantId, name: plan.restaurantName),
            );
      });
    }
  }

  Future<void> _restoreDraft() async {
    final draft = await _drafts.load();
    if (!mounted || draft == null) {
      _hydrated = true;
      return;
    }
    _dish.text = (draft['dish'] as String?) ?? '';
    _caption.text = (draft['caption'] as String?) ?? '';
    _price.text = (draft['price'] as String?) ?? '';
    _tags.text = (draft['tags'] as String?) ?? '';
    _pageKind = (draft['pageKind'] as String?) ?? 'plate';
    final expiry = DateTime.tryParse((draft['expiresAt'] as String?) ?? '');
    final today = DateUtils.dateOnly(DateTime.now());
    if (expiry != null && !expiry.isBefore(today)) {
      _promotionExpiresAt = expiry;
    }
    final currencyCode = draft['currency'] as String?;
    if (currencyCode != null) {
      _currency = LocaleCurrency.byCode(currencyCode) ?? _currency;
    }
    final cuisines = (draft['cuisines'] as List?)?.whereType<String>() ?? [];
    _cuisines.addAll(cuisines);
    final restaurantId = draft['restaurantId'] as String?;
    final restaurantName = draft['restaurantName'] as String?;
    if (restaurantId != null &&
        restaurantId.isNotEmpty &&
        restaurantName != null) {
      ref.read(createPostControllerProvider.notifier).setRestaurant(
            RestaurantRef(id: restaurantId, name: restaurantName),
          );
    }
    setState(() => _hydrated = true);
  }

  void _scheduleDraftSave() {
    if (!_hydrated) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  Future<void> _saveDraft() async {
    final restaurant = ref.read(createPostControllerProvider).restaurant;
    await _drafts.save({
      'dish': _dish.text,
      'caption': _caption.text,
      'price': _price.text,
      'tags': _tags.text,
      'pageKind': _pageKind,
      'expiresAt': _promotionExpiresAt?.toIso8601String(),
      'currency': _currency.code,
      'cuisines': _cuisines.toList(),
      'restaurantId': restaurant?.id,
      'restaurantName': restaurant?.name,
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _dish.dispose();
    _caption.dispose();
    _price.dispose();
    _tags.dispose();
    super.dispose();
  }

  List<String> _parseTags() {
    final freeform = _tags.text
        .split(RegExp(r'[,#\s]+'))
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty);
    final cuisineTags = _cuisines.map((c) => c.toLowerCase());
    final kindTag = switch (_pageKind) {
      'promo' => 'promo',
      'menu' => 'menu',
      _ => null,
    };
    return {
      ...cuisineTags,
      ...freeform,
      if (kindTag != null) kindTag,
    }.take(12).toList();
  }

  Future<void> _publish() async {
    FocusScope.of(context).unfocus();
    final me = ref.read(currentUserProvider);
    final practice = me != null && me.isBusiness && !me.hasVerifiedBusiness;
    final error = await ref.read(createPostControllerProvider.notifier).submit(
          dishName: _dish.text,
          caption: _caption.text,
          price: double.tryParse(_price.text.replaceAll(',', '.')),
          currencyCode: _currency.code,
          tags: _parseTags(),
          pageKind: PagePostKind.fromKey(_pageKind),
          expiresAt: _promotionExpiresAt,
          plan: widget.plan,
        );
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      _dish.clear();
      _caption.clear();
      _price.clear();
      _tags.clear();
      setState(() {
        _promotionExpiresAt = null;
        _cuisines.clear();
      });
      if (widget.plan == null) await _drafts.clear();
      if (!mounted) return;
      AppSnackbar.success(
        context,
        practice
            ? 'Saved to your practice page'
            : widget.plan != null
                ? 'Posted! We asked ${widget.plan!.otherName(me!.uid)} about the tag.'
                : 'Posted!',
      );
      context.go(practice ? Routes.profile : Routes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(createPostControllerProvider);
    final controller = ref.read(createPostControllerProvider.notifier);
    final me = ref.watch(currentUserProvider);
    final isRestaurantAccount = me?.isBusiness == true;
    final ownedId =
        me?.hasVerifiedBusiness == true ? me?.ownedRestaurantId : null;
    final actingAsPage = isRestaurantAccount && ownedId != null;
    if (actingAsPage && state.restaurant == null) {
      final owned =
          ref.watch(restaurantControllerProvider(ownedId)).valueOrNull;
      if (owned != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          controller.setRestaurant(
            RestaurantRef(
              id: owned.id,
              name: owned.name,
              city: owned.city,
              logoUrl: owned.logoUrl,
            ),
          );
        });
      }
    }
    final plan = widget.plan;
    final restaurantLocked = isRestaurantAccount || plan != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back to Feed',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go(Routes.home),
        ),
        title: Text(
          'Create',
          style: GoogleFonts.fraunces(
            fontWeight: FontWeight.w800,
            fontSize: 26,
            letterSpacing: -0.8,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const SizedBox(height: AppSpacing.sm),
          if (plan != null)
            ListTile(
              leading: TablePlate(imageUrl: plan.restaurantPhotoUrl, size: 48),
              title: Text('Your visit with ${plan.otherName(me?.uid ?? '')}'),
              subtitle: const Text(
                'Their name shows on the post once they say yes.',
              ),
            ),
          if (isRestaurantAccount && !actingAsPage)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Card(
                color: AppColors.accentLight,
                child: const ListTile(
                  title: Text('Practice post'),
                  subtitle: Text(
                    'Saved to your practice page. Only you can see it until your restaurant is verified.',
                  ),
                ),
              ),
            ),
          if (isRestaurantAccount) ...[
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('New post'),
                        selected: _pageKind == 'plate',
                        onSelected: (_) {
                          setState(() => _pageKind = 'plate');
                          _scheduleDraftSave();
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Promotion'),
                        selected: _pageKind == 'promo',
                        onSelected: (_) {
                          setState(() => _pageKind = 'promo');
                          _scheduleDraftSave();
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Menu update'),
                        selected: _pageKind == 'menu',
                        onSelected: (_) {
                          setState(() => _pageKind = 'menu');
                          _scheduleDraftSave();
                        },
                      ),
                      if (actingAsPage)
                        ActionChip(
                          avatar:
                              const Icon(Icons.auto_awesome_outlined, size: 18),
                          label: const Text('Story'),
                          onPressed: () async {
                            final image = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              imageQuality: 90,
                            );
                            if (image == null || !context.mounted) return;
                            await context.push(
                              Routes.storyEdit,
                              extra: StoryEditArgs(image),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    PagePostKind.fromKey(_pageKind).createHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          MediaPickerGrid(
            images: state.images,
            onAddFromGallery: controller.pickImages,
            onAddFromCamera: controller.takePhoto,
            onRemove: controller.removeImage,
            onReorder: controller.reorderImages,
          ),
          if (state.images.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                0,
              ),
              child: Text(
                'Press and hold a photo to reorder.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionLabel('Tag restaurant'),
                Text(
                  isRestaurantAccount && !actingAsPage || plan != null
                      ? '${plan == null ? 'Your' : 'The'} restaurant is added for you.'
                      : restaurantLocked
                          ? 'Publishes as ${state.restaurant?.name ?? 'the restaurant page'} — diners see the business, not your personal name.'
                          : state.rating != null
                              ? 'Required when you add a rating. Your name stays on the post; the restaurant can show it in Mentions.'
                              : 'Optional. Tagging a restaurant keeps your name on the post and lists it in their Mentions — not as a page post.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.primaryLight,
                    child: Icon(
                      Icons.storefront_outlined,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  title: Text(
                    state.restaurant?.name ??
                        (isRestaurantAccount
                            ? me?.businessName ?? 'Your restaurant'
                            : 'Tag a restaurant (optional)'),
                    style: state.restaurant == null
                        ? theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          )
                        : theme.textTheme.titleMedium,
                  ),
                  trailing: restaurantLocked
                      ? const Icon(Icons.lock_outline_rounded)
                      : state.restaurant == null
                          ? const Icon(Icons.chevron_right_rounded)
                          : IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => controller.setRestaurant(null),
                            ),
                  onTap: restaurantLocked
                      ? null
                      : () async {
                          final restaurant =
                              await RestaurantPickerSheet.show(context);
                          if (restaurant != null) {
                            controller.setRestaurant(restaurant);
                            _scheduleDraftSave();
                          }
                        },
                ),
                const Divider(),
                const SizedBox(height: AppSpacing.sm),
                const _SectionLabel('Dish'),
                TextField(
                  controller: _dish,
                  decoration: InputDecoration(
                    hintText: _pageKind == 'menu'
                        ? 'What changed — e.g. New summer truffle pizza'
                        : _pageKind == 'promo'
                            ? 'Optional — e.g. 2-for-1 Margherita'
                            : 'Optional — e.g. Truffle mushroom pizza',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: AppSpacing.md),
                const _SectionLabel('Caption'),
                TextField(
                  controller: _caption,
                  decoration: InputDecoration(
                    hintText: _pageKind == 'promo'
                        ? 'What’s the offer — or leave blank'
                        : _pageKind == 'menu'
                            ? 'Tell diners what is new on the menu'
                            : 'Explain the feeling — or leave blank',
                  ),
                  maxLines: 4,
                  maxLength: 2200,
                  textCapitalization: TextCapitalization.sentences,
                ),
                if (_pageKind == 'promo') ...[
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(_promotionExpiresAt == null
                        ? 'Add optional expiry date'
                        : 'Expires ${MaterialLocalizations.of(context).formatMediumDate(_promotionExpiresAt!)}'),
                    onPressed: () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _promotionExpiresAt ??
                            now.add(const Duration(days: 7)),
                        firstDate: DateTime(now.year, now.month, now.day),
                        lastDate: DateTime(now.year + 2),
                      );
                      if (picked != null) {
                        setState(() => _promotionExpiresAt = picked);
                        _scheduleDraftSave();
                      }
                    },
                  ),
                  if (_promotionExpiresAt != null)
                    TextButton(
                      onPressed: () {
                        setState(() => _promotionExpiresAt = null);
                        _scheduleDraftSave();
                      },
                      child: const Text('Remove expiry date'),
                    ),
                ],
                const SizedBox(height: AppSpacing.sm),
                // A restaurant cannot rate its own food.
                if (!isRestaurantAccount) ...[
                  const _SectionLabel('Rate dish'),
                  Text(
                    'Optional. If you rate, tag a restaurant first.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  StarRatingInput(
                    value: state.rating,
                    onChanged: controller.setRating,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                _SectionLabel(isRestaurantAccount ? 'Price' : 'Price paid'),
                Text(
                  isRestaurantAccount
                      ? 'Optional. Pick the currency you charge in.'
                      : 'Optional. Pick the currency you paid in.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _price,
                        decoration: InputDecoration(
                          hintText: '0',
                          prefixText: '${_currency.symbol} ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      flex: 2,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        onTap: () async {
                          final picked = await CurrencyPickerSheet.show(
                            context,
                            selected: _currency,
                          );
                          if (picked != null) {
                            setState(() => _currency = picked);
                            _scheduleDraftSave();
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Currency',
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _currency.menuLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon(
                                Icons.expand_more_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const _SectionLabel('Cuisine'),
                const SizedBox(height: AppSpacing.xxs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final cuisine in Cuisines.all)
                      FilterChip(
                        label: Text(cuisine),
                        selected: _cuisines.contains(cuisine),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _cuisines.add(cuisine);
                            } else {
                              _cuisines.remove(cuisine);
                            }
                          });
                          _scheduleDraftSave();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const _SectionLabel('More tags'),
                TextField(
                  controller: _tags,
                  decoration: const InputDecoration(
                    hintText: 'pizza datenight spicy',
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                if (state.isSubmitting) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: state.progress > 0 ? state.progress : null,
                      minHeight: 6,
                      backgroundColor: AppColors.primaryLight,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: Text(
                      'Uploading ${(state.progress * 100).round()}%…',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                AppButton(
                  label: isRestaurantAccount && !actingAsPage
                      ? 'Save to practice page'
                      : 'Publish',
                  isLoading: state.isSubmitting,
                  onPressed: state.canSubmit ? _publish : null,
                ),
                if (!state.canSubmit && !state.isSubmitting) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    state.submitBlockedReason ??
                        'Add at least one photo to publish.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.fraunces(
        fontWeight: FontWeight.w700,
        fontSize: 18,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}
