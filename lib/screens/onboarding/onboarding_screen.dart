// lib/screens/onboarding/onboarding_screen.dart
//
// The swipe slides shown before login (A Better Everyday Starts Here →
// Stay Healthy. Stay Active. → More Life. More Possibilities.).
// Nov 2026: redesigned with real photos and feature chips.
//
// Oct 2026: restyled to match the rest of the app — the same yellow-to-
// off-white background, fonts and colours as every other screen — and made
// easier for older eyes: bigger type, bigger buttons, roomier cards, one
// clear message per page. Same public API (`OnboardingScreen`, no-arg
// constructor, AppRoutes.onboarding) and the same navigation: finish or
// skip → register.
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/app_routes.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;
  static const _pageCount = 3;

  Future<void> _next() async {
    if (_page < _pageCount - 1) {
      await _controller.nextPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    } else if (mounted) {
      Navigator.pushReplacementNamed(context, AppRoutes.register);
    }
  }

  void _skip() => Navigator.pushReplacementNamed(context, AppRoutes.register);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: Container(
        decoration: const BoxDecoration(gradient: C.bgGradient),
        child: SafeArea(
          child: Column(
            children: [
              // Logo on the left, a large easy-to-tap Skip on the right.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
                child: Row(children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Image.asset(
                        'assets/images/logo.png',
                        height: 46,
                        errorBuilder: (_, __, ___) => Text('ElderZha',
                            style: poppins(22, w: FontWeight.w800)),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _skip,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(72, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    child: Text('Skip',
                        style: poppins(16, w: FontWeight.w800, c: C.ink)),
                  ),
                ]),
              ),
              Expanded(
                child: PageView(
                  controller: _controller,
                  onPageChanged: (v) => setState(() => _page = v),
                  children: const [
                    _WelcomePage(),
                    _HealthyPage(),
                    _PossibilitiesPage(),
                  ],
                ),
              ),
              _BottomBar(
                page: _page,
                pageCount: _pageCount,
                onNext: _next,
              ),
            ],
          ),
        ),
      ),
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────
//  Shared pieces
// ─────────────────────────────────────────────────────────────────────────
class _Chip {
  const _Chip(this.icon, this.color, this.label, {this.badge});
  final IconData icon;
  final Color color;
  final String label;
  final String? badge; // text shown inside the icon tile instead of the icon
}

/// A photo with soft rounded corners whose top edge melts into the page.
class _Photo extends StatelessWidget {
  const _Photo(this.asset, {required this.height, this.align = Alignment.center});
  final String asset;
  final double height;
  final Alignment align;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black, Colors.black],
            stops: [0, .22, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: Image.asset(asset,
              fit: BoxFit.cover,
              alignment: align,
              errorBuilder: (_, __, ___) => const SizedBox()),
        ),
      );
}

class _ChipCard extends StatelessWidget {
  const _ChipCard(this.chip, {required this.height});
  final _Chip chip;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.94),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: C.yellowBorder.withOpacity(.6)),
          boxShadow: const [
            BoxShadow(
                color: Color(0x14000000), blurRadius: 10, offset: Offset(0, 4)),
          ],
        ),
        child: Row(children: [
          SizedBox(
            width: 34,
            child: chip.badge != null
                ? Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: chip.color.withOpacity(.14),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: chip.color, width: 1.6),
                    ),
                    child: Center(
                      child: Text(chip.badge!,
                          style: poppins(12, w: FontWeight.w900, c: chip.color)),
                    ),
                  )
                : Icon(chip.icon, color: chip.color, size: 30),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(chip.label,
                maxLines: 3,
                style: poppins(13.5, w: FontWeight.w800, c: C.ink, h: 1.18)),
          ),
        ]),
      );
}

/// Two-column grid of chip cards.
class _ChipGrid extends StatelessWidget {
  const _ChipGrid(this.chips, {required this.rowHeight});
  final List<_Chip> chips;
  final double rowHeight;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < chips.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i >= chips.length - 2 ? 0 : 10),
            child: Row(children: [
              Expanded(child: _ChipCard(chips[i], height: rowHeight)),
              const SizedBox(width: 10),
              Expanded(child: _ChipCard(chips[i + 1], height: rowHeight)),
            ]),
          ),
      ]);
}

