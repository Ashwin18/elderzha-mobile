import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/services.dart';
import '../services/plan_state.dart';
import '../screens/challenge/challenge_screens.dart';
import '../screens/alarms/alarm_setup_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/community/community_screen.dart';
import '../screens/reminders/reminder_screen.dart';
import '../screens/offers/offers_screen.dart';
import '../screens/profile/profile_screen.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({
    super.key,
    this.initialIndex = 0,
    this.communityInitialTab = 0,
  });

  final int initialIndex;
  final int communityInitialTab;

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold>
    with SingleTickerProviderStateMixin {
  late int _i;
  int _communityVersion = 0;
  late int _communityInitialTab;
  late AnimationController _spikePulseController;
  late Animation<double> _spikePulseAnim;
  final _labels = ['Home', 'Reminder', 'Spark', 'Offers', 'Profile'];
  final _icons = [
    Icons.home_rounded,
    Icons.notifications_active_rounded,
    Icons.chat_bubble_rounded,
    Icons.card_giftcard_rounded,
    Icons.person_rounded
  ];
  final _iconsOff = [
    Icons.home_outlined,
    Icons.notifications_active_outlined,
    Icons.chat_bubble_outline_rounded,
    Icons.card_giftcard_outlined,
    Icons.person_outline_rounded
  ];
  // Distinct soft color per tab, even when unselected — keeps the
  // bar feeling colorful/lively rather than uniformly gray. Spark
  // (index 2) uses its own dedicated asset, so its entry here is
  // unused but kept for index alignment.
  final _tabColors = [
    const Color(0xFF6C8EE8), // Home — soft blue
    const Color(0xFFB07EDB), // Reminder — soft purple
    C.txl,                    // Spark — unused (own asset)
    const Color(0xFFE8916C), // Offers — soft coral
    const Color(0xFF4FB8A8), // Profile — soft teal
  ];

  @override
  void initState() {
    super.initState();
    _i = widget.initialIndex.clamp(0, 4);
    _communityInitialTab = widget.communityInitialTab.clamp(0, 3);
    // Gentle, always-on pulse for the Spike icon — draws the eye
    // toward community activity, runs continuously regardless of
    // whether the tab is currently selected.
    _spikePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _spikePulseAnim = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _spikePulseController, curve: Curves.easeInOut),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _guardSubscription());
    // If launch day arrives while the app is open, start Day 1 right then.
    PlanState.trial.addListener(_maybeStartGates);
  }

  @override
  void dispose() {
    PlanState.trial.removeListener(_maybeStartGates);
    _spikePulseController.dispose();
    super.dispose();
  }

  // Opening Home asks the server whether the plan is active. If it clearly
  // says no, the blurred "Renew" prompt is drawn over this screen (see
  // PlanLapsedHost) and alarms pause — the user is no longer thrown onto a
  // payment screen. An unclear answer (no network, error) changes nothing.
  Future<void> _guardSubscription() async {
    await PlanState.refresh(force: true);
    // The 100-Day Challenge starts with a compulsory Day 1 rating, but only
    // once the full app is open (never during the Early Bird countdown).
    await PlanState.restoreTrial();
    await PlanState.loadStatus();
    await _maybeStartGates();
  }

  bool _challengeOpen = false;

  // Once the full app is open, each user gets two compulsory first-time steps,
  // in this order: (1) alarm + family setup (skipped during Early Bird
  // sign-up), then (2) Day 1 of the 100-Day Challenge. Neither can be skipped.
  Future<void> _maybeStartGates() async {
    if (!mounted || _challengeOpen || PlanState.prelaunch) return;
    _challengeOpen = true;
    try {
      final info = await OnboardingInfo.fetch();
      if (!mounted || PlanState.prelaunch || PlanState.lapsed.value) return;
      if (info != null && info['alarm_setup_done'] == false) {
        await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const AlarmSetupScreen(afterLaunch: true)));
        if (!mounted) return;
      }
      final st = await ChallengeState.load();
      if (!mounted || st == null || st['baseline_done'] == true) return;
      if (PlanState.prelaunch || PlanState.lapsed.value) return;
      await Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const ChallengeScreen(compulsory: true)));
    } finally {
      _challengeOpen = false;
    }
    ChallengeState.load();
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onOpenReminder: () => setState(() => _i = 1),
        onOpenSpike: () => setState(() {
          _communityInitialTab = 0;
          _communityVersion++;
          _i = 2;
        }),
      ),
      const ReminderScreen(),
      CommunityScreen(
        key: ValueKey('$_communityVersion-$_communityInitialTab'),
        initialTab: _communityInitialTab,
      ),
      const OffersScreen(),
      const ProfileScreen(),
    ];
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: PlanState.trial,
      builder: (context, _, __) => _buildScaffold(screens),
    );
  }

  Widget _buildScaffold(List<Widget> screens) {
    // Early Bird members see only the countdown until launch day: no bottom
    // bar, no other tabs. It unlocks by itself when the server says launched.
    final locked = PlanState.prelaunch;
    if (locked) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, __) => SystemNavigator.pop(),
        child: Scaffold(body: screens[0]),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, __) {
        if (_i != 0) {
          setState(() => _i = 0);
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
        body: IndexedStack(index: _i, children: screens),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: C.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(28),
              topRight: Radius.circular(28),
            ),
            boxShadow: [
              BoxShadow(
                color: C.ink.withOpacity(.10),
                blurRadius: 24,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
              child: Row(
                  children: List.generate(5, (i) {
                final sel = _i == i;
                final isSpike = i == 2;
                return Expanded(
                    child: GestureDetector(
                  onTap: () => setState(() {
                    if (i == 2) {
                      _communityInitialTab = 0;
                      _communityVersion++;
                    }
                    _i = i;
                  }),
                  behavior: HitTestBehavior.opaque,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    isSpike
                        ? AnimatedBuilder(
                            animation: _spikePulseAnim,
                            builder: (context, child) => Transform.scale(
                              scale: _spikePulseAnim.value,
                              child: child,
                            ),
                            child: _buildNavIcon(i, sel, isSpike),
                          )
                        : _buildNavIcon(i, sel, isSpike),
                    SizedBox(height: isSpike ? 3 : 2),
                    Text(_labels[i],
                        style: poppins(9,
                            w: FontWeight.w900, c: sel ? C.yellowDark : _tabColors[i])),
                  ]),
                ));
              })),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavIcon(int i, bool sel, bool isSpike) {
    return AnimatedScale(
      scale: sel ? (isSpike ? 1.12 : 1.15) : 1,
      duration: const Duration(milliseconds: 320),
      curve: Curves.elasticOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: isSpike ? 48 : 42,
        height: isSpike ? 48 : 34,
        margin: EdgeInsets.only(top: isSpike ? 0 : 6),
        decoration: isSpike
            ? null // custom Spike asset already contains its own ring —
                   // avoids a doubled yellow-circle-behind-yellow-ring look
            : BoxDecoration(
                gradient: sel
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFDD66), C.yellow],
                      )
                    : null,
                color: sel ? null : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                boxShadow: sel
                    ? [
                        BoxShadow(
                          color: C.yellow.withOpacity(.35),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
        child: isSpike
            ? Image.asset(
                sel
                    ? 'assets/images/spike_icon_selected.png'
                    : 'assets/images/spike_icon_unselected.png',
                width: 48,
                height: 48,
              )
            : Icon(
                sel ? _icons[i] : _iconsOff[i],
                size: 22,
                color: sel ? C.ink : _tabColors[i],
              ),
      ),
    );
  }
}
