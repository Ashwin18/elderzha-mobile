// lib/screens/profile/refer_screen.dart
//
// Refer & Earn: the hero page. Members who have paid see what they earn
// (Zha Seeds + a tree per successful referral), a Share Invite Link button
// and a shortcut to My Referrals. Everyone else sees a gentle
// "unlocks after your first payment" note.
import 'package:flutter/material.dart';

import '../../services/feature_flags.dart';
import '../../services/referral_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/seeds_earned_dialog.dart';
import 'my_referrals_screen.dart';
import 'refer_share_screen.dart';

class ReferScreen extends StatefulWidget {
  const ReferScreen({super.key});

  @override
  State<ReferScreen> createState() => _ReferScreenState();
}

class _ReferScreenState extends State<ReferScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final d = await ReferralService.load();
    if (!mounted) return;
    setState(() {
      _data = d;
      _failed = d == null;
      _loading = false;
    });
    final unseen = int.tryParse('${d?['unseen_seeds'] ?? 0}') ?? 0;
    if (unseen > 0 && mounted) {
      FeatureFlags.unseenSeeds = 0;
      await showSeedsEarnedDialog(context, unseen, onViewReferrals: _openMy);
    }
    if (mounted && d != null) {
      final total = int.tryParse('${d['seeds_total'] ?? 0}') ?? 0;
      await maybeShowTreeGrown(context, total, onKeepReferring: _openShare);
    }
  }

  int get _per => int.tryParse('${_data?['seeds_per_referral'] ?? 100}') ?? 100;

  void _openMy() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const MyReferralsScreen()));

  void _openShare() {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ReferShareScreen(
                  link: _data!['link']?.toString() ?? '',
                  code: _data!['code']?.toString() ?? '',
                  message: _data!['share_text']?.toString() ?? '',
                )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8D6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: C.ink,
        centerTitle: true,
        title: Image.asset('assets/images/logo.png',
            height: 34,
            errorBuilder: (_, __, ___) => Text('ElderZha',
                style: poppins(20, w: FontWeight.w800, c: C.ink))),
      ),
      body: ReferBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: C.yellowDark))
            : _failed
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Could not load. Check your internet.',
                          style: poppins(13, c: C.txm)),
                      TextButton(onPressed: _load, child: const Text('Retry')),
                    ]),
                  )
                : RefreshIndicator(
                    color: C.yellowDark,
                    onRefresh: _load,
                    child: _data!['eligible'] == true ? _body() : _locked(),
                  ),
      ),
    );
  }

  Widget _locked() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 30, 22, 30),
        children: [
          referImg('ref_sprout_big.png', height: 120),
          const SizedBox(height: 16),
          Text('Refer & Grow unlocks soon',
              textAlign: TextAlign.center,
              style: poppins(22, w: FontWeight.w900, c: C.ink)),
          const SizedBox(height: 10),
          Text(
            'Once your first payment is done, you can invite your friends and family to ElderZha and earn Zha Seeds from here.',
            textAlign: TextAlign.center,
            style: poppins(15, w: FontWeight.w500, c: C.txm, h: 1.5),
          ),
        ],
      );

  Widget _statCard(Widget icon, String big, String small) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: C.yellow, width: 1.6),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1F000000), blurRadius: 12, offset: Offset(0, 5)),
            ],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: 40, child: Center(child: icon)),
            const SizedBox(height: 6),
            Text(big,
                textAlign: TextAlign.center,
                style: poppins(19, w: FontWeight.w900, c: C.ink, h: 1.1)),
            Text(small,
                textAlign: TextAlign.center,
                style: poppins(12, w: FontWeight.w700, c: C.ink, h: 1.2)),
          ]),
        ),
      );

  Widget _body() {
    final stats = Map<String, dynamic>.from(_data!['stats'] as Map? ?? {});
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        // Headline
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 2, 22, 0),
          child: Column(children: [
            Stack(alignment: Alignment.center, children: [
              Container(
                height: 22,
                margin: const EdgeInsets.only(top: 22, left: 24, right: 24),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE680),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Text('Refer & Grow',
                  style: poppins(36, w: FontWeight.w900, c: C.ink, h: 1.1)
                      .copyWith(fontStyle: FontStyle.italic, letterSpacing: -.8)),
            ]),
            const SizedBox(height: 8),
            Text(
              'Bring more friends to ElderZha and create a healthier, happier and greener community!',
              textAlign: TextAlign.center,
              style: poppins(15.5, w: FontWeight.w600, c: C.ink, h: 1.4),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        // Hero photo, melting into the page at the top and bottom
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
            stops: [0, .12, .8, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: SizedBox(
            height: 250,
            width: double.infinity,
            child: Image.asset('assets/images/ref_hero.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => const SizedBox()),
          ),
        ),
        // Three benefit cards, tucked up over the photo's foot
        Transform.translate(
          offset: const Offset(0, -34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _statCard(const SeedBadge(size: 40), '$_per', 'Zha Seeds\nper referral'),
                const SizedBox(width: 10),
                _statCard(referImg('ref_sprout.png', height: 40), '5,000',
                    'Zha Seeds\n= 1 Tree'),
                const SizedBox(width: 10),
                _statCard(referImg('ref_people.png', height: 36), 'More Friends,',
                    'More Impact'),
              ]),
            ),
          ),
        ),
        // Tagline + sprout
        Transform.translate(
          offset: const Offset(0, -18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(children: [
              referImg('ref_sprout_soil.png', height: 62),
              const Spacer(),
              Text('Refer Today.\nGrow Seeds.\nPlant Trees.',
                  textAlign: TextAlign.right,
                  style: poppins(16, w: FontWeight.w800, c: C.ink, h: 1.3)),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Column(children: [
            _bigButton(Icons.share_rounded, 'Invite a Friend Now', _openShare),
            const SizedBox(height: 16),
            // My referrals shortcut
            GestureDetector(
              onTap: _openMy,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.yellowBorder),
                ),
                child: Row(children: [
                  const SeedBadge(size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('My Referrals',
                          style: poppins(16, w: FontWeight.w800, c: C.ink)),
                      Text(
                          '${stats['successful'] ?? 0} successful · ${_data!['seeds_total'] ?? 0} Zha Seeds',
                          style: poppins(12.5, c: C.txm)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: C.ink),
                ]),
              ),
            ),
          ]),
        ),
      ],
    );
  }

  /// Big yellow call-to-action, as in the design.
  Widget _bigButton(IconData icon, String label, VoidCallback onTap) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Ink(
            height: 62,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFFFFD84A), Color(0xFFFFC300)]),
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x40B58300), blurRadius: 14, offset: Offset(0, 6)),
              ],
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: C.ink, size: 24),
              const SizedBox(width: 10),
              Text(label, style: poppins(18, w: FontWeight.w900, c: C.ink)),
              const SizedBox(width: 10),
              const Icon(Icons.arrow_forward_rounded, color: C.ink, size: 24),
            ]),
          ),
        ),
      );
}
