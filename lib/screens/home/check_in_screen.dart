// lib/screens/home/check_in_screen.dart
//
// "My Daily Diary" — how was your day? Pick a mood, write a few words,
// optionally share, and save. Saved through the same daily-activity API the
// old multi-question check-in used (mood + notes; the other fields are left
// empty). Pops with `true` once saved so Home can refresh.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/services.dart';
import '../../theme/app_theme.dart';

class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});
  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _actService = ActivityService();
  final _notes = TextEditingController();
  static const _maxChars = 500;

  // (value sent to the server, emoji, label)
  static const _moods = [
    ('happy', '😊', 'Happy'),
    ('okay', '🙂', 'Okay'),
    ('sad', '😔', 'Sad'),
    ('excited', '🤩', 'Excited'),
  ];

  String _mood = '';
  bool _submitting = false;
  bool _saved = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  String _dateLong() {
    final n = DateTime.now();
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December'];
    return '${days[n.weekday - 1]}, ${n.day} ${months[n.month - 1]} ${n.year}';
  }

  void _snack(String m, {bool bad = true}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(m, style: poppins(13.5, c: Colors.white)),
        backgroundColor: bad ? C.red : C.green,
      ));

  Future<void> _save() async {
    if (_mood.isEmpty) {
      _snack('Please tap how you feel today');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final text = _notes.text.trim();
    final res = await _actService.storeDailyActivity(
      mood: _mood,
      people: const [],
      places: const [],
      activities: const [],
      weather: '-', // the server still expects a weather value; the diary has none
      notes: text.isNotEmpty ? text : null,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (res['status'] == true) {
      setState(() => _saved = true);
    } else {
      _snack(res['message']?.toString() ?? 'Could not save. Please try again.');
    }
  }

  void _share() {
    final text = _notes.text.trim();
    if (_mood.isEmpty && text.isEmpty) {
      _snack('Write something or pick a mood to share');
      return;
    }
    final m = _moods.firstWhere((e) => e.$1 == _mood, orElse: () => ('', '', ''));
    final b = StringBuffer('My ElderZha diary — ${_dateLong()}\n');
    if (m.$1.isNotEmpty) b.write('Feeling ${m.$2} ${m.$3}\n');
    if (text.isNotEmpty) b.write('\n$text\n');
    b.write('\nShared from ElderZha');
    Share.share(b.toString());
  }

  // ── pieces ────────────────────────────────────────────────────────────
  Widget _spark({double angle = .3}) => Transform.rotate(
        angle: angle,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final w in const [18.0, 12.0, 18.0])
            Container(
              width: w,
              height: 3.5,
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                  color: C.yellowDark, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      );

  Widget _underline(double w) => Container(
        width: w,
        height: 4,
        margin: const EdgeInsets.only(top: 3),
        decoration: BoxDecoration(
            color: C.yellowDark, borderRadius: BorderRadius.circular(4)),
      );

  Widget _header() => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(8, 0, 16, 18),
        decoration: const BoxDecoration(
          color: C.yellow,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        ),
        child: SafeArea(
          bottom: false,
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            IconButton(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back_rounded, color: C.ink, size: 28),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ElderZha',
                      style: poppins(15, w: FontWeight.w900, c: C.ink, h: 1.1)
                          .copyWith(fontStyle: FontStyle.italic)),
                  Text('My Daily Diary',
                      style: poppins(22, w: FontWeight.w900, c: C.ink, h: 1.15)),
                  Text(_dateLong(),
                      style: poppins(12, w: FontWeight.w600, c: C.ink)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.85),
                  borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock_rounded, size: 15, color: C.ink),
                const SizedBox(width: 5),
                Text('Saved privately',
                    style: poppins(11.5, w: FontWeight.w800, c: C.ink)),
              ]),
            ),
          ]),
        ),
      );

  Widget _moodRow() => Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.92),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 5)),
          ],
        ),
        child: Row(children: [
          for (var i = 0; i < _moods.length; i++) ...[
            if (i > 0)
              Container(width: 1, height: 52, color: C.bd),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _mood = _moods[i].$1);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _mood == _moods[i].$1 ? const Color(0xFFFFF0A8) : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: _mood == _moods[i].$1 ? C.yellow : Colors.transparent,
                        width: 2),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_moods[i].$2, style: const TextStyle(fontSize: 38)),
                    const SizedBox(height: 4),
                    Text(_moods[i].$3,
                        style: poppins(13.5, w: FontWeight.w800, c: C.ink)),
                  ]),
                ),
              ),
            ),
          ],
        ]),
      );

  Widget _notebook(double height) => SizedBox(
        height: height,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            margin: const EdgeInsets.only(left: 12),
            padding: const EdgeInsets.fromLTRB(34, 10, 12, 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: C.yellowBorder.withOpacity(.7)),
              boxShadow: const [
                BoxShadow(color: Color(0x1A000000), blurRadius: 14, offset: Offset(0, 6)),
              ],
            ),
            child: Column(children: [
              Expanded(
                child: TextField(
                  controller: _notes,
                  maxLines: null,
                  expands: true,
                  maxLength: _maxChars,
                  textCapitalization: TextCapitalization.sentences,
                  textAlignVertical: TextAlignVertical.top,
                  style: poppins(16, c: C.ink, h: 1.5),
                  onChanged: (_) => setState(() {}),
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Write about your day, your thoughts,\nor a special moment...',
                    hintStyle: poppins(16, c: const Color(0xFF8E8BA8), h: 1.5)
                        .copyWith(fontStyle: FontStyle.italic),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Text('${_notes.text.length} / $_maxChars',
                    style: poppins(12.5, w: FontWeight.w600, c: C.txm)),
              ),
            ]),
          ),
          // spiral rings
          Positioned(
            left: 0,
            top: 14,
            bottom: 14,
            width: 26,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < 8; i++)
                  Container(
                    height: 12,
                    width: 26,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFFE9B949), Color(0xFFFFE18A)]),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
        ]),
      );

  Widget _shareCard() => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFAE6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: C.yellowBorder.withOpacity(.8)),
        ),
        child: Row(children: [
          const Icon(Icons.share_rounded, color: Color(0xFFEA9A00), size: 30),
          Container(
              width: 1.5,
              height: 46,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: C.yellowBorder),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Want to Share with Someone? ❤️',
                  style: poppins(14, w: FontWeight.w900, c: C.ink, h: 1.2)),
              const SizedBox(height: 2),
              Text("Share today's memories with someone who was part of your day.",
                  style: poppins(12, c: C.txm, h: 1.35)),
            ]),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _share,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [Color(0xFFFFD84A), Color(0xFFFFC300)]),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.send_rounded, size: 18, color: C.ink),
                const SizedBox(width: 6),
                Text('Share', style: poppins(14.5, w: FontWeight.w900, c: C.ink)),
              ]),
            ),
          ),
        ]),
      );

  Widget _saveButton() => Column(children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: _submitting ? null : _save,
            child: Ink(
              height: 64,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [Color(0xFFFFD84A), Color(0xFFFFC300)]),
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [
                  BoxShadow(color: Color(0x40B58300), blurRadius: 14, offset: Offset(0, 6)),
                ],
              ),
              child: Center(
                child: _submitting
                    ? const SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(color: C.ink, strokeWidth: 3))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(color: C.ink, shape: BoxShape.circle),
                          child: const Icon(Icons.check_rounded, color: C.yellow, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Text('Save my diary',
                            style: poppins(21, w: FontWeight.w900, c: C.ink)),
                      ]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.lock_outline_rounded, size: 15, color: C.txm),
          const SizedBox(width: 6),
          Text('Only you can see your diary',
              style: poppins(12.5, w: FontWeight.w500, c: C.txm)),
        ]),
      ]);

  Widget _form() {
    final h = MediaQuery.of(context).size.height;
    final noteH = (h * .30).clamp(190.0, 300.0).toDouble();
    return Column(children: [
      _header(),
      Expanded(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // How was your day?
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _spark(angle: .5),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('How was your day?',
                      style: poppins(27, w: FontWeight.w900, c: C.ink, h: 1.15)
                          .copyWith(fontStyle: FontStyle.italic, letterSpacing: -.5)),
                  const SizedBox(height: 4),
                  Text('Take a moment for yourself.\nYour day, your words.',
                      style: poppins(13, w: FontWeight.w500, c: C.ink, h: 1.35)),
                  _underline(130),
                ]),
              ),
              const SizedBox(width: 6),
              const SizedBox(
                width: 74,
                height: 74,
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                  Positioned(bottom: 0, child: Text('📖', style: TextStyle(fontSize: 56))),
                  Positioned(top: -8, child: Text('🌱', style: TextStyle(fontSize: 26))),
                ]),
              ),
            ]),
            const SizedBox(height: 16),
            _moodRow(),
            const SizedBox(height: 18),
            // Time to write
            Row(children: [
              const Text('✏️', style: TextStyle(fontSize: 26)),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Time to Write Your Diary',
                    style: poppins(19, w: FontWeight.w900, c: C.ink, h: 1.2)
                        .copyWith(fontStyle: FontStyle.italic)),
                _underline(110),
              ]),
              const Spacer(),
              _spark(angle: -.4),
            ]),
            const SizedBox(height: 12),
            _notebook(noteH),
            const SizedBox(height: 14),
            _shareCard(),
            const SizedBox(height: 16),
            _saveButton(),
          ]),
        ),
      ),
    ]);
  }

  Widget _savedView() {
    final m = _moods.firstWhere((e) => e.$1 == _mood, orElse: () => ('', '😊', ''));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('📖', style: TextStyle(fontSize: 76)),
          const SizedBox(height: 10),
          Text('Your diary is saved',
              style: poppins(24, w: FontWeight.w900, c: C.ink)),
          const SizedBox(height: 8),
          Text('Thank you for sharing your day.\nSee you tomorrow!',
              textAlign: TextAlign.center,
              style: poppins(15, w: FontWeight.w500, c: C.txm, h: 1.5)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
                color: const Color(0xFFFFF0A8), borderRadius: BorderRadius.circular(24)),
            child: Text('${m.$2}  Feeling ${m.$3}',
                style: poppins(16, w: FontWeight.w800, c: C.ink)),
          ),
          const SizedBox(height: 30),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => Navigator.pop(context, true),
              child: Ink(
                height: 60,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFFFD84A), Color(0xFFFFC300)]),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Center(
                  child: Text('Back to home  →',
                      style: poppins(18, w: FontWeight.w900, c: C.ink)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFBEF),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFBEF), Color(0xFFFFF7D8)],
          ),
        ),
        child: _saved ? _savedView() : _form(),
      ),
    );
  }
}
