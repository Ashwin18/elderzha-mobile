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
    final size = MediaQuery.of(context).size;
    final topPad = MediaQuery.of(context).padding.top;
    final heroH = (size.height * .42).clamp(330.0, 400.0).toDouble();
    const purple = Color(0xFF2A1458);
    const green = Color(0xFF0E6B35);

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBE8),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF0A8), Color(0xFFFFFBE8)],
          ),
        ),
        child: SingleChildScrollView(
          child: Column(children: [
            // ── Hero: wordmark + welcome on the left, couple photo right ──
            SizedBox(
              height: heroH + topPad,
              child: Stack(children: [
                Positioned(
                  right: 0,
                  top: topPad,
                  width: size.width * .66,
                  height: heroH - 6,
                  child: ShaderMask(
                    shaderCallback: (r) => const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Colors.transparent, Colors.black],
                      stops: [0, .28],
                    ).createShader(r),
                    blendMode: BlendMode.dstIn,
                    child: Image.asset('assets/images/login_couple.jpg',
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        errorBuilder: (_, __, ___) => const SizedBox()),
                  ),
                ),
                // leaves
                Positioned(
                  left: -14,
                  bottom: 30,
                  child: Transform.rotate(
                    angle: -.6,
                    child: Icon(Icons.eco_rounded,
                        size: 54, color: green.withOpacity(.55)),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(24, topPad + 22, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('Elder',
                            style: GoogleFonts.poppins(
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                color: purple,
                                letterSpacing: -1,
                                height: 1)),
                        Text('Zha',
                            style: GoogleFonts.poppins(
                                fontSize: 34,
                                fontWeight: FontWeight.w900,
                                color: green,
                                letterSpacing: -1,
                                height: 1)),
                        const SizedBox(width: 2),
                        const Padding(
                          padding: EdgeInsets.only(bottom: 18),
                          child: Icon(Icons.eco_rounded, size: 20, color: green),
                        ),
                      ]),
                      const SizedBox(height: 2),
                      Text('Happier Today · Healthier Tomorrow',
                          style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: C.txm)),
                      const SizedBox(height: 26),
                      Text('Welcome to',
                          style: GoogleFonts.poppins(
                              fontSize: 27,
                              fontWeight: FontWeight.w800,
                              color: purple,
                              height: 1.1)),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('Elder',
                            style: GoogleFonts.poppins(
                                fontSize: 33,
                                fontWeight: FontWeight.w900,
                                color: purple,
                                height: 1.1)),
                        Text('Zha!',
                            style: GoogleFonts.poppins(
                                fontSize: 33,
                                fontWeight: FontWeight.w900,
                                color: green,
                                height: 1.1)),
                      ]),
                      Container(
                        width: 120,
                        height: 4,
                        margin: const EdgeInsets.only(top: 6, bottom: 12),
                        decoration: BoxDecoration(
                            color: C.yellowDark,
                            borderRadius: BorderRadius.circular(4)),
                      ),
                      Text('Better day begins.',
                          style: GoogleFonts.poppins(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: purple,
                              height: 1.2)),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: size.width * .5,
                        child: Text('Make time for yourself every day.',
                            style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: C.ink,
                                height: 1.35)),
                      ),
                    ],
                  ),
                ),
              ]),
            ),

            // ── Card: mobile number ──────────────────────────────────────
            Container(
              width: double.infinity,
              constraints: BoxConstraints(
                  minHeight: size.height - heroH - topPad + 20),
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
          ]),
        ),
      ),
    );
  }
}