/// The little yellow "spark" lines next to the headlines.
class _Spark extends StatelessWidget {
  const _Spark();
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: .35,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final w in const [26.0, 18.0, 26.0])
            Container(
              width: w,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 2.5),
              decoration: BoxDecoration(
                  color: C.yellowDark, borderRadius: BorderRadius.circular(4)),
            ),
        ]),
      );
}

TextStyle get _big =>
    poppins(31, w: FontWeight.w900, c: C.ink, h: 1.12).copyWith(letterSpacing: -.6);

// ─────────────────────────────────────────────────────────────────────────
//  Page 1 — A Better Everyday Starts Here
// ─────────────────────────────────────────────────────────────────────────
class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  static const _pillars = [
    (Icons.favorite_rounded, Color(0xFFF59E0B), 'Wellness'),
    (Icons.shield_rounded, Color(0xFFF59E0B), 'Safety'),
    (Icons.groups_rounded, Color(0xFFF59E0B), 'Connect'),
    (Icons.eco_rounded, Color(0xFF65A30D), 'Everyday\nLiving'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final photoH = (box.maxHeight - 250).clamp(170.0, 420.0).toDouble();
      return SingleChildScrollView(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 0),
            child: Column(children: [
              Text("Life Doesn't Retire.",
                  textAlign: TextAlign.center,
                  style: poppins(17, w: FontWeight.w800, c: C.ink, h: 1.2)
                      .copyWith(fontStyle: FontStyle.italic)),
              Container(
                width: 150,
                height: 4,
                margin: const EdgeInsets.only(top: 3, bottom: 12),
                decoration: BoxDecoration(
                    color: C.yellowDark, borderRadius: BorderRadius.circular(4)),
              ),
              Stack(clipBehavior: Clip.none, children: [
                Padding(
                  padding: const EdgeInsets.only(right: 30),
                  child: Text('A Better\nEveryday\nStarts Here',
                      textAlign: TextAlign.center,
                      style: _big.copyWith(fontSize: 34)),
                ),
                const Positioned(right: 0, top: 4, child: _Spark()),
              ]),
              const SizedBox(height: 10),
              Text('A thoughtfully designed\neveryday companion\nfor people 50+.',
                  textAlign: TextAlign.center,
                  style: poppins(16, w: FontWeight.w600, c: C.ink, h: 1.35)),
            ]),
          ),
          const SizedBox(height: 4),
          Stack(alignment: Alignment.bottomCenter, children: [
            _Photo('assets/images/intro_family.jpg',
                height: photoH, align: Alignment.topCenter),
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.95),
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 12,
                      offset: Offset(0, 4)),
                ],
              ),
              child: Row(children: [
                for (final p in _pillars)
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(p.$1, color: p.$2, size: 24),
                      const SizedBox(height: 3),
                      Text(p.$3,
                          textAlign: TextAlign.center,
                          style: poppins(11, w: FontWeight.w700, c: C.ink, h: 1.1)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ]),
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  Page 2 — Stay Healthy. Stay Active.
// ─────────────────────────────────────────────────────────────────────────
class _HealthyPage extends StatelessWidget {
  const _HealthyPage();

  static const _chips = [
    _Chip(Icons.spa_rounded, Color(0xFFF59E0B), 'Yoga &\nPranayama'),
    _Chip(Icons.self_improvement_rounded, Color(0xFFEA7A1A), 'Meditation\n& Mindfulness'),
    _Chip(Icons.directions_run_rounded, Color(0xFFF59E0B), 'Fitness &\nStep Count'),
    _Chip(Icons.emoji_events_rounded, Color(0xFFF59E0B), '100-Day\nChallenge'),
    _Chip(Icons.medication_rounded, Color(0xFFEA5B2D), 'Food &\nMedicine\nReminders'),
    _Chip(Icons.edit_note_rounded, Color(0xFFE29A12), 'Daily\nDiary'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final photoH = (box.maxHeight - 440).clamp(110.0, 260.0).toDouble();
      return SingleChildScrollView(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: double.infinity,
                child: Stack(clipBehavior: Clip.none, children: [
                  Text('Stay Healthy.\nStay Active.', style: _big),
                  const Positioned(right: 6, top: 4, child: _Spark()),
                ]),
              ),
              const SizedBox(height: 8),
              Text('Simple ways to care for your body, mind and daily routine.',
                  style: poppins(15.5, w: FontWeight.w600, c: C.ink, h: 1.35)),
            ]),
          ),
          const SizedBox(height: 4),
          _Photo('assets/images/intro_yoga.jpg',
              height: photoH, align: Alignment.topCenter),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ChipGrid(_chips, rowHeight: 62),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            child: Column(children: [
              Text('Build healthier habits,\none day at a time.',
                  textAlign: TextAlign.center,
                  style: poppins(17, w: FontWeight.w800, c: C.ink, h: 1.25)
                      .copyWith(fontStyle: FontStyle.italic)),
              Container(
                width: 140,
                height: 4,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                    color: C.yellowDark, borderRadius: BorderRadius.circular(4)),
              ),
            ]),
          ),
        ]),
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  Page 3 — More Life. More Possibilities.
// ─────────────────────────────────────────────────────────────────────────
class _PossibilitiesPage extends StatelessWidget {
  const _PossibilitiesPage();

