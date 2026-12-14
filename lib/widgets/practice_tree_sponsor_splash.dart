import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../models/sponsor_ad.dart';
import '../services/sponsor_service.dart';

typedef SponsorBatchLoader = Future<SponsorAdBatch> Function(String placement);

/// Coordinates frequency-capped entry splash ads for the Practice Tree area.
/// Fetches 'practice_tree_splash' and falls back to 'practice_tree' if empty.
/// Skips silently with zero delay when inside cooldown, offline, or unconfigured.
class PracticeTreeSplashCoordinator {
  PracticeTreeSplashCoordinator._();

  static const String primaryPlacement = 'practice_tree_splash';
  static const String fallbackPlacement = 'practice_tree';
  static const Duration defaultCooldown = Duration(minutes: 15);
  static const Duration fetchTimeout = Duration(milliseconds: 600);

  static String get _lastShownKey =>
      'ndrl_${AppConfig.environment}_pt_splash_last_shown_ms';

  /// Warms SponsorService's in-memory cache so opening Practice Tree is instant.
  static Future<void> prefetch({SponsorBatchLoader? loader}) async {
    final fetch = loader ?? ((p) => SponsorService.getAds(p));
    try {
      final splashBatch = await fetch(primaryPlacement);
      if (splashBatch.ads.isEmpty) {
        await fetch(fallbackPlacement);
      }
    } catch (_) {
      try {
        await fetch(fallbackPlacement);
      } catch (_) {
        // Silent best-effort warm-up.
      }
    }
  }

  /// Returns true when the cooldown window has elapsed (or splash was never shown).
  static Future<bool> isCooldownElapsed({
    Duration cooldown = defaultCooldown,
    DateTime? now,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastMs = prefs.getInt(_lastShownKey);
      if (lastMs == null) return true;
      final current = now ?? DateTime.now();
      final elapsed = current.millisecondsSinceEpoch - lastMs;
      return elapsed >= cooldown.inMilliseconds;
    } on Exception {
      return false;
    }
  }

  /// Marks the splash as shown right now so rapid re-entries stay fast.
  static Future<void> markShown({DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _lastShownKey,
        (now ?? DateTime.now()).millisecondsSinceEpoch,
      );
    } on Exception {
      // Ignore restricted storage errors.
    }
  }

  /// Picks a weighted sponsor ad for the entry splash if cooldown has elapsed.
  /// Returns null immediately if cooldown is active, network times out, or no
  /// ads are configured for either placement.
  static Future<SponsorAd?> resolveSplashAdIfEligible({
    Duration cooldown = defaultCooldown,
    Duration timeout = fetchTimeout,
    DateTime? now,
    SponsorBatchLoader? loader,
    Random? random,
  }) async {
    if (!await isCooldownElapsed(cooldown: cooldown, now: now)) {
      return null;
    }

    final fetch = loader ?? ((p) => SponsorService.getAds(p));
    SponsorAdBatch? batch;
    try {
      batch = await fetch(primaryPlacement).timeout(timeout);
    } catch (_) {
      batch = null;
    }

    if (batch == null || batch.ads.isEmpty) {
      try {
        batch = await fetch(fallbackPlacement).timeout(timeout);
      } catch (_) {
        batch = null;
      }
    }

    if (batch == null || batch.ads.isEmpty) {
      return null;
    }

    return pickWeightedAd(batch.ads, random: random);
  }

  static SponsorAd pickWeightedAd(List<SponsorAd> ads, {Random? random}) {
    if (ads.length == 1) return ads.first;
    final rng = random ?? Random();
    final total = ads.fold<int>(0, (sum, ad) => sum + ad.weight);
    var ticket = rng.nextInt(total);
    for (final ad in ads) {
      ticket -= ad.weight;
      if (ticket < 0) return ad;
    }
    return ads.last;
  }
}

