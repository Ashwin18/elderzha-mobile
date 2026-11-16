import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/referral_service.dart';
import '../theme/app_theme.dart';

/// Zha Seeds needed for one tree.
const int kSeedsPerTree = 5000;

/// Plain app background used by all the Refer & Earn screens.
class ReferBackground extends StatelessWidget {
  const ReferBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(color: C.bg, child: child);
}

/// Yellow header band with a back button: the same look as Settings, so the
/// Refer & Earn screens feel like the rest of the app.
class ReferHeader extends StatelessWidget {
  const ReferHeader({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: C.yellow,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: Row(children: [
              GestureDetector(
                onTap: () => Navigator.maybePop(context),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: C.ink, size: 18),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: poppins(22, w: FontWeight.w800, c: C.ink, h: 1.15)),
                  if (subtitle != null)
                    Text(subtitle!, style: poppins(12.5, c: C.txm, h: 1.3)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// A Refer & Earn illustration from assets/images (falls back to nothing).
Widget referImg(String name, {double? width, double? height, BoxFit fit = BoxFit.contain}) =>
    Image.asset('assets/images/$name',
        width: width,
        height: height,
        fit: fit,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => SizedBox(width: width, height: height));

/// Gold "Zha Seed" icon used across Refer & Earn.
class SeedBadge extends StatelessWidget {
  const SeedBadge({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Image.asset('assets/images/ref_seed.png',
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => Container(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFE27A), Color(0xFFF0A500)],
                    ),
                  ),
                  child: Icon(Icons.eco_rounded, color: Colors.white, size: size * .55),
                )),
      );
}

/// "Hooray! You earned N Zha Seeds!" — shown once after a friend's first
/// payment. [onViewReferrals] opens the My Referrals page.
Future<void> showSeedsEarnedDialog(BuildContext context, int seeds,
    {VoidCallback? onViewReferrals}) async {
  ReferralService.markSeen();
  await showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(.5),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF3B8), Color(0xFFFFFCEF)],
          ),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ShaderMask(
            shaderCallback: (r) => const RadialGradient(
              radius: .75,
              colors: [Colors.black, Colors.black, Colors.transparent],
              stops: [0, .62, 1],
            ).createShader(r),
            blendMode: BlendMode.dstIn,
            child: referImg('ref_tree_big.png', height: 170, fit: BoxFit.cover),
          ),
          Transform.translate(
            offset: const Offset(0, -8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E7A43),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text('🎉  Hooray!',
                  style: poppins(22, w: FontWeight.w800, c: Colors.white)),
            ),
          ),
          const SizedBox(height: 6),
          const SizedBox(height: 4),
          Text('You earned $seeds Zha Seeds!',
              textAlign: TextAlign.center,
              style: poppins(18, w: FontWeight.w800, c: C.ink)),
          const SizedBox(height: 8),
          Text('Your friend has completed the trial and made the first payment.',
              textAlign: TextAlign.center,
              style: poppins(13.5, c: C.txm, h: 1.45)),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F6EC),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              referImg('ref_trees.png', width: 52),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Collect 5,000 Zha Seeds and we plant a tree for you.',
                    style: poppins(13, w: FontWeight.w700, c: const Color(0xFF1E7A43), h: 1.4)),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                onViewReferrals?.call();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: C.yellow,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text('View My Referrals',
                  style: poppins(15, w: FontWeight.w800, c: C.ink)),
            ),
          ),
        ]),
      ),
    ),
  );
}


String _commas(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Shows the "Tree Grown!" popup once for each new tree (every 5,000 seeds).
Future<void> maybeShowTreeGrown(BuildContext context, int seedsTotal,
    {VoidCallback? onKeepReferring}) async {
  final trees = seedsTotal ~/ kSeedsPerTree;
  if (trees <= 0) return;
  int seen = 0;
  try {
    final sp = await SharedPreferences.getInstance();
    seen = sp.getInt('ref_trees_seen') ?? 0;
    if (trees <= seen) return;
    await sp.setInt('ref_trees_seen', trees);
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  final newTrees = trees - seen;
  final used = newTrees * kSeedsPerTree;
  await showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(.5),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: Stack(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF3B8), Color(0xFFFFFCEF)],
            ),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ShaderMask(
              shaderCallback: (r) => const RadialGradient(
                radius: .75,
                colors: [Colors.black, Colors.black, Colors.transparent],
                stops: [0, .62, 1],
              ).createShader(r),
              blendMode: BlendMode.dstIn,
              child: referImg('ref_tree_big.png', height: 190, fit: BoxFit.cover),
            ),
            Transform.translate(
              offset: const Offset(0, -10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E7A43),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text('🎉  Tree Grown!',
                    style: poppins(24, w: FontWeight.w800, c: Colors.white)),
              ),
            ),
            Text('Congratulations!',
                style: poppins(24, w: FontWeight.w800, c: C.ink)),
            const SizedBox(height: 6),
            Text(
              "You've collected ${_commas(used)} Zha Seeds and planted $newTrees ${newTrees == 1 ? 'tree' : 'trees'} through your referrals.",
              textAlign: TextAlign.center,
              style: poppins(14.5, w: FontWeight.w500, c: C.txm, h: 1.45),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: C.yellowBorder),
              ),
              child: Row(children: [
                const SeedBadge(size: 42),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_commas(used),
                        style: poppins(18, w: FontWeight.w800, c: C.ink, h: 1.1)),
                    Text('Seeds Used', style: poppins(12, c: C.txm)),
                  ]),
                ),
                Container(width: 1, height: 36, color: C.bd),
                const SizedBox(width: 12),
                referImg('ref_trees.png', height: 40),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$newTrees',
                      style: poppins(18, w: FontWeight.w800, c: C.ink, h: 1.1)),
                  Text(newTrees == 1 ? 'Tree Planted' : 'Trees Planted',
                      style: poppins(12, c: C.txm)),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onKeepReferring?.call();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: C.yellow,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: FittedBox(
                  child: Text('Keep Referring & Plant More Trees  →',
                      style: poppins(15, w: FontWeight.w800, c: C.ink)),
                ),
              ),
            ),
          ]),
        ),
        Positioned(
          right: 6,
          top: 4,
          child: IconButton(
            onPressed: () => Navigator.pop(ctx),
            icon: const Icon(Icons.close_rounded, color: C.ink, size: 26),
          ),
        ),
      ]),
    ),
  );
}
