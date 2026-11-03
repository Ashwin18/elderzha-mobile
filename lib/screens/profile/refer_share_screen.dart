// lib/screens/profile/refer_share_screen.dart
//
// Share Invite Link: the member's invite link and code, quick WhatsApp /
// SMS / Copy / More options and a ready-made message (editable) to send.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../theme/app_theme.dart';
import '../../widgets/seeds_earned_dialog.dart';

class ReferShareScreen extends StatefulWidget {
  const ReferShareScreen({
    super.key,
    required this.link,
    required this.code,
    required this.message,
  });

  final String link;
  final String code;
  final String message;

  @override
  State<ReferShareScreen> createState() => _ReferShareScreenState();
}

class _ReferShareScreenState extends State<ReferShareScreen> {
  late String _msg = widget.message;

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$what copied')));
  }

  Future<void> _whatsApp() async {
    final uri = Uri.parse('whatsapp://send?text=${Uri.encodeComponent(_msg)}');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    await Share.share(_msg);
  }

  Future<void> _sms() async {
    final uri = Uri.parse('sms:?body=${Uri.encodeComponent(_msg)}');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}
    await Share.share(_msg);
  }

  Future<void> _editMessage() async {
    final ctrl = TextEditingController(text: _msg);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Edit Message',
            style: poppins(17, w: FontWeight.w800, c: C.ink)),
        content: TextField(
          controller: ctrl,
          maxLines: 9,
          minLines: 5,
          style: poppins(14, c: C.ink, h: 1.4),
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: poppins(14, c: C.txm))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text('Save',
                  style: poppins(14, w: FontWeight.w800, c: C.ink))),
        ],
      ),
    );
    if (res != null && res.isNotEmpty && mounted) setState(() => _msg = res);
  }

  /// The message with the referral code highlighted in yellow.
  Widget _messageText() {
    final base = poppins(13.5, c: C.ink, h: 1.5);
    final code = widget.code;
    if (code.isEmpty || !_msg.contains(code)) return Text(_msg, style: base);
    final parts = _msg.split(code);
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      spans.add(TextSpan(text: parts[i]));
      if (i < parts.length - 1) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(
                color: const Color(0xFFFFE680),
                borderRadius: BorderRadius.circular(6)),
            child: Text(code,
                style: poppins(13.5, w: FontWeight.w900, c: C.ink, h: 1.4)),
          ),
        ));
      }
    }
    return RichText(text: TextSpan(style: base, children: spans));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8D6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: C.ink,
        title: Text('Share Invite Link',
            style: poppins(17, w: FontWeight.w800, c: C.ink)),
        centerTitle: true,
      ),
      body: ReferBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 34, 18, 30),
          children: [
            // Link box, with the seedling-in-hands illustration
            Stack(clipBehavior: Clip.none, children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFF3B8), Color(0xFFFFE680)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Your Invitation Link',
                      style: poppins(14, w: FontWeight.w800, c: C.ink)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    decoration: BoxDecoration(
                        color: C.white, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Expanded(
                        child: Text(widget.link,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: poppins(11.5, c: C.txm)),
                      ),
                      IconButton(
                        onPressed: () => _copy(widget.link, 'Invite link'),
                        icon: const Icon(Icons.copy_rounded, size: 20, color: C.ink),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: Text('Your Referral Code',
                          style: poppins(13.5, w: FontWeight.w800, c: C.ink)),
                    ),
                    GestureDetector(
                      onTap: () => _copy(widget.code, 'Referral code'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: C.yellowDark, width: 1.4),
                        ),
                        child: Text(widget.code,
                            style: poppins(18, w: FontWeight.w900, c: C.ink)
                                .copyWith(letterSpacing: 2)),
                      ),
                    ),
                  ]),
                ]),
              ),
              Positioned(
                right: 4,
                top: -34,
                child: referImg('ref_hands.png', height: 84),
              ),
            ]),
            const SizedBox(height: 22),

            Text('Share with Friends',
                style: poppins(17, w: FontWeight.w900, c: C.ink)),
            const SizedBox(height: 12),
            Row(children: [
              _opt(Icons.chat_rounded, const Color(0xFF1FA855), 'WhatsApp', _whatsApp),
              _opt(Icons.sms_rounded, const Color(0xFF2F80ED), 'SMS', _sms),
              _opt(Icons.link_rounded, C.ink, 'Copy Link',
                  () => _copy(widget.link, 'Invite link')),
              _opt(Icons.more_horiz_rounded, C.ink, 'More', () => Share.share(_msg)),
            ]),
            const SizedBox(height: 22),

            // Suggested message
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              decoration: BoxDecoration(
                color: C.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 5)),
                ],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Suggested Message',
                    style: poppins(16, w: FontWeight.w900, c: C.ink)),
                const SizedBox(height: 10),
                Stack(children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 12, 34, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFAE8),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: C.yellowBorder.withOpacity(.6)),
                    ),
                    child: _messageText(),
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: GestureDetector(
                      onTap: _whatsApp,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                            color: Color(0xFF1FA855), shape: BoxShape.circle),
                        child: const Icon(Icons.chat_rounded,
                            color: Colors.white, size: 17),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: _editMessage,
                    icon: const Icon(Icons.edit_rounded,
                        size: 18, color: Color(0xFF4B3AA8)),
                    label: Text('Edit Message',
                        style: poppins(14, w: FontWeight.w700,
                            c: const Color(0xFF4B3AA8))),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _opt(IconData icon, Color color, String label, VoidCallback onTap) =>
      Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: C.white,
                shape: BoxShape.circle,
                border: Border.all(color: C.yellowBorder.withOpacity(.7)),
                boxShadow: const [
                  BoxShadow(color: Color(0x14000000), blurRadius: 8, offset: Offset(0, 3)),
                ],
              ),
              child: Icon(icon, color: color, size: 30),
            ),
            const SizedBox(height: 6),
            Text(label, style: poppins(12, w: FontWeight.w600, c: C.txm)),
          ]),
        ),
      );
}