/// Snappy ~1.8s "Presented By" sponsor overlay shown on Practice Tree entry.
/// Always skippable with one tap and auto-dismisses smoothly.
class PracticeTreeSponsorSplashOverlay extends StatefulWidget {
  const PracticeTreeSponsorSplashOverlay({
    super.key,
    required this.ad,
    required this.onDismissed,
    this.displayDuration = const Duration(milliseconds: 1800),
    this.maxDuration = const Duration(milliseconds: 2500),
    this.onRecordImpression,
    this.imageBuilder,
  });

  final SponsorAd ad;
  final VoidCallback onDismissed;
  final Duration displayDuration;
  final Duration maxDuration;
  final Future<bool> Function(String token)? onRecordImpression;
  final Widget Function(BuildContext context, VoidCallback onImageLoaded)?
      imageBuilder;

  @override
  State<PracticeTreeSponsorSplashOverlay> createState() =>
      _PracticeTreeSponsorSplashOverlayState();
}

class _PracticeTreeSponsorSplashOverlayState
    extends State<PracticeTreeSponsorSplashOverlay>
    with SingleTickerProviderStateMixin {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);

  late final AnimationController _progressController = AnimationController(
    vsync: this,
    duration: widget.displayDuration,
  );

  Timer? _hardTimeoutTimer;
  Timer? _dismissTimer;
  bool _impressionReported = false;
  bool _dismissing = false;
  bool _countdownStarted = false;

  @override
  void initState() {
    super.initState();
    // Safety cap: never trap the user even if image loading stalls.
    _hardTimeoutTimer = Timer(widget.maxDuration, _dismiss);
  }

  void _onImageRendered() {
    if (!mounted || _dismissing) return;
    if (!_impressionReported) {
      _impressionReported = true;
      final token = widget.ad.impressionToken;
      if (token != null && token.isNotEmpty) {
        final reporter =
            widget.onRecordImpression ?? SponsorService.recordImpression;
        unawaited(reporter(token));
      }
    }
    if (!_countdownStarted) {
      _countdownStarted = true;
      _progressController.forward();
      _dismissTimer = Timer(widget.displayDuration, _dismiss);
    }
  }

  void _dismiss() {
    if (_dismissing || !mounted) return;
    _dismissing = true;
    _hardTimeoutTimer?.cancel();
    _dismissTimer?.cancel();
    widget.onDismissed();
  }

  Future<void> _openSponsor() async {
    _dismiss();
    try {
      await launchUrl(
        widget.ad.clickUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Ignore external launcher failure during dismiss.
    }
  }

  @override
  void dispose() {
    _hardTimeoutTimer?.cancel();
    _dismissTimer?.cancel();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    return Material(
      color: _bg.withValues(alpha: 0.96),
      child: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _dismiss,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _dismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                    ),
                    child: const Text(
                      'SKIP',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                const Text(
                  'NDRL PRACTICE TREE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'PRESENTED BY',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _gold,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  label: ad.altText?.isNotEmpty == true
                      ? ad.altText!
                      : ad.sponsorName,
                  button: true,
                  child: Material(
                    color: _surface,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _openSponsor,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: widget.imageBuilder != null
                            ? widget.imageBuilder!(context, _onImageRendered)
                            : Image.network(
                                ad.imageUrl.toString(),
                                width: double.infinity,
                                fit: BoxFit.contain,
                                frameBuilder: (
                                  context,
                                  child,
                                  frame,
                                  wasSynchronouslyLoaded,
                                ) {
                                  if (frame != null || wasSynchronouslyLoaded) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                      _onImageRendered();
                                    });
                                  }
                                  return child;
                                },
                                errorBuilder: (context, error, stack) {
                                  WidgetsBinding.instance
                                      .addPostFrameCallback((_) {
                                    _dismiss();
                                  });
                                  return const SizedBox.shrink();
                                },
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  ad.sponsorName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                AnimatedBuilder(
                  animation: _progressController,
                  builder: (context, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: _progressController.value,
                      minHeight: 3,
                      backgroundColor: Colors.white12,
                      color: _gold,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _dismiss,
                  child: const Text(
                    'TAP TO STAGE UP →',
                    style: TextStyle(
                      color: _gold,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
