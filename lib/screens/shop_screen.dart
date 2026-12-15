import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:quotation/widgets/subscribe_flow.dart';
import 'package:quotation/ads/interstitial_ads.dart';
import 'package:quotation/data/billing_controller.dart';
import 'package:quotation/data/character_art_insets.dart';
import 'package:quotation/data/character_controller.dart';
import 'package:quotation/data/home_widget_sync.dart';
import 'package:quotation/data/user_profile_sync.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quotation/data/auth_controller.dart';
import 'package:quotation/data/membership_controller.dart';
import 'package:quotation/data/my_character_controller.dart';
import 'package:quotation/data/sunflower_seeds_controller.dart';
import 'package:quotation/screens/my_character_edit_screen.dart';
import 'package:quotation/screens/person_crop_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quotation/l10n/app_strings.dart';
import 'package:quotation/l10n/locale_controller.dart';
import 'package:quotation/theme/app_colors.dart';
import 'package:quotation/theme/app_palette.dart';
import 'package:quotation/theme/app_theme.dart';
import 'package:quotation/theme/visual_style_controller.dart';
import 'package:quotation/widgets/app_pixel_icon.dart';
import 'package:quotation/widgets/hamfoot_icon.dart';
import 'package:quotation/widgets/sign_in_flow.dart';
import 'package:quotation/widgets/sunflower_icon.dart';
import 'package:quotation/widgets/subscription_terms.dart';
import 'package:quotation/widgets/character_art.dart';

class ShopScreen extends StatefulWidget {
  const ShopScreen({
    super.key,
    this.asSettings = false,
    this.pickForRoomSelectedId,
  });

  /// Opened from the home character. The title reads as character settings.
  final bool asSettings;

  /// Opened from the widget decorator: picking returns the character via
  /// Navigator.pop instead of changing the main-screen character. The value
  /// is the room's current character, shown as selected.
  final String? pickForRoomSelectedId;

  bool get _pickForRoom => pickForRoomSelectedId != null;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  bool _busy = false;

  /// A 내 햄찌 failure the user has already seen and moved on from.
  String? _seenMineProblem;
  CharacterGroup _group = CharacterGroup.female;

  @override
  void initState() {
    super.initState();
    unawaited(InterstitialAds.preload());
    unawaited(billingController.loadPackPrices());
    unawaited(billingController.loadSeedPrices());
  }

  /// The store's price for this country (via RevenueCat), or null until it
  /// has loaded. Never a made-up price.
  String? _seedPrice(SunflowerSeedPack pack) =>
      billingController.seedPrice(pack);

  String _packPrice(CharacterPack pack) =>
      billingController.packPrice(pack) ?? '…';

  /// Confirms and buys the whole [pack] once with a store purchase (owned
  /// forever, separate from premium). Single characters use seeds instead.
  Future<void> _buyPack(CharacterPack pack) async {
    final t = AppStrings.current;
    // Never ask to buy without the real store price on screen.
    if (billingController.packPrice(pack) == null) {
      unawaited(billingController.loadPackPrices());
      _toast(t.billingError('not_found'));
      return;
    }
    final name = t.characterPackName(pack.id);
    final price = _packPrice(pack);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.shopPackBuyTitle(name), style: AppTheme.body),
        content: Text(
          t.shopPackBuyBody(pack.characterIds.length, price),
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.togetherCheerCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.shopPackBuy(price)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (!await suggestSignInBeforePurchase(context) || !mounted) return;
    final code = await billingController.buyPack(pack);
    if (!mounted) return;
    if (code != null) {
      _toast(t.billingError(code));
      return;
    }
    if (characterController.ownsPack(pack)) _toast(t.shopPackBought(name));
  }

