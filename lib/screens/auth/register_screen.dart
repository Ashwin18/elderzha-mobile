import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_routes.dart';
import '../../providers/auth_provider.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _phoneCtrl = TextEditingController();
  bool _loading = false;

  void _send() async {
    final phone = _phoneCtrl.text.trim();
    if (!RegExp(r'^[0-9]{10}$').hasMatch(phone)) {
      _snack('Please enter a valid 10-digit mobile number');
      return;
    }
    setState(() => _loading = true);
    final ok = await context.read<AuthProvider>().phoneLogin(phone);
    setState(() => _loading = false);
    if (!mounted) return;
    if (ok) {
      Navigator.pushNamed(context, AppRoutes.otp, arguments: {'phone': phone});
    } else {
      _snack(context.read<AuthProvider>().error ?? 'Failed to send OTP');
    }
  }

  void _snack(String m, {bool ok = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(m, style: GoogleFonts.poppins(fontSize: 15)),
          backgroundColor: ok ? C.green : C.red,
          duration: const Duration(seconds: 3)));

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    const purple = Color(0xFF2A1458);
    const green = Color(0xFF0E6B35);

    Widget pill(IconData icon, String label) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(.85),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: C.yellowBorder),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: const Color(0xFFEA8A00)),
            const SizedBox(width: 6),
            Text(label,
                style: GoogleFonts.poppins(
                    fontSize: 13, fontWeight: FontWeight.w700, color: C.ink)),
          ]),
        );

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBE8),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFEE9A), Color(0xFFFFF8D6), Color(0xFFFFFBE8)],
            stops: [0, .5, 1],
          ),
        ),
        child: LayoutBuilder(builder: (context, box) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // ── Top: wordmark + welcome + feature chips ───────────────
                  Stack(children: [
                    // soft decorative shapes (no photo)
                    Positioned(
                      right: -60,
                      top: topPad - 30,
                      child: Container(
                        width: 220,
                        height: 220,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(.35),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 22,
                      top: topPad + 18,
                      child: Transform.rotate(
                        angle: .5,
                        child: Icon(Icons.eco_rounded,
                            size: 64, color: green.withOpacity(.75)),
                      ),
                    ),
                    Positioned(
                      right: 78,
                      top: topPad + 84,
                      child: Transform.rotate(
                        angle: -.6,
                        child: Icon(Icons.eco_rounded,
                            size: 34, color: green.withOpacity(.45)),
                      ),
                    ),
                    Positioned(
                      left: -14,
                      bottom: 6,
                      child: Icon(Icons.favorite_rounded,
                          size: 46, color: const Color(0xFFFFC300).withOpacity(.35)),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(24, topPad + 22, 24, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Text('Elder',
                                style: GoogleFonts.poppins(
                                    fontSize: 32, fontWeight: FontWeight.w900,
                                    color: purple, letterSpacing: -1, height: 1)),
                            Text('Zha',
                                style: GoogleFonts.poppins(
                                    fontSize: 32, fontWeight: FontWeight.w900,
                                    color: green, letterSpacing: -1, height: 1)),
                          ]),
                          const SizedBox(height: 3),
                          Text('Happier Today · Healthier Tomorrow',
                              style: GoogleFonts.poppins(
                                  fontSize: 11.5, fontWeight: FontWeight.w600,
                                  color: C.txm)),
                          const SizedBox(height: 28),
                          Text('Welcome to',
                              style: GoogleFonts.poppins(
                                  fontSize: 30, fontWeight: FontWeight.w800,
                                  color: purple, height: 1.1)),
                          Row(children: [
                            Text('Elder',
                                style: GoogleFonts.poppins(
                                    fontSize: 38, fontWeight: FontWeight.w900,
                                    color: purple, height: 1.15)),
                            Text('Zha!',
                                style: GoogleFonts.poppins(
                                    fontSize: 38, fontWeight: FontWeight.w900,
                                    color: green, height: 1.15)),
                          ]),
                          Container(
                            width: 120, height: 5,
                            margin: const EdgeInsets.only(top: 4, bottom: 14),
                            decoration: BoxDecoration(
                                color: C.yellowDark,
                                borderRadius: BorderRadius.circular(4)),
                          ),
                          Text('Better day begins.',
                              style: GoogleFonts.poppins(
                                  fontSize: 20, fontWeight: FontWeight.w800,
                                  color: purple, height: 1.2)),
                          const SizedBox(height: 4),
                          Text('Make time for yourself every day.',
                              style: GoogleFonts.poppins(
                                  fontSize: 15.5, fontWeight: FontWeight.w500,
                                  color: C.ink, height: 1.4)),
                          const SizedBox(height: 18),
                          Wrap(spacing: 8, runSpacing: 8, children: [
                            pill(Icons.favorite_rounded, 'Wellness'),
                            pill(Icons.shield_rounded, 'Safety'),
                            pill(Icons.groups_rounded, 'Community'),
                          ]),
                        ],
                      ),
                    ),
                  ]),

            // ── Card: mobile number ──────────────────────────────────────
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 0),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.97),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 20,
                      offset: Offset(0, -6)),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Enter your mobile number',
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: C.ink)),
                  const SizedBox(height: 14),

                  // Phone input
                  Container(
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFFAE3),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: C.yellow, width: 2.5)),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 18),
                        decoration: BoxDecoration(
                          border: Border(
                              right: BorderSide(color: C.yellow, width: 1.5)),
                        ),
                        child: Text('+91',
                            style: GoogleFonts.poppins(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: C.ink)),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(10),
                          ],
                          style: GoogleFonts.poppins(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: C.ink,
                              letterSpacing: 2),
                          decoration: InputDecoration(
                            hintText: '98XXXXXXXX',
                            hintStyle: GoogleFonts.poppins(
                                fontSize: 20, color: C.txl, letterSpacing: 1),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 18),
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                    ]),
                  ),

                  const SizedBox(height: 16),

                  // Reassurance
                  Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                          color: Color(0xFFE8F7EC), shape: BoxShape.circle),
                      child: const Icon(Icons.verified_user_rounded,
                          size: 26, color: green),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        "We'll send a 4-digit OTP\nto verify your number.",
                        style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: C.txm,
                            height: 1.4),
                      ),
                    ),
                  ]),

                  const SizedBox(height: 22),

                  // Send OTP — the existing button, unchanged
                  _loading
                      ? const Center(
                          child: SizedBox(
                              width: 32,
                              height: 32,
                              child:
                                  CircularProgressIndicator(color: C.ink)))
                      : GestureDetector(
                          onTap: _send,
                          child: Container(
                            width: double.infinity,
                            height: 60,
                            decoration: BoxDecoration(
                                color: C.ink,
                                borderRadius: BorderRadius.circular(16)),
                            child: Center(
                              child: Text('Send OTP  →',
                                  style: GoogleFonts.poppins(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      color: C.yellow)),
                            ),
                          ),
                        ),

                  const SizedBox(height: 22),

                  Row(children: [
                    Expanded(child: Divider(color: C.bd, thickness: 1)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text('or',
                          style: GoogleFonts.poppins(
                              fontSize: 14, color: C.txl)),
                    ),
                    Expanded(child: Divider(color: C.bd, thickness: 1)),
                  ]),

                  const SizedBox(height: 18),

                  // Returning user
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFAE3),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: C.yellowBorder),
                    ),
                    child: Column(children: [
                      Text('Already registered?',
                          style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: C.ink)),
                      const SizedBox(height: 4),
                      Text(
                        'Enter your same number above.\nWe will send an OTP to log you in.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            color: C.txm,
                            height: 1.5),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
