import 'package:flutter/material.dart';

import '../features/practice_tree/tree_models.dart';

class PracticeTreeHowToScreen extends StatelessWidget {
  const PracticeTreeHowToScreen({
    super.key,
    this.redLightPenaltyMs = 50,
    this.maxDialInMs = PracticeTreeConfig.defaultMaxDialInMs,
    this.lastTenWindowSize = 10,
    this.backLabel = 'BACK TO PRACTICE TREE',
  });

  final int redLightPenaltyMs;
  final int maxDialInMs;
  final int lastTenWindowSize;
  final String backLabel;

  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final penaltyBaseText =
        PracticeRunResult.formatDragSeconds(redLightPenaltyMs);
    final maxDialText = PracticeRunResult.formatDragSeconds(maxDialInMs);
    final defaultDialText =
        PracticeRunResult.formatDragSeconds(PracticeTreeConfig.defaultDialInMs);
    final exampleShallowScored =
        PracticeRunResult.formatDragSeconds(redLightPenaltyMs + 8);
    final exampleDeepScored =
        PracticeRunResult.formatDragSeconds(redLightPenaltyMs + 25);

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: const Text(
          'HOW TO USE THE TREE',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.0),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _heroBanner(),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.play_circle_outline,
            heading: '1. STAGING & LAUNCHING',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _numberedStep(
                  1,
                  'Pre-Stage stays lit',
                  'Your top Pre-Stage bulbs stay on so you know the tree is ready for your pass.',
                ),
                const SizedBox(height: 10),
                _numberedStep(
                  2,
                  'Press & hold the red Transbrake button',
                  'Holding the button pulls your car into the Stage beams and lights both Stage bulbs in your lane (marked YOU in gold).',
                ),
                const SizedBox(height: 10),
                _numberedStep(
                  3,
                  'Watch the tree & release on your trigger amber',
                  'Keep holding steady until the tree drops, then lift off the button as cleanly as possible.',
                ),
                const SizedBox(height: 10),
                _calloutBox(
                  color: _amber,
                  icon: Icons.touch_app,
                  title: 'Accidental slip protection',
                  body:
                      'If you let go while waiting for the other car to stage — or within the brief 0.250s finger-adjust window right after both cars stage — the pass resets cleanly without giving you a red light.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.traffic,
            heading: '2. SPORTSMAN vs. PRO TREE',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _modeTile(
                  badge: 'SPORTSMAN (.500)',
                  badgeColor: _gold,
                  description:
                      'Full tree: the 3 amber bulbs flash one at a time, .500s apart, before Green. Focus on the 3rd (bottom) amber as your trigger.',
                ),
                const SizedBox(height: 10),
                _modeTile(
                  badge: 'PRO (.400)',
                  badgeColor: _amber,
                  description:
                      'Pro tree: all 3 amber bulbs flash at the exact same time for .400s before Green. Release immediately on the flash.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.tune,
            heading: '3. DIALING IN YOUR DELAY BOX',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Use the Delay setting (.000 – $maxDialText, starting at $defaultDialText) just like a delay box in the car to fine-tune your hit to your own reaction time and phone touch feel:',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _directionTile(
                        title: 'GOING RED?',
                        action: 'Tap +.001 / +.010',
                        detail: 'Adds delay to slow your hit down',
                        accent: _red,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _directionTile(
                        title: 'LATE / SLOW?',
                        action: 'Tap -.001 / -.010',
                        detail: 'Removes delay to speed your hit up',
                        accent: _green,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Tip: Sportsman and Pro each save their own delay automatically, and your saved setting carries over into Tournaments and Live Head-to-Head.',
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.timer_outlined,
            heading: '4. REACTION TIME & RED LIGHT PENALTY',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _rtLegendRow(
                  value: '.000',
                  color: _gold,
                  label: 'Perfect Light — dead-on green. Lower positive times (like .008 or .015) are sharper.',
                ),
                const SizedBox(height: 8),
                _rtLegendRow(
                  value: '-.008',
                  color: _red,
                  label: 'Red Light Foul — negative numbers mean you left early before Green.',
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _red.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _red.withValues(alpha: 0.65)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'HOW THE RED LIGHT PENALTY WORKS',
                        style: TextStyle(
                          color: _gold,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'In $lastTenWindowSize-pass averages and tournaments, turning on the red bulb cannot help your average as a negative number. Instead, every red light gets a Red Light Penalty:',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          'Red Light Penalty = +$penaltyBaseText + how early you left',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.amberAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _exampleRow(
                        '-.008 red light',
                        '+$penaltyBaseText + .008 = +$exampleShallowScored',
                      ),
                      const SizedBox(height: 4),
                      _exampleRow(
                        '-.025 red light',
                        '+$penaltyBaseText + .025 = +$exampleDeepScored',
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'The deeper you go red, the bigger the penalty added to your average — stay green to keep your standings low!',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.leaderboard,
            heading: '5. SOLO PLAY STYLES & 10-PASS STANDINGS',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bulletItem(
                  'Last $lastTenWindowSize (Leaderboard)',
                  'Tracks your rolling last $lastTenWindowSize passes in the current tree mode. Once you complete $lastTenWindowSize passes, sign in with your NDRL account to submit your average to the $lastTenWindowSize-Pass Standings.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Best of 5',
                  'Runs a quick 5-pass set showing your sharpest green light and 5-pass session average.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Green Streak',
                  'Counts consecutive green lights without fouling. Any red light resets your current streak to 0, while your Personal Best is saved per tree mode.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Spread (5)',
                  'Consistency drill measuring the gap between your quickest and slowest green lights over 5 passes (tighter spread = more consistent).',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.settings_outlined,
            heading: '6. STAGING ORDER, HANDEDNESS & DROP DELAY',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bulletItem(
                  'Stage 1st vs. Stage 2nd',
                  'Stage 1st lets you practice holding on the transbrake while the other car pulls in (0.6s–1.8s). Stage 2nd arms the tree right after you stage.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Right-Hand / Left-Hand',
                  'Moves the transbrake button and your lane bulbs to whichever side feels most comfortable.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Randomize Staging Drop Delay',
                  'Varies the pause after both cars stage so you react to the amber instead of anticipating a fixed rhythm. Always locked ON in tournaments.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _sectionCard(
            icon: Icons.emoji_events_outlined,
            heading: '7. TOURNAMENTS & LIVE HEAD-TO-HEAD',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _bulletItem(
                  'Tournaments',
                  'Fixed-pass qualifying rounds seed you into a daily elimination ladder. Every pass saves live to the NDRL server, and exceeding the Red Light Limit triggers an instant Auto-Forfeit.',
                ),
                const SizedBox(height: 8),
                _bulletItem(
                  'Live Head-to-Head Staging Lanes',
                  'Challenge another online NDRL member in real time (Single Pass, Best of 3, or Best of 5). Once your opponent stages you have 15 seconds to stage. Clean green beats red; on a double red light, the earliest/worst red light loses.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
            label: Text(
              backLabel,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _heroBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _gold.withValues(alpha: 0.55)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.flag_outlined, color: _gold, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NDRL PRACTICE TREE GUIDE',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Everything you need to stage up, dial in your delay box, understand the Red Light Penalty, and compete on the leaderboard, tournaments, and Live Head-to-Head lanes.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required IconData icon,
    required String heading,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: _gold, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  heading,
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 18),
          child,
        ],
      ),
    );
  }

  Widget _numberedStep(int num, String title, String body) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: _gold,
          foregroundColor: Colors.black,
          child: Text(
            '$num',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _calloutBox({
    required Color color,
    required IconData icon,
    required String title,
    required String body,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTile({
    required String badge,
    required Color badgeColor,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            badge,
            style: TextStyle(
              color: badgeColor,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _directionTile({
    required String title,
    required String action,
    required String detail,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: accent,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            action,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 11.5,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rtLegendRow({
    required String value,
    required Color color,
    required String label,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 58,
          padding: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.65)),
          ),
          child: Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  Widget _exampleRow(String left, String right) {
    return Row(
      children: [
        Expanded(
          child: Text(
            left,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          right,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _bulletItem(String title, String body) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          body,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12.5,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
