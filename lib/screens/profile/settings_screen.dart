// lib/screens/profile/settings_screen.dart
//
// One place for app settings. For now: AutoPay (monthly renewal) with an
// enable / disable switch. More settings can be added as new sections.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../services/plan_state.dart';
import '../../services/services.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_routes.dart';
import '../../widgets/plan_status_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _subService = SubscriptionService();
  bool _loading = true;
  bool _saving = false;
  Map<String, dynamic>? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await _subService.getAutoPayStatus();
    if (!mounted) return;
    setState(() {
      _status = res == null ? null : Map<String, dynamic>.from(res);
      _loading = false;
    });
  }

  bool get _autoPayActive {
    final status = _status;
    if (status == null) return false;
    final a = '${status['auto_pay_status']}'.toLowerCase();
    final r = '${status['razorpay_status']}'.toLowerCase();
    final enabled = status['auto_pay_enabled'] != false;
    return enabled && (a == 'active' || r == 'active' || r == 'authenticated');
  }

  bool get _inTrial =>
      _status?['trial'] is Map && (_status!['trial'] as Map)['in_trial'] == true;

  Future<void> _disableAutoPay() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Disable AutoPay?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w800)),
        content: Text(
          _inTrial
              ? 'You will not be charged. You can keep using ElderZha until your free trial ends.'
              : 'Your current subscription remains active until the paid period ends. Future monthly renewals will stop.',
          style: GoogleFonts.poppins(fontSize: 14, color: AppColors.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep enabled',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700, color: AppColors.ink)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Disable',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700, color: AppColors.red)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _saving = true);
    final res = await _subService.cancelSubscription();
    if (!mounted) return;
    setState(() => _saving = false);
    final ok = res['status'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['message']?.toString() ??
              (ok ? 'AutoPay disabled' : 'Could not disable AutoPay'),
          style: GoogleFonts.poppins(),
        ),
        backgroundColor: ok ? AppColors.green : AppColors.red,
      ),
    );
    await _load();
    unawaited(PlanState.loadStatus());
  }

  void _enableAutoPay() {
    Navigator.pushNamed(context, AppRoutes.autopaySetup).then((_) {
      _load();
      unawaited(PlanState.loadStatus());
    });
  }

  @override
  Widget build(BuildContext context) {
    final on = _autoPayActive;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Column(children: [
        Container(
          width: double.infinity,
          color: AppColors.yellow,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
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
                        color: AppColors.ink, size: 18),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Settings',
                          style: GoogleFonts.poppins(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink)),
                      Text('Manage your app',
                          style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.yellowDeep)),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.yellowDark))
              : ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    // Plan: started / ends, days left and renewal (moved here
                    // from the Profile card).
                    const PlanStatusCard(),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text('PAYMENTS',
                          style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .8,
                              color: AppColors.inkMuted)),
                    ),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.bgCard,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: on ? AppColors.greenLight : AppColors.bgMuted,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(Icons.autorenew_rounded,
                                  color: on ? AppColors.green : AppColors.inkMuted,
                                  size: 28),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('AutoPay',
                                      style: GoogleFonts.poppins(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.ink)),
                                  Text(on ? 'Enabled' : 'Disabled',
                                      style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: on
                                              ? AppColors.green
                                              : AppColors.inkMuted)),
                                ],
                              ),
                            ),
                            Transform.scale(
                              scale: 1.15,
                              child: Switch(
                                value: on,
                                activeColor: AppColors.green,
                                inactiveThumbColor: AppColors.inkLight,
                                onChanged: _saving
                                    ? null
                                    : (v) => v ? _enableAutoPay() : _disableAutoPay(),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 14),
                          Text(
                            on
                                ? 'Your subscription renews automatically every month through Razorpay. Turn it off only if you do not want the next monthly renewal.'
                                : 'AutoPay is off. Turn it on to renew your plan automatically — nothing is charged until your current plan ends.',
                            style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                color: AppColors.inkMuted,
                                height: 1.5),
                          ),
                          if (_saving) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(
                                color: AppColors.yellowDark, minHeight: 3),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ]),
    );
  }
}
