import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/screens/practice_tree_how_to_screen.dart';
import 'package:ndrl/screens/practice_tree_leaderboard_screen.dart';
import 'package:ndrl/screens/practice_tree_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('PracticeTreeHowToScreen renders sections and Red Light Penalty examples', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PracticeTreeHowToScreen(
          redLightPenaltyMs: 50,
          maxDialInMs: 550,
          lastTenWindowSize: 10,
        ),
      ),
    );

    expect(find.text('HOW TO USE THE TREE'), findsOneWidget);
    expect(find.text('1. STAGING & LAUNCHING'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('2. SPORTSMAN vs. PRO TREE'),
      250,
    );
    expect(find.text('2. SPORTSMAN vs. PRO TREE'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('3. DIALING IN YOUR DELAY BOX'),
      250,
    );
    expect(find.text('3. DIALING IN YOUR DELAY BOX'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('4. REACTION TIME & RED LIGHT PENALTY'),
      250,
    );
    expect(find.text('4. REACTION TIME & RED LIGHT PENALTY'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('+.050 + .025 = +.075'),
      250,
    );
    expect(
      find.text('Red Light Penalty = +.050 + how early you left'),
      findsOneWidget,
    );
    expect(find.text('+.050 + .008 = +.058'), findsOneWidget);
    expect(find.text('+.050 + .025 = +.075'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('7. TOURNAMENTS & LIVE HEAD-TO-HEAD'),
      250,
    );
    expect(find.text('7. TOURNAMENTS & LIVE HEAD-TO-HEAD'), findsOneWidget);

    // Ensure no confusing "worst-ball" terminology appears on the guide.
    expect(find.textContaining('worst-ball'), findsNothing);
    expect(find.textContaining('Worst-ball'), findsNothing);
    expect(find.textContaining('WORST-BALL'), findsNothing);
  });

  testWidgets('PracticeTreeScreen opens How-To screen from AppBar help icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PracticeTreeScreen(),
      ),
    );
    await tester.pump();

    final helpButton = find.byTooltip('How to Use & Scoring Guide');
    expect(helpButton, findsOneWidget);

    await tester.tap(helpButton);
    await tester.pumpAndSettle();

    expect(find.byType(PracticeTreeHowToScreen), findsOneWidget);
    expect(find.text('HOW TO USE THE TREE'), findsOneWidget);
  });

  testWidgets('PracticeTreeLeaderboardScreen uses 10-PASS STANDINGS and opens How-To screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PracticeTreeLeaderboardScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('10-PASS STANDINGS'), findsOneWidget);
    expect(find.textContaining('WORST-BALL'), findsNothing);
    expect(find.textContaining('worst-ball'), findsNothing);

    final guideButton = find.text('HOW TO USE & SCORING GUIDE');
    expect(guideButton, findsOneWidget);

    await tester.tap(guideButton);
    await tester.pumpAndSettle();

    expect(find.byType(PracticeTreeHowToScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('BACK TO LEADERBOARD'),
      350,
    );
    expect(find.text('BACK TO LEADERBOARD'), findsOneWidget);
  });
}