  /// The character and one button that spends [cost] seeds on it.
  /// Returns 'seeds', 'premium' (the small subscription line), or null.
  Future<String?> _showSeedUnlockSheet(AppCharacter character, int cost) {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final t = AppStrings.current;
        final accent = context.palette.accent;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            0,
            24,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 132,
                child: characterImage(
                  character.assetPath,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                  isAntiAlias: false,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => Navigator.pop(context, 'seeds'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SunflowerIcon(size: 20),
                    const SizedBox(width: 6),
                    Text(
                      t.shopSeedsOpenButton(cost),
                      style: AppTheme.body.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (character.pack == null)
                _PremiumLine(onTap: () => Navigator.pop(context, 'premium')),
            ],
          ),
        );
      },
    );
  }

  /// [forCharacter]: opened from a locked character, so the sheet says what
  /// the seeds are for. Returns 'premium' when its subscription line was
  /// tapped.
  Future<String?> _showSeedTopUp({AppCharacter? forCharacter}) async {
    unawaited(billingController.loadSeedPrices());
    if (!mounted) return null;
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final t = AppStrings.current;
        final accent = context.palette.accent;
        return ListenableBuilder(
          listenable: billingController,
          builder: (context, _) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                20 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SunflowerIcon(size: 22),
                      const SizedBox(width: 8),
                      Text(
                        t.sunflowerSeedsTopUpTitle,
                        style: AppTheme.body.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                  if (forCharacter != null ||
                      !membershipController.isPremium) ...[
                    const SizedBox(height: 8),
                    Text(
                      forCharacter == null
                          ? t.sunflowerSeedsNoSubscription
                          : t.shopSeedsOpenHint(
                              SunflowerSeedsController.costPerCharacter,
                            ),
                      style: AppTheme.body.copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  for (final pack in SunflowerSeedPack.all) ...[
                    _SeedPackTile(
                      pack: pack,
                      price: _seedPrice(pack),
                      accent: accent,
                      highlight: pack == SunflowerSeedPack.twenty,
                      busy: _busy || billingController.isBusy,
                      onBuy: () => _buySeedPack(pack),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (forCharacter != null &&
                      forCharacter.pack == null &&
                      !membershipController.isPremium)
                    _PremiumLine(
                      onTap: () => Navigator.pop(context, 'premium'),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _buySeedPack(SunflowerSeedPack pack) async {
    final t = AppStrings.current;
    // Never start a purchase without the real store price on screen.
    if (_seedPrice(pack) == null) {
      unawaited(billingController.loadSeedPrices());
      _toast(t.billingError('not_found'));
      return;
    }
    if (!await warnSignInForSeeds(context) || !mounted) return;
    setState(() => _busy = true);
    final code = await billingController.buySeeds(pack);
    if (!mounted) return;
    setState(() => _busy = false);
    // Closed the store sheet without buying: nothing to say.
    if (code == 'canceled' || code == 'busy') return;
    if (code == 'pending') {
      _toast(t.subscribePendingTitle);
      return;
    }
    if (code != null) {
      _toast(t.billingError(code));
      return;
    }
    _toast(t.sunflowerSeedsGranted(pack.amount));
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  /// Buys one character with sunflower seeds: a special-pack one, or a
  /// standard one once the free videos are used. One action at a time:
  /// with enough seeds a sheet with the character and one button; without,
  /// straight to the top-up. A standard character also gets one small line
  /// about the subscription, which opens all of them.
  Future<void> _buyWithSeeds(AppCharacter character) async {
    final cost = SunflowerSeedsController.costPerCharacter;
    if (sunflowerSeedsController.balance < cost) {
      final choice = await _showSeedTopUp(forCharacter: character);
      if (!mounted) return;
      if (choice == 'premium') {
        await _offerPremium(character);
        return;
      }
      // Topped up enough: carry on to the same one-button sheet.
      if (sunflowerSeedsController.balance >= cost &&
          !characterController.isUsable(character)) {
        await _buyWithSeeds(character);
      }
      return;
    }
    final choice = await _showSeedUnlockSheet(character, cost);
    if (!mounted) return;
    if (choice == 'premium') {
      await _offerPremium(character);
      return;
    }
    // Spending seeds already owned is not a store purchase: no sign-in prompt.
    if (choice != 'seeds') return;
    setState(() => _busy = true);
    final code = await sunflowerSeedsController.buyCharacter(character);
    if (!mounted) return;
    setState(() => _busy = false);
    if (code == 'insufficient') {
      // Another phone spent them meanwhile: take the account's balance,
      // then the same path as too few seeds.
      await sunflowerSeedsController.sync();
      if (!mounted) return;
      final choice = await _showSeedTopUp(forCharacter: character);
      if (choice == 'premium' && mounted) await _offerPremium(character);
      return;
    }
    if (code == 'owned') {
      await _select(character);
      return;
    }
    if (code == 'offline') {
      _toast(AppStrings.current.sunflowerSeedsOffline);
      return;
    }
    if (code != null) return;
    _toast(AppStrings.current.sunflowerSeedsBought);
    await _select(character);
  }

  Future<void> _select(AppCharacter character) async {
    if (widget._pickForRoom) {
      if (characterController.isUsable(character) && mounted) {
        Navigator.of(context).pop(character);
      }
      return;
    }
    final ok = await characterController.select(character);
    if (!ok || !mounted) return;
    await HomeWidgetSync.syncCharacter();
    await UserProfileSync.syncCharacter();
  }

  Future<void> _onTile(AppCharacter character) async {
    if (characterController.isUsable(character)) {
      await _select(character);
      return;
    }
    if (character.id == AppCharacter.shareEvent.id) {
      _toast(AppStrings.current.shareEventLocked);
      return;
    }
    if (character.pack != null) {
      await _buyWithSeeds(character);
      return;
    }
    final t = AppStrings.current;
    if (characterController.canUnlockWithAd(character)) {
      final watch = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.shopAdUnlock, style: AppTheme.body),
          content: Text(t.shopAdUnlockBody, style: AppTheme.body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.togetherCheerCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.shopAdConfirm),
            ),
          ],
        ),
      );
      if (watch != true || !mounted || _busy) return;
      setState(() => _busy = true);
      // The person asked for a video: wait for one (it may still be
      // loading) rather than showing the subscription instead.
      final ready = await _waitForAd();
      if (!mounted) return;
      if (!ready) {
        setState(() => _busy = false);
        await _adUnavailable(character);
        return;
      }
      final watched = await InterstitialAds.show();
      if (!mounted) return;
      setState(() => _busy = false);
      if (!watched) {
        _toast(t.shopAdNotFinished);
        return;
      }
      final unlocked = await characterController.unlockWithAd(character);
      if (!mounted) return;
      if (!unlocked) {
        _toast(t.shopNeedPremium);
        return;
      }
      await _select(character);
      if (mounted) _toast(t.shopUnlocked);
      return;
    }
    // Free videos used up: a standard character costs seeds too.
    if (characterController.canUnlockWithSeeds(character)) {
      await _buyWithSeeds(character);
      return;
    }

    await _offerPremium(character);
  }

  /// True when a rewarded video is ready, waiting (with a loading notice)
  /// up to a few seconds while one loads.
  Future<bool> _waitForAd() async {
    if (InterstitialAds.isReady) return true;
    final navigator = Navigator.of(context, rootNavigator: true);
    var open = true;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    AppStrings.current.shopAdLoading,
                    style: AppTheme.body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ).whenComplete(() => open = false),
    );
    final ready = await InterstitialAds.ensureLoaded();
    if (open) navigator.pop();
    return ready;
  }

  /// No video came: say so, and leave premium as a choice, not a detour.
  Future<void> _adUnavailable(AppCharacter character) async {
    final t = AppStrings.current;
    final premium = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.shopAdUnavailableTitle, style: AppTheme.body),
        content: Text(t.shopAdFailed, style: AppTheme.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.premiumLockedDismiss),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.viewPremium),
          ),
        ],
      ),
    );
    if (premium == true && mounted) await _offerPremium(character);
  }

  /// The premium dialog, then the monthly purchase if accepted.
  Future<void> _offerPremium(AppCharacter character) async {
    final t = AppStrings.current;
    final subscribe = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.premiumTitle, style: AppTheme.body),
        content: SubscriptionPromptBody(
          message: t.shopNeedPremium,
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.premiumLockedDismiss),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.shopSubscribe),
          ),
        ],
      ),
    );
    if (subscribe != true || !mounted) return;
    if (!await suggestSignInBeforePurchase(context) || !mounted) return;
    final premium = await runMonthlySubscription(context);
    if (!mounted || !premium) return;
    if (characterController.isUsable(character)) {
      await _select(character);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Paw on a character tile: toggle favorite, confirm when it was added.
  void _toggleFavorite(AppCharacter character) {
    final adding = !characterController.isFavorite(character);
    unawaited(characterController.toggleFavorite(character));
    if (!adding) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _toast(AppStrings.current.characterFavoriteAdded);
  }

  /// Favorites first (in the order they were favorited), then other usable
  /// ones, then locked ones. Non-favorite groups keep [pool] order.
  static List<AppCharacter> _favoritesFirst(List<AppCharacter> pool) {
    final favOrder = characterController.favoriteIds;
    int rank(AppCharacter character) {
      if (!characterController.isUsable(character)) return 2;
      return characterController.isFavorite(character) ? 0 : 1;
    }

    return [...pool]..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      if (rank(a) == 0) {
        // Last favorited stays last among favorites.
        return favOrder.indexOf(a.id).compareTo(favOrder.indexOf(b.id));
      }
      return pool.indexOf(a).compareTo(pool.indexOf(b));
    });
  }

  /// Opens the pixel editor for one of the user's photo characters.
  Future<void> _editMine(AppCharacter character) async {
    final path = myCharacterController.pathFor(character.id);
    if (path == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) =>
            MyCharacterEditScreen(characterId: character.id, path: path),
      ),
    );
  }

  Widget _tile(
    AppCharacter character,
    String selected,
    Color accent, {
    VoidCallback? onEdit,
  }) {
    final usable = characterController.isUsable(character);
    // The corner says how to open it before a tap: a free video while
    // those last, then seeds (special packs always take seeds).
    final seedLocked = characterController.canUnlockWithSeeds(character);
    return _ShopTile(
      character: character,
      selected: selected == character.id,
      locked: !usable,
      seedCost: seedLocked ? SunflowerSeedsController.costPerCharacter : null,
      // No "구독하면 전부 열려요" caption on tiles: the seed price says enough,
      // and the subscription line sits in the unlock sheet.
      premiumHint: false,
      ad: characterController.canUnlockWithAd(character),
      favorite: characterController.isFavorite(character),
      accent: accent,
      onTap: _busy ? null : () => _onTile(character),
      onFavorite: _busy ? null : () => _toggleFavorite(character),
      onEdit: _busy ? null : onEdit,
    );
  }

  /// Special tab: one section per pack, newest first.
  Widget _buildPacks(BuildContext context, String selected) {
    final t = AppStrings.current;
    final accent = context.palette.accent;
    final event = AppCharacter.shareEvent;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        // Share event reward, ahead of the packs.
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 0, 10),
          child: Row(
            children: [
              Text(
                t.shareEventSection,
                style: AppTheme.body.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: accent,
                ),
              ),
              const Spacer(),
              Text(
                characterController.shareEventDone
                    ? t.shopPackOwned
                    : '${characterController.inviteSends}'
                          '/${CharacterController.shareEventGoal}',
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [_tile(event, selected, accent)],
        ),
        const SizedBox(height: 24),
        for (final (index, pack) in CharacterPack.all.indexed) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 0, 10),
            child: Row(
              children: [
                Text(
                  t.characterPackName(pack.id),
                  style: AppTheme.body.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
                if (index == 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF5A7A),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      t.shopPackNew,
                      style: AppTheme.body.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (characterController.ownsPackFully(pack))
                  Text(
                    t.shopPackOwned,
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.muted,
                    ),
                  )
                else
                  FilledButton(
                    onPressed: _busy || billingController.isBusy
                        ? null
                        : () => _buyPack(pack),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(
                      t.shopPackBuy(_packPrice(pack)),
                      style: AppTheme.body.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!characterController.ownsPackFully(pack))
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
              child: Text(
                t.sunflowerSeedsPackHint,
                style: AppTheme.body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ),
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final character in _favoritesFirst(pack.characters))
                _tile(character, selected, accent),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }

  /// Failure shown in the 내 햄찌 header: the newest request, if it failed
  /// in the last 30 minutes and the user has not moved on from it yet.
  MyCharacterJob? _mineProblem() {
    MyCharacterJob? latest;
    for (final j in myCharacterController.jobs) {
      if (latest == null ||
          (j.createdAt ?? DateTime(2100)).isAfter(
            latest.createdAt ?? DateTime(2100),
          )) {
        latest = j;
      }
    }
    if (latest == null ||
        (latest.status != 'rejected' && latest.status != 'failed') ||
        latest.id == _seenMineProblem) {
      return null;
    }
    final at = latest.createdAt;
    if (at != null &&
        DateTime.now().difference(at) > const Duration(minutes: 30)) {
      return null;
    }
    return latest;
  }

  /// "Restore purchases" from the 내 햄찌 failure card. Found: the card
  /// goes away and the make button is back (now with the free one).
  Future<void> _restoreForMine() async {
    setState(() => _busy = true);
    final code = await billingController.restorePurchases();
    if (!mounted) return;
    final t = AppStrings.current;
    setState(() {
      _busy = false;
      if (code == null) _putMineProblemAway();
    });
    _toast(
      code == null
          ? t.restorePurchasesDone
          : t.billingError(code, kind: BillingKind.restore),
    );
  }

  /// Leaving the 내 햄찌 tab (or retrying) puts a shown failure away.
  void _putMineProblemAway() {
    final problem = _mineProblem();
    if (problem != null) _seenMineProblem = problem.id;
  }

  /// "내 햄찌" tab: one header (the make button, or the progress, or a
  /// failure with a retry) and below it only the finished hamsters, in the
  /// same tiles as the other tabs.
  Widget _buildMine(BuildContext context, String selected) {
    final t = AppStrings.current;
    final accent = context.palette.accent;
    final mc = myCharacterController;
    final cost = mc.monthlyFreeLeft
        ? t.myCharacterMonthlyLeft
        : membershipController.isPremium
        ? t.myCharacterMonthlyUsed
        : t.myCharacterSeedsOnly;
    final running = mc.jobs.where((j) => j.inProgress).toList();
    final problem = running.isEmpty ? _mineProblem() : null;
    // Favorites (paw) first, then the rest newest first, like the other tabs.
    final mine = _favoritesFirst([
      for (final c in mc.mine) AppCharacter.byId(c.id),
    ]);

    final Widget header;
    if (running.isNotEmpty) {
      final job = running.first;
      header = _MineCard(
        accent: accent,
        child: _MakingProgress(
          startedAt: job.startedAt,
          waiting: job.waiting,
          label: job.waiting ? t.myCharacterQueued : t.myCharacterInProgress,
          accent: accent,
        ),
      );
    } else if (problem != null) {
      // iPhone, subscribed but the server found no plan on this account:
      // most likely bought under another account. Offer the restore here
      // (never automatic on iPhone: it can ask for the Apple ID password,
      // and it moves the plan between accounts).
      final restoreHint =
          problem.status == 'rejected' &&
          problem.reason == 'not_subscribed' &&
          defaultTargetPlatform == TargetPlatform.iOS;
      header = _MineCard(
        accent: accent,
        child: Row(
          children: [
            Expanded(
              child: Text(
                restoreHint
                    ? t.myCharacterRestoreHint
                    : problem.status == 'failed'
                    ? t.myCharacterFailed(problem.reason)
                    : t.myCharacterRejected(problem.reason ?? ''),
                style: AppTheme.body.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: _busy
                  ? null
                  : restoreHint
                  ? _restoreForMine
                  : () {
                      setState(_putMineProblemAway);
                      _startMyCharacter();
                    },
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 38),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                restoreHint ? t.restorePurchasesTitle : t.myCharacterRetry,
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      header = _MineMakeButton(
        title: t.myCharacterTitle,
        subtitle: cost,
        accent: accent,
        onTap: _busy ? null : _startMyCharacter,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        header,
        const SizedBox(height: 16),
        if (mine.isEmpty && running.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Column(
              children: [
                Opacity(
                  opacity: 0.85,
                  child: SizedBox(
                    height: 120,
                    child: characterImage(
                      AppCharacter.basic.assetPath,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                      isAntiAlias: false,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  t.myCharacterEmpty,
                  textAlign: TextAlign.center,
                  style: AppTheme.body.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          )
        else
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final c in mine)
                if (mc.pathFor(c.id) == null)
                  _LoadingTile(accent: accent)
                else
                  _tile(c, selected, accent, onEdit: () => _editMine(c)),
            ],
          ),
      ],
    );
  }

  /// Sign in, agree to the photo notice once, choose how to pay, pick and
  /// crop a photo, then file the job. The server does the rest and pushes.
  Future<void> _startMyCharacter() async {
    final t = AppStrings.current;
    if (!authController.isSignedIn) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(t.myCharacterNeedLogin, style: AppTheme.body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.myCharacterConsentCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.login),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
      if (!await showSignInFlow(context) || !mounted) return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_myCharacterConsentKey) ?? false)) {
      if (!mounted) return;
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.myCharacterConsentTitle, style: AppTheme.body),
          content: Text(
            t.myCharacterConsentBody,
            style: AppTheme.body.copyWith(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.myCharacterConsentCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.myCharacterConsentAgree),
            ),
          ],
        ),
      );
      if (agreed != true || !mounted) return;
      await prefs.setBool(_myCharacterConsentKey, true);
    }

    // Free billing-period creation: open the gallery right away. Seeds (or
    // subscribe) still go through a confirm so the spend is clear.
    final monthly = myCharacterController.monthlyFreeLeft;
    final balance = sunflowerSeedsController.balance;
    final premium = membershipController.isPremium;
    final enough = monthly || balance >= MyCharacterController.seedCost;
    if (!mounted) return;
    if (!monthly && !MyCharacterController.freeTest) {
      final choice = await _showMyCharacterPay(
        message: enough
            ? t.myCharacterUseSeeds(balance)
            : t.myCharacterNotEnoughSeeds,
        enough: enough,
        offerSubscription: !premium,
      );
      if (!mounted) return;
      if (choice == 'subscribe') {
        if (!await suggestSignInBeforePurchase(context) || !mounted) return;
        final subscribed = await runMonthlySubscription(context);
        if (subscribed && mounted) await _startMyCharacter();
        return;
      }
      if (choice == 'seeds') {
        final next = await _showSeedTopUp();
        if (!mounted) return;
        if (next == 'premium') {
          if (!await suggestSignInBeforePurchase(context) || !mounted) return;
          if (await runMonthlySubscription(context) && mounted) {
            await _startMyCharacter();
          }
        } else if (sunflowerSeedsController.balance >=
            MyCharacterController.seedCost) {
          await _startMyCharacter();
        }
        return;
      }
      if (choice != 'make') return;
    }

    // Already compressed by the picker so it fits one Firestore document.
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      maxHeight: 1280,
      imageQuality: 82,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (bytes.length > 880000 || !mounted) {
      if (mounted) _toast(t.myCharacterPhotoTooBig);
      return;
    }
    final box = await Navigator.of(context).push<Rect>(
      MaterialPageRoute(builder: (_) => PersonCropScreen(photo: bytes)),
    );
    if (box == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await myCharacterController.request(
        photo: bytes,
        crop: box,
        monthly: monthly,
      );
    } catch (e) {
      debugPrint('my character request: $e');
      if (mounted) {
        setState(() => _busy = false);
        _toast(t.myCharacterRejected(''));
      }
      return;
    }
    if (!mounted) return;
    // No popup: the 내 햄찌 tab shows the progress bar and the push comes
    // when it is done.
    setState(() {
      _busy = false;
      _group = CharacterGroup.mine;
    });
  }

  static const _myCharacterConsentKey = 'my_character_photo_consent';

  /// How to pay for a photo character. Closed with the X. Returns 'make'
  /// (enough seeds or the free monthly one), 'subscribe', 'seeds', or null.
  Future<String?> _showMyCharacterPay({
    required String message,
    required bool enough,
    required bool offerSubscription,
  }) {
    return showDialog<String>(
      context: context,
      builder: (context) {
        final t = AppStrings.current;
        final accent = context.palette.accent;
        final big = FilledButton.styleFrom(
          backgroundColor: accent,
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        );
        final bold = AppTheme.body.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        );
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t.myCharacterTitle,
                      textAlign: TextAlign.center,
                      style: AppTheme.body.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppTheme.body.copyWith(fontSize: 14, height: 1.5),
                    ),
                    if (!enough && offerSubscription) ...[
                      const SizedBox(height: 6),
                      Text(
                        t.myCharacterSubscribeHint,
                        textAlign: TextAlign.center,
                        style: AppTheme.body.copyWith(
                          fontSize: 14,
                          height: 1.5,
                          color: accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (enough) ...[
                      FilledButton(
                        style: big,
                        onPressed: () => Navigator.pop(context, 'make'),
                        child: Text(t.myCharacterConfirm, style: bold),
                      ),
                      const SizedBox(height: 6),
                    ] else ...[
                      if (offerSubscription) ...[
                        FilledButton(
                          style: big,
                          onPressed: () => Navigator.pop(context, 'subscribe'),
                          child: Text(t.shopSubscribe, style: bold),
                        ),
                        const SizedBox(height: 10),
                      ],
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(color: accent, width: 1.5),
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context, 'seeds'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SunflowerIcon(size: 18),
                            const SizedBox(width: 6),
                            Text(
                              t.myCharacterBuySeeds,
                              style: AppTheme.body.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close_rounded, color: AppColors.muted),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ListenableBuilder(
      listenable: Listenable.merge([
        localeController,
        characterController,
        membershipController,
        visualStyleController,
        billingController,
        sunflowerSeedsController,
        myCharacterController,
      ]),
      builder: (context, _) {
        final t = AppStrings.current;
        final selected =
            widget.pickForRoomSelectedId ?? characterController.character.id;
        final pool = AppCharacter.inGroup(_group);
        final characters = _favoritesFirst(pool);
        return Scaffold(
          backgroundColor: const Color(0xFFF3F7FD),
          appBar: AppBar(
            backgroundColor: const Color(0xFFF3F7FD),
            elevation: 0,
            // Same back chevron and centered title as the other pages.
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 28),
            ),
            centerTitle: true,
            title: Text(
              widget.asSettings ? t.characterSettingsTitle : t.shopTitle,
              style: AppTheme.body.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: palette.accent,
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    child: InkWell(
                      onTap: _busy ? null : _showSeedTopUp,
                      borderRadius: BorderRadius.circular(99),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SunflowerIcon(size: 22),
                            const SizedBox(width: 4),
                            Text(
                              '${sunflowerSeedsController.balance}',
                              style: AppTheme.body.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: palette.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Four equal tabs: 여 / 남 / 내 햄찌 / 스페셜.
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFFE1E8F2))),
                ),
                child: Row(
                  children: [
                    _GroupTab(
                      label: t.shopGroupFemale,
                      selected: _group == CharacterGroup.female,
                      accent: palette.accent,
                      onTap: () => setState(() {
                        if (_group == CharacterGroup.mine) {
                          _putMineProblemAway();
                        }
                        _group = CharacterGroup.female;
                      }),
                    ),
                    _GroupTab(
                      label: t.shopGroupMale,
                      selected: _group == CharacterGroup.male,
                      accent: palette.accent,
                      onTap: () => setState(() {
                        if (_group == CharacterGroup.mine) {
                          _putMineProblemAway();
                        }
                        _group = CharacterGroup.male;
                      }),
                    ),
                    _GroupTab(
                      label: t.shopGroupMine,
                      selected: _group == CharacterGroup.mine,
                      accent: palette.accent,
                      onTap: () => setState(() => _group = CharacterGroup.mine),
                    ),
                    _GroupTab(
                      label: t.shopGroupSpecial,
                      selected: _group == CharacterGroup.special,
                      accent: palette.accent,
                      dot: characterController.hasUnseenPack,
                      onTap: () {
                        setState(() {
                          if (_group == CharacterGroup.mine) {
                            _putMineProblemAway();
                          }
                          _group = CharacterGroup.special;
                        });
                        unawaited(characterController.markPacksSeen());
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _group == CharacterGroup.mine
                    ? _buildMine(context, selected)
                    : _group == CharacterGroup.special
                    ? _buildPacks(context, selected)
                    : characters.isEmpty
                    ? Center(
                        child: Text(
                          t.shopMaleEmpty,
                          style: AppTheme.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 1,
                            ),
                        itemCount: characters.length,
                        itemBuilder: (context, index) =>
                            _tile(characters[index], selected, palette.accent),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The 내 햄찌 header when nothing is being made: one wide button.
class _MineMakeButton extends StatelessWidget {
  const _MineMakeButton({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_a_photo_outlined,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppTheme.body.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.body.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 내 햄찌 header while a hamster is made or after one failed: same
/// place and size as the button, so the screen does not jump.
class _MineCard extends StatelessWidget {
  const _MineCard({required this.accent, required this.child});
  final Color accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      alignment: Alignment.centerLeft,
      child: child,
    );
  }
}

/// A finished hamster whose picture is still downloading.
class _LoadingTile extends StatelessWidget {
  const _LoadingTile({required this.accent});
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE4ECF7)),
      ),
      child: Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: accent),
        ),
      ),
    );
  }
}

/// A bar that fills over the usual drawing time (about 90 s) and waits
/// near the end until the server answers. The server sends no progress,
/// so this is time-based: it only shows that the work is moving.
class _MakingProgress extends StatefulWidget {
  const _MakingProgress({
    required this.startedAt,
    required this.accent,
    this.label,
    this.waiting = false,
  });

  /// In line, not drawing yet: a moving bar with no percentage.
  final bool waiting;

  final DateTime? startedAt;
  final Color accent;
  final String? label;

  @override
  State<_MakingProgress> createState() => _MakingProgressState();
}

class _MakingProgressState extends State<_MakingProgress> {
  static const _usual = 90.0;
  late final DateTime _shownAt = DateTime.now();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double get _value {
    final start = widget.startedAt ?? _shownAt;
    final secs = DateTime.now().difference(start).inMilliseconds / 1000;
    // Eases toward 95 % and stays there until the job is done.
    final x = (secs / _usual).clamp(0.0, 4.0);
    return (0.95 * (1 - math.exp(-2.2 * x))).clamp(0.03, 0.95);
  }

  /// Light at the start, deeper toward the accent as the bar fills.
  Color get _fillColor {
    final t = widget.waiting ? 0.35 : _value;
    final light = Color.lerp(widget.accent, Colors.white, 0.55)!;
    final deep = Color.lerp(widget.accent, const Color(0xFF2C3340), 0.12)!;
    return Color.lerp(light, deep, t)!;
  }

  @override
  Widget build(BuildContext context) {
    final fill = _fillColor;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: widget.waiting ? null : _value,
        minHeight: 8,
        color: fill,
        backgroundColor: widget.accent.withValues(alpha: 0.14),
      ),
    );
    if (widget.label == null) return bar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label!,
                style: AppTheme.body.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (!widget.waiting)
              Text(
                '${(_value * 100).round()}%',
                style: AppTheme.body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: fill,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        bar,
      ],
    );
  }
}

/// One of the four equal tabs over the character grid: label, and an
/// accent underline when selected.
class _GroupTab extends StatelessWidget {
  const _GroupTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.dot = false,
  });

  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  /// New season not opened yet.
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 42,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body.copyWith(
                          color: selected ? accent : AppColors.muted,
                          fontWeight: selected
                              ? FontWeight.w900
                              : FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (dot) ...[
                      const SizedBox(width: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF5A7A),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeedPackTile extends StatelessWidget {
  const _SeedPackTile({
    required this.pack,
    required this.price,
    required this.accent,
    required this.highlight,
    required this.busy,
    required this.onBuy,
  });

  final SunflowerSeedPack pack;

  /// Store price, or null while it is loading (shown as "…").
  final String? price;
  final Color accent;
  final bool highlight;
  final bool busy;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.current;
    return Material(
      color: const Color(0xFFF3F7FD),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: busy ? null : onBuy,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SunflowerIcon(size: 20),
                        const SizedBox(width: 6),
                        Text(
                          t.sunflowerSeedsPackLabel(pack.amount),
                          style: AppTheme.body.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: accent,
                          ),
                        ),
                        if (highlight) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF5A7A),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              t.sunflowerSeedsBetterDeal,
                              style: AppTheme.body.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Text(
                price ?? '…',
                style: AppTheme.body.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShopTile extends StatelessWidget {
  const _ShopTile({
    required this.character,
    required this.selected,
    required this.locked,
    required this.ad,
    required this.favorite,
    required this.accent,
    required this.onTap,
    required this.onFavorite,
    this.seedCost,
    this.premiumHint = false,
    this.onEdit,
  });

  /// Own photo characters: a pencil in the bottom-left corner (where other
  /// tiles show the seed price, same size) opens the editor.
  final VoidCallback? onEdit;

  final AppCharacter character;
  final bool selected;
  final bool locked;
  final int? seedCost;

  /// Standard character past the free videos: a small subscription line
  /// under the seed price (special packs never open with a subscription).
  final bool premiumHint;
  final bool ad;
  final bool favorite;
  final Color accent;
  final VoidCallback? onTap;
  final VoidCallback? onFavorite;

  /// Distance of the corner marks (paw, seed price) from the tile edge.
  static const double _cornerInset = 6;

  /// Height of the paw and of the seed price chip.
  static const double _cornerSize = 16;

  /// Extra tap area around the paw beyond what is drawn.
  static const double _pawTapPad = 4;

  /// Base enlargement inside a tile. Tall art is scaled down from this.
  static const double _artZoomMax = 1.3;

  /// Floor so very tall characters still fill the tile a bit.
  static const double _artZoomMin = 1.06;

  /// Opaque-height fraction for a short character (~top+bottom margins).
  static const double _shortFill = 0.66;

  /// Opaque-height fraction where zoom is fully reduced.
  static const double _tallFill = 0.94;

  /// Zoom so short characters stay large and tall ones clear the paw.
  static double _artZoomFor(String assetPath) {
    final art = CharacterArtInsets.forAsset(assetPath);
    final fill = (1.0 - art.top - art.bottom).clamp(_shortFill, _tallFill);
    final t = (fill - _shortFill) / (_tallFill - _shortFill);
    return _artZoomMax + (_artZoomMin - _artZoomMax) * t;
  }

  @override
  Widget build(BuildContext context) {
    final artZoom = _artZoomFor(character.assetPath);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accent : const Color(0xFFE4ECF7),
              width: selected ? 2.2 : 1,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Art zoom follows each character's drawn height so tall
              // ones stay clear of the paw (top-right) and price chip.
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final side = constraints.biggest.shortestSide;
                        final px =
                            (side *
                                    artZoom *
                                    MediaQuery.devicePixelRatioOf(context))
                                .round()
                                .clamp(1, 720);
                        return Transform.scale(
                          scale: artZoom,
                          child: characterImage(
                            character.assetPath,
                            fit: BoxFit.contain,
                            cacheWidth: px,
                            gaplessPlayback: true,
                            filterQuality: FilterQuality.none,
                            isAntiAlias: false,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              // Premium-only: a lock in the middle. A free video opens it:
              // the round play button in the middle, as before.
              if (locked && (ad || seedCost == null))
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.72),
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: AppPixelIcon(
                      ad ? AppGlyph.play : AppGlyph.lock,
                      color: accent,
                      size: 18,
                    ),
                  ),
                ),
              // Seed price (bottom-left) and paw (top-right) mirror each
              // other: both small and _cornerInset from their corner.
              if (locked && seedCost != null && !ad)
                Positioned(
                  left: _cornerInset,
                  right: _cornerInset,
                  bottom: _cornerInset,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: _cornerSize,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SunflowerIcon(size: 11),
                            const SizedBox(width: 2),
                            Text(
                              '$seedCost',
                              style: AppTheme.body.copyWith(
                                fontSize: 10,
                                height: 1,
                                fontWeight: FontWeight.w900,
                                color: accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (premiumHint) ...[
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              AppStrings.current.shopTilePremiumHint,
                              maxLines: 1,
                              style: AppTheme.body.copyWith(
                                fontSize: 8,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (onEdit != null)
                Positioned(
                  left: _cornerInset - _pawTapPad,
                  bottom: _cornerInset - _pawTapPad,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onEdit,
                    child: Padding(
                      padding: const EdgeInsets.all(_pawTapPad),
                      child: Container(
                        height: _cornerSize,
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Icon(
                          Icons.edit_rounded,
                          size: 11,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ),
              // Only characters you can use can be favorites.
              if (onFavorite != null && !locked)
                Positioned(
                  top: _cornerInset - _pawTapPad,
                  right: _cornerInset - _pawTapPad,
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    // Bigger than the paw so it stays easy to tap.
                    constraints: const BoxConstraints.tightFor(
                      width: _cornerSize + _pawTapPad * 2,
                      height: _cornerSize + _pawTapPad * 2,
                    ),
                    onPressed: onFavorite,
                    icon: HamfootIcon(size: _cornerSize, active: favorite),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One quiet line under a seed action: the subscription opens every
/// standard character, for anyone who would rather not count seeds.
class _PremiumLine extends StatelessWidget {
  const _PremiumLine({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: AppColors.muted),
        child: Text(
          AppStrings.current.shopPremiumAllFree,
          style: AppTheme.body.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
      ),
    );
  }
}
