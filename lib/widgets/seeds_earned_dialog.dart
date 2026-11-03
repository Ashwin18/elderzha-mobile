import 'package:flutter/material.dart';

import '../services/referral_service.dart';
import '../theme/app_theme.dart';

/// Soft yellow page background used by all the Refer & Earn screens.
class ReferBackground extends StatelessWidget {
  const ReferBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFEE9A), Color(0xFFFFF8D6), Color(0xFFFFFCEF)],
            stops: [0, .45, 1],
          ),
        ),
        child: child,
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
                  style: poppins(22, w: FontWeight.w900, c: Colors.white)),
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
                child: Text('We have also planted 1 tree for a greener tomorrow.',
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
