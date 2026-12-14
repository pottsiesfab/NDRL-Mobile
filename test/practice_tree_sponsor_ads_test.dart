import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/models/sponsor_ad.dart';
import 'package:ndrl/widgets/practice_tree_sponsor_splash.dart';
import 'package:ndrl/widgets/sponsor_ad_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

SponsorAd _sampleAd(int id, String name, {int weight = 10}) {
  return SponsorAd(
    adId: id,
    sponsorId: id,
    sponsorName: name,
    imageUrl: Uri.parse('https://dev.nostalgiadragleague.com/img/ad_$id.png'),
    clickUrl: Uri.parse(
      'https://dev.nostalgiadragleague.com/api/sponsor_click.php?id=$id',
    ),
    weight: weight,
    impressionToken: 'tok_$id',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('PracticeTreeSplashCoordinator enforces 15-minute cooldown', () async {
    final t0 = DateTime.utc(2026, 6, 1, 12, 0, 0);
    expect(await PracticeTreeSplashCoordinator.isCooldownElapsed(now: t0), isTrue);

    await PracticeTreeSplashCoordinator.markShown(now: t0);
    expect(
      await PracticeTreeSplashCoordinator.isCooldownElapsed(
        now: t0.add(const Duration(minutes: 5)),
      ),
      isFalse,
    );
    expect(
      await PracticeTreeSplashCoordinator.isCooldownElapsed(
        now: t0.add(const Duration(minutes: 14, seconds: 59)),
      ),
      isFalse,
    );
    expect(
      await PracticeTreeSplashCoordinator.isCooldownElapsed(
        now: t0.add(const Duration(minutes: 15)),
      ),
      isTrue,
    );
  });

  test('PracticeTreeSplashCoordinator prefers practice_tree_splash and falls back to practice_tree', () async {
    final splashAd = _sampleAd(1, 'Nitro Oil');
    final inlineAd = _sampleAd(2, 'Billet Fab');

    // 1. Primary placement present -> picks primary
    final chosenPrimary =
        await PracticeTreeSplashCoordinator.resolveSplashAdIfEligible(
      loader: (placement) async {
        if (placement == 'practice_tree_splash') {
          return SponsorAdBatch(rotationSeconds: 15, ads: [splashAd]);
        }
        return SponsorAdBatch(rotationSeconds: 15, ads: [inlineAd]);
      },
    );
    expect(chosenPrimary?.adId, 1);

    // 2. Primary empty -> falls back to practice_tree
    final chosenFallback =
        await PracticeTreeSplashCoordinator.resolveSplashAdIfEligible(
      loader: (placement) async {
        if (placement == 'practice_tree_splash') {
          return const SponsorAdBatch(rotationSeconds: 15, ads: []);
        }
        return SponsorAdBatch(rotationSeconds: 15, ads: [inlineAd]);
      },
    );
    expect(chosenFallback?.adId, 2);

    // 3. Both empty -> returns null (0ms skip)
    final chosenNone =
        await PracticeTreeSplashCoordinator.resolveSplashAdIfEligible(
      loader: (_) async => const SponsorAdBatch(rotationSeconds: 15, ads: []),
    );
    expect(chosenNone, isNull);
  });

  testWidgets('PracticeTreeSponsorSplashOverlay reports impression and dismisses on Skip', (tester) async {
    var dismissed = false;
    final recordedTokens = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: PracticeTreeSponsorSplashOverlay(
          ad: _sampleAd(7, 'Summit Speed'),
          displayDuration: const Duration(milliseconds: 1800),
          maxDuration: const Duration(milliseconds: 2500),
          onDismissed: () => dismissed = true,
          onRecordImpression: (token) async {
            recordedTokens.add(token);
            return true;
          },
          imageBuilder: (context, onImageLoaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onImageLoaded());
            return const SizedBox(height: 120, child: Center(child: Text('AD')));
          },
        ),
      ),
    );

    await tester.pump();
    expect(find.text('NDRL PRACTICE TREE'), findsOneWidget);
    expect(find.text('PRESENTED BY'), findsOneWidget);
    expect(find.text('Summit Speed'), findsOneWidget);
    expect(recordedTokens, ['tok_7']);
    expect(dismissed, isFalse);

    await tester.tap(find.text('SKIP'));
    await tester.pump();
    expect(dismissed, isTrue);
  });

  testWidgets('PracticeTreeSponsorSplashOverlay auto-dismisses after displayDuration', (tester) async {
    var dismissed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: PracticeTreeSponsorSplashOverlay(
          ad: _sampleAd(9, 'Trackside Performance'),
          displayDuration: const Duration(milliseconds: 1200),
          maxDuration: const Duration(milliseconds: 2500),
          onDismissed: () => dismissed = true,
          onRecordImpression: (_) async => true,
          imageBuilder: (context, onImageLoaded) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onImageLoaded());
            return const SizedBox(height: 120, child: Center(child: Text('AD')));
          },
        ),
      ),
    );

    await tester.pump();
    expect(dismissed, isFalse);

    await tester.pump(const Duration(milliseconds: 1250));
    expect(dismissed, isTrue);
  });

  testWidgets('Two NdrlSponsorAdWidget instances with same placement mount without key collision', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NdrlSponsorAdWidget(placement: 'practice_tree', isActive: true),
              NdrlSponsorAdWidget(placement: 'practice_tree', isActive: false),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(NdrlSponsorAdWidget), findsNWidgets(2));
  });
}