  static const _chips = [
    _Chip(Icons.health_and_safety_rounded, Color(0xFFD62F3A), 'Fall\nDetection\n& SOS'),
    _Chip(Icons.event_available_rounded, Color(0xFFF59E0B), 'Special-Day\nReminders'),
    _Chip(Icons.account_tree_rounded, Color(0xFFF59E0B), 'Family Tree\n& Memories'),
    _Chip(Icons.mic_rounded, Color(0xFFEA7A1A), 'Live Story\nSharing'),
    _Chip(Icons.forum_rounded, Color(0xFFF59E0B), 'Discussions\n& Polls'),
    _Chip(Icons.local_offer_rounded, Color(0xFFE29A12), 'Useful\nUpdates &\nSenior Offers'),
    _Chip(Icons.menu_book_rounded, Color(0xFFE0502D), 'Magazine\n& Learning'),
    _Chip(Icons.task_alt_rounded, Color(0xFFEA7A1A), 'Activities,\nEvents &\nCommunity'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final photoH = (box.maxHeight - 480).clamp(90.0, 240.0).toDouble();
      return SingleChildScrollView(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: double.infinity,
                child: Stack(clipBehavior: Clip.none, children: [
                  Text('More Life.\nMore Possibilities.',
                      style: _big.copyWith(fontSize: 29)),
                  const Positioned(right: 6, top: 0, child: _Spark()),
                ]),
              ),
              const SizedBox(height: 8),
              Text('Stay safe, stay connected, and explore more every day.',
                  style: poppins(15, w: FontWeight.w600, c: C.ink, h: 1.35)),
            ]),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ChipGrid(_chips, rowHeight: 68),
          ),
          const SizedBox(height: 6),
          _Photo('assets/images/intro_couple_phone.jpg',
              height: photoH, align: Alignment.topCenter),
        ]),
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────
//  Bottom bar: progress dots + one big, clear button
// ─────────────────────────────────────────────────────────────────────────
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.page,
    required this.pageCount,
    required this.onNext,
  });
  final int page;
  final int pageCount;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final last = page == pageCount - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.92),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x14000000), blurRadius: 20, offset: Offset(0, -6)),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            pageCount,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == page ? 30 : 10,
              height: 10,
              decoration: BoxDecoration(
                color: i == page ? C.ink : C.ink.withOpacity(.18),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Material(
          color: C.yellow,
          borderRadius: BorderRadius.circular(20),
          elevation: 3,
          shadowColor: C.yellowDark.withOpacity(.5),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onNext,
            child: SizedBox(
              width: double.infinity,
              height: 60,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(last ? 'Get Started' : 'Next',
                    style: poppins(18, w: FontWeight.w800, c: C.ink)),
                const SizedBox(width: 10),
                const Icon(Icons.arrow_forward_rounded, color: C.ink, size: 26),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── shared styles ───────────────────────────────────────────────────────
