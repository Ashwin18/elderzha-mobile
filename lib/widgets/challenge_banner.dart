import 'package:flutter/material.dart';

import '../screens/challenge/challenge_screens.dart';
import '../services/challenge_service.dart';
import '../theme/app_theme.dart';
import '../utils/ez_dates.dart';

/// Slim strip in the Home list, under "A day in my life": "Day 12 of 100". Hidden until the user
/// has done their Day 1 ratings. On Day 100 it turns into the check-in prompt.
class ChallengeBanner extends StatelessWidget {
  const ChallengeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: ChallengeState.status,
      builder: (context, st, _) {
        if (st == null || st['baseline_done'] != true) {
          return const SizedBox.shrink();
        }
        final day = int.tryParse('${st['day_number'] ?? 1}') ?? 1;
        final total = int.tryParse('${st['total_days'] ?? 100}') ?? 100;
        final unlocked = st['day100_unlocked'] == true;
        final done = st['day100_done'] == true;
        final progress = (day / total).clamp(0.0, 1.0);

        final unlockDate = parseYmd(st['day100_date']);
        final shownDay = day > total ? total : day;
        final pct = (progress * 100).round();

        // Under the bar: when the Day 100 check-in opens, or what to do now.
        final String? action = done ? 'View report' : (unlocked ? 'Start' : null);
        final String opensLine = unlockDate != null
            ? 'Day 100 opens on ${fmtDay(unlockDate)}'
            : 'Day 100 opens 100 days after Day 1';

        return GestureDetector(
          onTap: () async {
            if (unlocked && !done) {
              // Day 100 is here: open the final check-in.
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ChallengeScreen(day100: true)));
              ChallengeState.load();
            } else if (done) {
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ChallengeReportScreen()));
              ChallengeState.load();
            } else {
              // Not Day 100 yet: nothing to fill in today.
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(unlockDate != null
                    ? 'Your Day 100 check-in opens on ${fmtDay(unlockDate)}.'
                    : 'Your Day 100 check-in opens 100 days after Day 1.'),
              ));
            }
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFF6CC), Color(0xFFFFE680)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: C.yellowBorder),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 12,
                    offset: Offset(0, 5)),
              ],
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              // Calendar tile
              Container(
                width: 66,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFEA7A1A), width: 2.5),
                ),
                child: Column(children: [
                  Container(
                    height: 16,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEA7A1A),
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(9)),
                    ),
                  ),
                  Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('100',
                              style: poppins(23, w: FontWeight.w900, c: C.ink, h: 1)),
                          Text('DAYS',
                              style: poppins(11, w: FontWeight.w800,
                                  c: const Color(0xFFEA7A1A), h: 1.1)),
                        ]),
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        done
                            ? 'You finished the\n100-Day Challenge!'
                            : '100-Day Better\nLiving Challenge',
                        style: poppins(17, w: FontWeight.w900, c: C.ink, h: 1.15),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        unlocked && !done
                            ? 'Your Day 100 check-in is ready!'
                            : 'Small daily habits. A happier, healthier you.',
                        style: poppins(12, w: FontWeight.w600, c: C.txm, h: 1.3),
                      ),
                    ]),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 128),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.85),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Day $shownDay of $total',
                            style: poppins(13, w: FontWeight.w900, c: C.ink)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 8,
                            backgroundColor: const Color(0xFFE9E3C8),
                            valueColor:
                                const AlwaysStoppedAnimation<Color>(C.yellowDark),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text('$pct%',
                              style: poppins(11, w: FontWeight.w800, c: C.txm)),
                        ),
                        const SizedBox(height: 4),
                        if (action != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                                color: C.yellow,
                                borderRadius: BorderRadius.circular(12)),
                            child: Center(
                              child: Text(action,
                                  style: poppins(12.5, w: FontWeight.w900, c: C.ink)),
                            ),
                          )
                        else
                          Text(opensLine,
                              style: poppins(11.5, w: FontWeight.w800, c: C.ink, h: 1.25)),
                      ]),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}
