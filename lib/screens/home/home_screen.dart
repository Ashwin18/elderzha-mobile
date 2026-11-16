import '../../widgets/challenge_banner.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../alaram/daily_scheduler.dart';
import '../../alaram/alarm_history_service.dart';
import '../../alaram/alarm_permission_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/app_routes.dart';
import '../../services/feature_flags.dart';
import '../../widgets/seeds_earned_dialog.dart';
import '../../utils/notification_list.dart';
import '../../providers/auth_provider.dart';
import '../../services/services.dart';
import '../../widgets/coach_mark.dart';
import '../../services/plan_state.dart';
import 'prelaunch_home.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../widgets/community_media.dart';
import '../community/activity_participate_screen.dart';

/// Home tab. Early Bird members see the launch countdown here until the app
/// opens (the server decides the date); everyone else gets the normal Home.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.onOpenReminder,
    this.onOpenSpike,
  });

  final VoidCallback? onOpenReminder;
  final VoidCallback? onOpenSpike;

  @override
  State<HomeScreen> createState() => _HomeScreenGateState();
}

class _HomeScreenGateState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Load what we last knew, then ask the server — so the launch countdown
    // is there whenever Home opens, not only after visiting Profile.
    PlanState.restoreTrial().then((_) => PlanState.loadStatus());
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: PlanState.trial,
      builder: (context, _, __) => PlanState.prelaunch
          ? const PreLaunchHome()
          : FullHomeScreen(
              onOpenReminder: widget.onOpenReminder,
              onOpenSpike: widget.onOpenSpike,
            ),
    );
  }
}

class FullHomeScreen extends StatefulWidget {
  const FullHomeScreen({
    super.key,
    this.onOpenReminder,
    this.onOpenSpike,
  });

  final VoidCallback? onOpenReminder;
  final VoidCallback? onOpenSpike;

  @override
  State<FullHomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<FullHomeScreen>
    with SingleTickerProviderStateMixin {
  final _actSvc = ActivityService();
  final _shareCardKey = GlobalKey();
  DateTime? _shareCardDay;
  bool _shareCardCheckedIn = false;
  Map<String, dynamic>? _shareCardCheckIn;

  bool _checkInDone = false;
  bool _loadError = false;
  DateTime _selectedDay = DateTime.now();
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  // Independent from _focusedMonth (which still drives reminder-count
  // stats and monthly data fetches) — this only drives the weekly
  // strip's own navigation. Always the Sunday starting the visible week.
  DateTime _focusedWeekStart = DateTime.now().subtract(
    Duration(days: DateTime.now().weekday % 7),
  );

  // API data
  List _monthData = []; // from /daily/activity/month
  List _homeActivities = []; // from /activities/home
  List _reminders = []; // from /user/reminder/list
  Map<String, dynamic>? _medicalRecord;
  Map<String, dynamic>? _todayActivity;
  int _notificationCount = 0;
  int _todayPollCount = 0;
  int _todayActivityCount = 0;
  List _pollDays = [];
  List _activityDays = [];

  int _todaySteps = 0;
  StreamSubscription<int>? _stepsSub;

  // Targets for the first-time guided tour (see _maybeShowHomeTour below).
  final _weekStripKey = GlobalKey();
  final _wellbeingCardKey = GlobalKey();
  final _stepsSectionKey = GlobalKey();
  final _quickActionsKey = GlobalKey();

  // Gentle looping walk-cycle for the steps icon — a small side-to-side
  // rock plus a soft glow pulse, so the steps strip reads as "live"
  // instead of a static icon, without being distracting for a
  // senior-focused audience (slow, small-amplitude, never stops moving
  // attention elsewhere on the screen).
  late final AnimationController _stepsPulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Keeps "Starts in 5h 30m" fresh.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    FeatureFlags.load().then((_) {
      final u = FeatureFlags.unseenSeeds;
      if (u > 0 && mounted && FeatureFlags.newFeatures.value) {
        FeatureFlags.unseenSeeds = 0;
        showSeedsEarnedDialog(context, u,
            onViewReferrals: () => Navigator.of(context).pushNamed(AppRoutes.refer));
      }
    });
    _loadAll();
    _initSteps();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowHomeTour());
    // Battery-optimization exemption is a separate permission from
    // "Alarms & reminders" (requested at login/wizard time) — without
    // it, some OEMs (Xiaomi/Vivo/Oppo/OnePlus/Samsung) can kill the
    // app's background process and silently prevent already-scheduled
    // alarms from ever ringing, which login/wizard alone can't catch
    // for someone who's been logged in since before this check
    // existed. Cheap no-op if already granted, so safe to run every
    // time Home loads rather than gating it behind a "shown once" flag.
    AlarmPermissionService.ensureBatteryOptimizationExemption();
  }

  // First-time-only guided tour of the Home screen's four main areas.
  // Gated by SharedPreferences (via CoachMarkTour.maybeShow) so it only
  // ever shows once per device — safe to call unconditionally here.
  void _maybeShowHomeTour() {
    if (!mounted) return;
    CoachMarkTour.maybeShow(
      context: context,
      prefsKey: 'has_seen_home_tour',
      steps: [
        CoachMarkStep(
          targetKey: _weekStripKey,
          title: 'Your week at a glance',
          message: 'Tap any day here to see your check-in for that day.',
        ),
        CoachMarkStep(
          targetKey: _wellbeingCardKey,
          title: 'A day in my life',
          message: 'Your next alarm and how many alarms are set for today.',
        ),
        CoachMarkStep(
          targetKey: _stepsSectionKey,
          title: 'Steps, tracked automatically',
          message: "No setup needed — we count your steps in the background, all day.",
        ),
      ],
    );
  }

  Future<void> _initSteps() async {
    // Show whatever was last cached instantly, then start listening
    // for live sensor updates — the step-counter sensor itself keeps
    // counting even while the app was killed/closed, so this just
    // needs to read it, not "catch up" on anything.
    _todaySteps = await StepService.instance.cachedTodaySteps();
    if (mounted) setState(() {});
    unawaited(StepService.instance.start());
    _stepsSub = StepService.instance.todayStepsStream.listen((steps) {
      if (mounted) setState(() => _todaySteps = steps);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _stepsSub?.cancel();
    _stepsPulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    // Bug 4 Fix: Load critical data first, then secondary data
    setState(() => _loadError = false);
    try {
    // Phase 1 — critical (today + monthly calendar)
    final critical = await Future.wait([
      _actSvc.getTodayActivity(),       // today check-in state
      _actSvc.getMonthlyActivities(     // calendar dots
        month: _focusedMonth.month,
        year: _focusedMonth.year,
      ),
    ]).timeout(const Duration(seconds: 8), onTimeout: () => [null, null]);
    if (!mounted) return;
    setState(() {
      _checkInDone   = _hasData(critical[0]);
      _todayActivity = _extractMap(critical[0]);
      _monthData     = _extractList(critical[1]);
    });

    // Phase 2 — secondary (home activities, reminders, notifications, alarms)
    // Load in background — UI already showing from Phase 1. Each call
    // gets its OWN timeout rather than one shared timeout across all
    // four — previously a single slow endpoint (e.g. medical records)
    // could exceed the shared timeout and wipe out all four results
    // to null, including ones that had already loaded successfully,
    // making genuinely-set alarms/reminders show as empty on Home
    // with no visible error.
    final secondary = await Future.wait([
      _actSvc.getHomeActivities()
          .timeout(const Duration(seconds: 10), onTimeout: () => null),
      AlarmService().listReminders()
          .timeout(const Duration(seconds: 10), onTimeout: () => null),
      AlarmService().getMedicalRecords()
          .timeout(const Duration(seconds: 10), onTimeout: () => null),
      NotificationService().getNotifications()
          .timeout(const Duration(seconds: 10), onTimeout: () => null),
    ]);
    // Same list the Notifications screen shows (server history + the ones
    // saved on this phone, minus API envelopes), so the bell number always
    // matches what the screen lists.
    final notificationCount =
        (await NotificationList.merged(secondary[3])).length;
    if (!mounted) return;
    setState(() {
      _homeActivities    = _extractList(secondary[0]);
      _reminders         = _extractList(secondary[1]);
      _medicalRecord     = _extractMap(secondary[2]);
      _notificationCount = notificationCount;
    });
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    }

    // Safety net — a brand-new user's default wizard alarms are only
    // ever scheduled once, right after payment (payment_success_screen).
    // If that attempt silently failed (see the try/catch it's now
    // wrapped in), this is the first place afterwards that both (a)
    // already has the authoritative medical-record data fetched above
    // and (b) reliably runs on every Home visit. Only fires once per
    // install — reschedule is itself somewhat expensive (cancels and
    // re-adds every alarm) and the flag flips true as soon as it runs,
    // successful or not, so a genuinely alarm-free account isn't
    // retried forever.
    unawaited(_retryUnscheduledSetupAlarmsIfNeeded());

    // Repair any alarm that silently stopped (re-arms it, logs the miss)
    // and report the rang/missed log to the server. Throttled and quiet.
    unawaited(AlarmHistoryService.repairAndSync());

    // Phase 3 — Today at a Glance counts. Deliberately outside the
    // try/catch above so a failure here never marks the whole Home
    // load as failed — this is a nice-to-have strip, not critical.
    try {
      final commSvc = CommunityService();
      final glance = await Future.wait([
        commSvc.getPollCalendar(),
        commSvc.getActivityCalendar(),
      ]).timeout(const Duration(seconds: 8), onTimeout: () => [null, null]);
      if (!mounted) return;
      final pollDays = _extractList(glance[0]);
      final activityDays = _extractList(glance[1]);
      // Counts everything scheduled for today, including items still
      // locked-but-later-today (unlocks_today: true) — the "Later
      // Today" section in the actual tabs. Only counting the
      // currently-unlocked "today" status would undercount whenever
      // admin schedules more than one activity/poll for the same day.
      bool isToday(dynamic d) =>
          d is Map &&
          (d['status'] == 'today' ||
              (d['status'] == 'locked' && d['unlocks_today'] == true));
      setState(() {
        _todayPollCount = pollDays.where(isToday).length;
        _todayActivityCount = activityDays.where(isToday).length;
        _pollDays = pollDays;
        _activityDays = activityDays;
      });
    } catch (_) {
      // Silently leave counts at 0 — strip just won't show.
    }
  }

  Future<void> _retryUnscheduledSetupAlarmsIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Missing (never ran) or explicitly false (ran and failed) both
      // need a retry — only a recorded `true` means it already
      // succeeded and this should be left alone.
      final alreadyOk = prefs.getBool('setup_alarms_scheduled_ok') ?? false;
      if (alreadyOk) return;
      if (_medicalRecord == null || _medicalRecord!.isEmpty) return;

      await DailyScheduler.rescheduleFromMedicalRecordsApi(_medicalRecord!);
      await prefs.setBool('setup_alarms_scheduled_ok', true);
    } catch (e) {
      debugPrint('HomeScreen: setup-alarm retry failed: $e');
      // Leave the flag unset (or false) so the next Home visit tries
      // again rather than a transient failure here permanently
      // masking a real, fixable problem.
    }
  }

  bool _hasData(Map<String, dynamic>? res) {
    if (res == null) return false;
    if (res['status'] == false) return false;
    final data = res['data'];
    if (data == null || data == false) return false;
    if (data is List) return data.isNotEmpty;
    if (data is Map) return data.isNotEmpty;
    if (data is String) return data.trim().isNotEmpty;
    return data == true;
  }

  Map<String, dynamic>? _extractMap(Map<String, dynamic>? res) {
    if (res == null || res['status'] == false || res['data'] == false) {
      return null;
    }
    const keys = ['data', 'record', 'records', 'medical', 'result'];
    for (final key in keys) {
      final value = res[key];
      if (value is Map<String, dynamic>) return value;
      if (value is Map) return Map<String, dynamic>.from(value);
    }
    // Fall back to the raw response itself — some endpoints return
    // their fields directly at the top level rather than nested
    // under one of the keys above. Only do this when at least one
    // non-status/message field actually holds real content, so a
    // legitimate "no data" response (e.g. {status: true, data:
    // null}) still correctly resolves to null rather than
    // returning the bare envelope as if it were valid data.
    final hasRealContent = res.entries.any((e) =>
        e.key != 'status' &&
        e.key != 'message' &&
        e.value != null &&
        e.value != '');
    if (hasRealContent) return res;
    return null;
  }

  List _extractList(Map<String, dynamic>? res) {
    if (res == null) return [];
    final keys = [
      'data',
      'items',
      'list',
      'activities',
      'reminders',
      'records'
    ];
    for (final key in keys) {
      final value = res[key];
      if (value is List) return value;
      if (value is Map) {
        for (final nested in keys) {
          final nestedValue = value[nested];
          if (nestedValue is List) return nestedValue;
        }
      }
    }
    return [];
  }

  // Check-in only opens from 8pm onward — before that, tapping any
  // of the entry points shows a friendly message instead.
  bool get _isCheckInWindowOpen => DateTime.now().hour >= 20;

  // Unified three-state status for today's diary, shown consistently
  // everywhere the app talks about today's check-in timing:
  //   before 8pm            -> "Diary opens at 8pm"
  //   8pm, not submitted    -> "Diary opened"
  //   after submitting      -> "Diary Submitted"
  String get _diaryStatusLabel {
    if (_checkInDone) return 'Diary Submitted';
    if (_isCheckInWindowOpen) return 'Diary opened';
    return 'Diary opens at 8pm';
  }

  Future<void> _openCheckIn() async {
    if (!_isCheckInWindowOpen) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withOpacity(.45),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 32),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            decoration: BoxDecoration(
              color: C.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: C.ink.withOpacity(.2),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFDD66), C.yellow],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: C.yellow.withOpacity(.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.lock_clock_rounded, size: 30, color: C.ink),
                ),
                const SizedBox(height: 18),
                Text(_diaryStatusLabel,
                    textAlign: TextAlign.center,
                    style: poppins(16, w: FontWeight.w800, c: C.ink)),
                const SizedBox(height: 8),
                Text(
                  'Come back this evening for your daily wellbeing check-in.',
                  textAlign: TextAlign.center,
                  style: poppins(13, c: C.txm, h: 1.4),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: C.ink,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: Text('Got it',
                        style: poppins(13.5, w: FontWeight.w800, c: C.yellow)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }
    final result = await Navigator.pushNamed(context, AppRoutes.checkIn);
    if (!mounted) return;
    if (result == true) {
      setState(() {
        _checkInDone = true;
        final now = DateTime.now();
        _selectedDay = now;
        _focusedMonth = DateTime(now.year, now.month);
      });
      await _loadAll();
    }
  }

  Future<void> _changeMonth(int delta) async {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + delta);
      _selectedDay = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    });
    await _loadAll();
  }

  // Determine day type from API data, fallback to June 2026 static map
  // True if a check-in field genuinely has a value — handles both
  // plain scalar values (mood, weather) and list-shaped fields
  // (people_met, places_visited, activities_done can each be lists).
  bool _filledField(dynamic value) {
    if (value == null) return false;
    if (value is List) return value.isNotEmpty;
    final text = value.toString().trim();
    return text.isNotEmpty && text.toLowerCase() != 'null';
  }

  String _dayType(DateTime cellDate) {
    for (final d in _monthData) {
      try {
        final date = _parseDate(
            d['date'] ?? d['activity_date'] ?? d['created_at'] ?? '');
        if (date.year == cellDate.year &&
            date.month == cellDate.month &&
            date.day == cellDate.day) {
          if (_truthy(d['has_checkin']) ||
              _truthy(d['is_completed']) ||
              _truthy(d['submitted']) ||
              _filledField(d['mood']) ||
              _filledField(d['people_met']) ||
              _filledField(d['places_visited']) ||
              _filledField(d['activities_done']) ||
              _filledField(d['weather'])) {
            return 'checkin';
          }
          if (_truthy(d['has_event'])) return 'event';
        }
      } catch (_) {}
    }
    final now = DateTime.now();
    if (_dateOnly(cellDate).isAfter(_dateOnly(now))) return 'future';
    if (cellDate.year == now.year &&
        cellDate.month == now.month &&
        cellDate.day == now.day) {
      return _checkInDone ? 'checkin' : 'today';
    }
    final hasReminder = _datedRemindersForDay(cellDate).isNotEmpty;
    if (hasReminder) return 'event';
    return 'miss';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
      Container(
        decoration: const BoxDecoration(gradient: C.bgGradient),
        child: RefreshIndicator(
        onRefresh: _loadAll,
        color: C.yellowDark,
        child: CustomScrollView(
          slivers: [
            // Header with photo background — shown at the photo's own
            // aspect ratio (1600:717) via AspectRatio + BoxFit.contain,
            // so the full image displays with nothing cropped off,
            // unlike the previous fixed-190px BoxFit.cover box which
            // zoomed in and cut off most of the frame. The greeting is
            // a small pill tucked into the top-left corner, over the
            // window/curtain — confirmed clear of every head in the
            // photo — instead of a full-width row that used to land on
            // a face once the crop changed.
            SliverToBoxAdapter(
              child: AspectRatio(
                aspectRatio: 1600 / 717,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(color: C.yellow),
                    ),
                    Positioned.fill(
                      child: Image.asset(
                        'assets/images/home_header_photo_v3.jpg',
                        fit: BoxFit.contain,
                      ),
                    ),
                    // Fades the photo into the page's own background
                    // gradient below, so the transition feels smooth
                    // rather than a hard cut.
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.78, 1.0],
                            colors: [
                              Colors.transparent,
                              C.yellow.withOpacity(.18),
                              const Color(0xFFFFF3D0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Greeting pill — bottom-left, over where the photo's
                    // leftmost elder's hand rests, clear of every face in
                    // the frame regardless of how long the person's name
                    // is (a long name pushed the old top-left pill wide
                    // enough to reach toward the nearest face).
                    Positioned(
                      left: 12,
                      bottom: 14,
                      right: 90,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: C.white.withOpacity(.88),
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: C.ink.withOpacity(.12),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                '${_timeBasedGreeting()} 👋',
                                style: poppins(9.5, w: FontWeight.w500, c: C.txm),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                auth.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: poppins(11, w: FontWeight.w700, c: C.ink),
                              ),
                            ],
                          ),
                        )),
                      ),
                    // Zha Seeds — members who have paid see their seeds
                    // right before the bell; tap opens Refer & Grow.
                    Positioned(
                      top: 8,
                      right: 56,
                      child: SafeArea(
                        bottom: false,
                        child: ValueListenableBuilder<bool>(
                          valueListenable: FeatureFlags.newFeatures,
                          builder: (_, on, __) => ValueListenableBuilder<bool>(
                            valueListenable: FeatureFlags.referEligible,
                            builder: (_, paid, __) => (on && paid)
                                ? ValueListenableBuilder<int>(
                                    valueListenable: FeatureFlags.seedsTotal,
                                    builder: (_, seeds, __) => GestureDetector(
                                      onTap: () => Navigator.of(context)
                                          .pushNamed(AppRoutes.refer),
                                      child: Container(
                                        height: 36,
                                        padding: const EdgeInsets.fromLTRB(6, 0, 12, 0),
                                        decoration: BoxDecoration(
                                          color: C.white.withOpacity(.88),
                                          borderRadius: BorderRadius.circular(999),
                                          boxShadow: [
                                            BoxShadow(
                                              color: C.ink.withOpacity(.12),
                                              blurRadius: 10,
                                              offset: const Offset(0, 3),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SeedBadge(size: 24),
                                            const SizedBox(width: 5),
                                            Text(
                                              seeds.toString().replaceAllMapped(
                                                  RegExp(r'\B(?=(\d{3})+(?!\d))'),
                                                  (m) => ','),
                                              style: poppins(13,
                                                  w: FontWeight.w800, c: C.ink),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                    // Notification bell — top-right.
                    Positioned(
                      top: 8,
                      right: 12,
                      child: SafeArea(
                        bottom: false,
                        child: GestureDetector(
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.notifications,
                          ),
                          child: Stack(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: C.white.withOpacity(.88),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: C.ink.withOpacity(.12),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.notifications_outlined,
                                  size: 20,
                                  color: C.ink,
                                ),
                              ),
                              if (_notificationCount > 0)
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 16,
                                      minHeight: 16,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: C.red,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: C.white,
                                        width: 2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Text(
                                        _notificationCount > 99
                                            ? '99+'
                                            : '$_notificationCount',
                                        style: poppins(
                                          8,
                                          w: FontWeight.w700,
                                          c: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // Weekly strip promoted to the very first card, right
                  // under the header — visible the instant the screen
                  // opens, instead of requiring a scroll past the
                  // wellbeing + steps cards to reach it.
                  //
                  // Tapping a past date on the strip no longer inserts
                  // its entry into this scrollable list at all — on a
                  // real device the strip isn't always near the top of
                  // the screen, so "insert the card right below it"
                  // could still land below the fold. Instead the tap
                  // opens a bottom sheet (see _openDayDetailSheet,
                  // wired into _weekStrip's date onTap) — an overlay on
                  // top of the whole screen, visible immediately no
                  // matter where the strip is scrolled to.
                  KeyedSubtree(key: _weekStripKey, child: _weekStrip()),
                  const SizedBox(height: 12),
                  // 100-Day Challenge
                  const ChallengeBanner(),
                  // Pages of My Life (the diary)
                  KeyedSubtree(
                    key: _wellbeingCardKey,
                    child: _pagesOfMyLifeCard(),
                  ),
                  // Next session (activity) with Join button
                  _upcomingSessionCard(),
                  if (_todayPollCount > 0) ...[
                    const SizedBox(height: 10),
                    _todayAtGlanceStrip(),
                  ],
                  const SizedBox(height: 12),
                  KeyedSubtree(key: _stepsSectionKey, child: _stepsSection()),
                  // Refer a Friend: paid members, when new features are on
                  ValueListenableBuilder<bool>(
                    valueListenable: FeatureFlags.newFeatures,
                    builder: (_, on, __) => ValueListenableBuilder<bool>(
                      valueListenable: FeatureFlags.referEligible,
                      builder: (_, paid, __) => (on && paid)
                          ? Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: _referCard())
                          : const SizedBox.shrink(),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
      ),
      // Positioned far off-screen — used purely to render and
      // capture the WhatsApp share-card image. Never visible to the
      // user, but (unlike Offstage) this still actually PAINTS the
      // widget, which RenderRepaintBoundary.toImage() requires —
      // Offstage skips painting entirely, which was the real cause
      // of the "Null check operator used on a null value" crash.
      Positioned(
        left: -9999,
        top: -9999,
        child: RepaintBoundary(
          key: _shareCardKey,
          child: Material(
            color: Colors.transparent,
            child: _shareCardContent(),
          ),
        ),
      ),
      ]),
    );
  }

  Widget _todayWellbeingCard(String userName) {
    final nextReminder = _nextReminderForToday();
    final todayCount = _remindersForDay(DateTime.now()).length;
    final heroEmoji = _checkInDone
        ? (_moodEmojiForDay(DateTime.now()).isNotEmpty
            ? _moodEmojiForDay(DateTime.now())
            : '✓')
        : '😊';
    final checkInSummary =
        _checkInDone ? _buildFullDaySummary(_todayActivity) : '';

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: C.ink.withOpacity(.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: C.white,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: C.bd),
              boxShadow: [
                BoxShadow(
                  color: C.ink.withOpacity(.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Center(
              child: heroEmoji == '✓'
                  ? const Icon(Icons.check_rounded, color: C.yellowDark, size: 25)
                  : _PulsingEmoji(emoji: heroEmoji, size: 23),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('A day in my life',
                  style: poppins(17, w: FontWeight.w900, c: C.ink)),
              const SizedBox(height: 2),
              // This card is always about today specifically — never
              // the day selected in the calendar strip below. Without
              // an explicit label here, "Diary opens at 8pm" (shown
              // before today's check-in window opens) reads as if it
              // applies to whichever day the user just tapped in the
              // calendar, including past days — it doesn't; the
              // per-day card below already shows the correct
              // "No check-in on [date]" for those.
              Text('Today · ${_monthShort(DateTime.now())} ${DateTime.now().day}',
                  style: poppins(10.5, w: FontWeight.w700, c: C.txl)),
              if (checkInSummary.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(checkInSummary,
                    style: poppins(11.5, c: C.txm, h: 1.35)),
              ],
            ]),
          ),
        ]),
        const SizedBox(height: 11),
        // Two colour-coded icon tiles — the earlier three-chip row also
        // carried a "Next reminder" chip, dropped per request so each
        // tile has room to breathe instead of squeezing into a third.
        Row(children: [
          _metricTile(
            Icons.access_time_rounded,
            C.purple,
            C.purpleLight,
            nextReminder == null
                ? '--'
                : (nextReminder['time'] ?? '--').toString(),
            'Next alarm',
          ),
          const SizedBox(width: 8),
          _metricTile(
            Icons.notifications_active_rounded,
            C.yellowDark,
            C.yellow.withOpacity(.16),
            '$todayCount',
            'Alarms today',
          ),
        ]),
        // Show all submitted check-in data as chips
        if (_checkInDone && _todayActivity != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.check_circle_rounded, size: 14, color: C.green),
            const SizedBox(width: 5),
            Text(_diaryStatusLabel,
                style: poppins(11, w: FontWeight.w800, c: C.green)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ..._buildCheckInChips(_todayActivity!),
          ]),
          const SizedBox(height: 9),
          _whatsAppShareButton(DateTime.now(), checkedIn: true, checkIn: _todayActivity),
          const SizedBox(height: 3),
        ],
        if (!_checkInDone) ...[
          const SizedBox(height: 11),
          GestureDetector(
            onTap: _openCheckIn,
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                gradient: _isCheckInWindowOpen
                    ? const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFDD66), C.yellow],
                      )
                    : null,
                color: _isCheckInWindowOpen ? null : C.bg2,
                borderRadius: BorderRadius.circular(14),
                boxShadow: _isCheckInWindowOpen
                    ? [
                        BoxShadow(
                          color: C.yellow.withOpacity(.35),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: _isCheckInWindowOpen
                    ? Text('Start daily check-in →',
                        style: poppins(12.5, w: FontWeight.w900, c: C.ink))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_clock_rounded, size: 15, color: C.txm),
                        const SizedBox(width: 6),
                        Text(_diaryStatusLabel,
                            style: poppins(12.5, w: FontWeight.w700, c: C.txm)),
                      ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  // Small standalone "today's steps" section — count comes from
  // StepService, which reads the phone's own hardware step counter,
  // so it's accurate even if the app was killed/closed earlier today.
  // Slim full-width strip, sitting right under the "A day in my life"
  // card — deliberately lower-profile than that card so the two
  // together take less vertical space than the old stacked layout did.

  // ── Pages of My Life (diary card) ─────────────────────────────────────
  Widget _pagesOfMyLifeCard() {
    final open = _isCheckInWindowOpen;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFBEA), Color(0xFFFFF1BF)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.yellowBorder),
        boxShadow: [
          BoxShadow(
              color: C.ink.withOpacity(.07), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const SizedBox(
            width: 76,
            child: Center(child: Text('📖', style: TextStyle(fontSize: 46))),
          ),
          Container(width: 1.5, height: 62, color: C.yellowBorder),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Pages of My Life',
                  style: poppins(20, w: FontWeight.w900, c: C.ink, h: 1.15)),
              const SizedBox(height: 3),
              Text(
                  _checkInDone
                      ? "Today's page is saved. Lovely."
                      : 'Your day is waiting to be remembered.',
                  style: poppins(13, w: FontWeight.w600, c: C.ink, h: 1.3)
                      .copyWith(fontStyle: FontStyle.italic)),
              if (!_checkInDone && !open) ...[
                const SizedBox(height: 3),
                Text('Your personal diary opens at 8:00 PM.',
                    style: poppins(12, c: C.txm, h: 1.3)),
              ],
            ]),
          ),
        ]),
        if (_checkInDone && _todayActivity != null) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ..._buildCheckInChips(_todayActivity!),
          ]),
          const SizedBox(height: 8),
          _whatsAppShareButton(DateTime.now(), checkedIn: true, checkIn: _todayActivity),
        ] else ...[
          const SizedBox(height: 10),
          Container(height: 1, color: C.yellowBorder.withOpacity(.6)),
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.schedule_rounded, size: 20, color: C.ink),
            const SizedBox(width: 8),
            Expanded(
              child: Text(open ? "Ready when you are" : 'Come back this evening',
                  style: poppins(13.5, w: FontWeight.w600, c: C.ink)),
            ),
            GestureDetector(
              onTap: _openCheckIn,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  gradient: open
                      ? const LinearGradient(colors: [Color(0xFFFFDD66), C.yellow])
                      : null,
                  color: open ? null : const Color(0xFFFFE680),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(open ? "Write today's page →" : 'Opens at 8 PM',
                    style: poppins(13, w: FontWeight.w900, c: C.ink)),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  // ── Upcoming Sessions (next activity) ─────────────────────────────────
  String _hmLabel(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    final parts = raw.split(':');
    final h = int.tryParse(parts[0]);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    if (h == null || m == null) return '';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h >= 12 ? 'PM' : 'AM'}';
  }

  DateTime? _startOf(Map d) {
    final date = DateTime.tryParse('${d['date']}');
    if (date == null) return null;
    final parts = '${d['time'] ?? '00:00:00'}'.split(':');
    return DateTime(date.year, date.month, date.day, int.tryParse(parts[0]) ?? 0,
        parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
  }

  Map? _nextSession() {
    Map? best;
    DateTime? bestAt;
    int bestRank = 9;
    for (final d in _activityDays) {
      if (d is! Map) continue;
      final st = d['status']?.toString();
      if (st != 'today' && st != 'locked') continue;
      final at = _startOf(d);
      if (at == null) continue;
      final rank = st == 'today' ? 0 : 1;
      if (best == null ||
          rank < bestRank ||
          (rank == bestRank && at.isBefore(bestAt!))) {
        best = d;
        bestAt = at;
        bestRank = rank;
      }
    }
    return best;
  }

  String _startsIn(DateTime at) {
    final diff = at.difference(DateTime.now());
    if (diff.isNegative) return 'Starting now';
    final d = diff.inDays, h = diff.inHours % 24, m = diff.inMinutes % 60;
    if (d > 0) return 'Starts in ${d}d ${h}h';
    if (h > 0) return 'Starts in ${h}h ${m}m';
    return 'Starts in ${m < 1 ? 1 : m}m';
  }

  Future<void> _joinSession(Map day) async {
    final activity = (day['activity'] as Map?) ?? {};
    final meet = CommunityMedia.meetUrl(activity);
    if (meet.isNotEmpty) {
      final uri = Uri.tryParse(meet);
      if (uri != null) {
        try {
          if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
        } catch (_) {}
      }
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityParticipateScreen(
          day: Map<String, dynamic>.from(day),
          svc: ActivityService(),
        ),
      ),
    );
    _loadAll();
  }

  Widget _upcomingSessionCard() {
    final day = _nextSession();
    if (day == null) return const SizedBox.shrink();
    final activity = (day['activity'] as Map?) ?? {};
    final title = activity['title']?.toString() ?? 'Session';
    final sub = (activity['text_content']?.toString() ?? '').trim();
    final banner = activity['banner_image']?.toString() ?? '';
    final live = day['status'] == 'today';
    final at = _startOf(day);
    final start = _hmLabel(day['time']?.toString());
    final end = _hmLabel(day['end_time']?.toString());
    final range = end.isEmpty ? start : '$start – $end';
    final pillText = live ? 'Live now' : (at != null ? _startsIn(at) : 'Coming up');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
              color: C.ink.withOpacity(.07), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
                color: C.yellow, borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.event_available_rounded, size: 19, color: C.ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Upcoming Sessions',
                style: poppins(16, w: FontWeight.w900, c: C.ink)),
          ),
          GestureDetector(
            onTap: () => _openSpikeTab(3),
            child: Text('View All →',
                style: poppins(12.5, w: FontWeight.w800, c: C.ink)),
          ),
        ]),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 92,
                // Positioned.fill so a big photo cannot stretch the card's height.
                child: Stack(children: [
                  Positioned.fill(
                    child: banner.isNotEmpty
                        ? Image.network(banner,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _sessionPlaceholder())
                        : _sessionPlaceholder(),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE9EE),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: poppins(15, w: FontWeight.w900, c: C.ink, h: 1.2)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: poppins(11.5, c: C.txm)),
                      ],
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.schedule_rounded, size: 15, color: C.ink),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(range,
                              style: poppins(12.5, w: FontWeight.w700, c: C.ink)),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 6, children: [
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: live
                                ? const Color(0xFFD6F5E0)
                                : const Color(0xFFE3F5EA),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(pillText,
                              style: poppins(11.5, w: FontWeight.w800,
                                  c: const Color(0xFF1E7A43))),
                        ),
                        GestureDetector(
                          onTap: live ? () => _joinSession(day) : () => _openSpikeTab(3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              gradient: live
                                  ? const LinearGradient(
                                      colors: [Color(0xFFFFDD66), C.yellow])
                                  : null,
                              color: live ? null : C.bg2,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: live ? C.yellowDark : C.bd, width: 1.2),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(
                                  live
                                      ? Icons.play_circle_outline_rounded
                                      : Icons.lock_clock_rounded,
                                  size: 16,
                                  color: live ? C.ink : C.txm),
                              const SizedBox(width: 5),
                              Text(live ? 'Join Session' : 'Opens at $start',
                                  style: poppins(12, w: FontWeight.w800,
                                      c: live ? C.ink : C.txm)),
                            ]),
                          ),
                        ),
                      ]),
                    ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _sessionPlaceholder() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFD6F5E0), Color(0xFFFFE9B0)],
          ),
        ),
        child: const Center(child: Text('🧘', style: TextStyle(fontSize: 38))),
      );

  Widget _stepsSection() => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFFEAF8EE), Color(0xFFD9F2E0)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFBFE6CB)),
        ),
        child: Row(children: [
          AnimatedBuilder(
            animation: _stepsPulseCtrl,
            builder: (context, child) {
              final t = _stepsPulseCtrl.value;
              return Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF34D399), Color(0xFF16A34A)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: C.green.withOpacity(.25 + t * .2),
                      blurRadius: 10 + t * 5,
                    ),
                  ],
                ),
                child: Transform.translate(
                  offset: Offset(-1.4 + t * 2.8, 0),
                  child: child,
                ),
              );
            },
            child: const Icon(Icons.directions_walk_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's Steps",
                    style: poppins(14, w: FontWeight.w800, c: C.ink)),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _todaySteps.toString().replaceAllMapped(
                              RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ','),
                          style: poppins(32, w: FontWeight.w900, c: C.ink, h: 1.1),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text('steps today',
                          style: poppins(12, w: FontWeight.w600, c: C.txm)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Text('👟', style: TextStyle(fontSize: 34)),
          GestureDetector(
            onTap: _shareStepsViaWhatsApp,
            child: Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.75),
                borderRadius: BorderRadius.circular(11),
              ),
              child: const Icon(Icons.share_rounded, size: 17, color: Color(0xFF128C7E)),
            ),
          ),
        ]),
      );

  void _shareStepsViaWhatsApp() {
    Share.share("I've walked $_todaySteps steps today on ElderZha! 🚶");
  }

  // Colour-coded icon tile used for the "Next alarm" / "Alarms today"
  // pair in the "A day in my life" card — replaces the old plain
  // 3-up _todayMetric row for these two (still used elsewhere).
  Widget _metricTile(
    IconData icon,
    Color accent,
    Color bg,
    String value,
    String label,
  ) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: C.white),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: poppins(14, w: FontWeight.w800, c: C.ink)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: poppins(8.5, w: FontWeight.w700, c: C.txm)),
                ],
              ),
            ),
          ]),
        ),
      );

  Widget _todayMetric(String value, String label) => Expanded(
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFFFBFAF5),
            borderRadius: BorderRadius.circular(14),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: poppins(13, w: FontWeight.w900, c: C.ink)),
            const SizedBox(height: 2),
            Text(label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: poppins(8, w: FontWeight.w700, c: C.txm)),
          ]),
        ),
      );

  Widget _referCard() => GestureDetector(
        onTap: () => Navigator.of(context).pushNamed(AppRoutes.refer),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: C.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: C.yellowBorder),
            boxShadow: [
              BoxShadow(
                  color: C.ink.withOpacity(.07),
                  blurRadius: 16,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Row(children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                  color: Color(0xFF9B3FE0), shape: BoxShape.circle),
              child: const Icon(Icons.groups_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ValueListenableBuilder<int>(
                valueListenable: FeatureFlags.seedsPerReferral,
                builder: (_, per, __) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Refer a Friend',
                          style: poppins(16, w: FontWeight.w900, c: C.ink)),
                      const SizedBox(height: 2),
                      Text('Invite & earn $per Zha Seeds for every successful referral.',
                          style: poppins(12, w: FontWeight.w600, c: C.txm, h: 1.3)),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<int>(
                        valueListenable: FeatureFlags.referCount,
                        builder: (_, n, __) => Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1BF),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: C.yellowBorder),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(n == 1 ? '1 Referral' : '$n Referrals',
                                style: poppins(12.5, w: FontWeight.w800, c: C.ink)),
                            const Icon(Icons.chevron_right_rounded,
                                size: 18, color: C.ink),
                          ]),
                        ),
                      ),
                    ]),
              ),
            ),
            const Text('🎁', style: TextStyle(fontSize: 44)),
          ]),
        ),
      );

  Widget _quickActions() => Row(children: [
        Expanded(
          child: _quickAction(
            Icons.mood_rounded,
            'Check-in',
            _checkInDone ? null : _openCheckIn,
            active: !_checkInDone,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _quickAction(
            Icons.notifications_active_rounded,
            'Reminder',
            widget.onOpenReminder ??
                () => Navigator.pushNamed(context, AppRoutes.reminder),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _quickAction(
            Icons.bolt_rounded,
            'Spike',
            widget.onOpenSpike ??
                () => Navigator.pushNamed(context, AppRoutes.community),
          ),
        ),
      ]);

  Widget _quickAction(IconData icon, String label, VoidCallback? onTap,
          {bool active = false}) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          height: 66,
          decoration: BoxDecoration(
            color: active ? C.yellow : C.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: active ? C.yellowDark : C.bd),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 22, color: active ? C.ink : C.txl),
            const SizedBox(height: 4),
            Text(label,
                style:
                    poppins(10, w: FontWeight.w900, c: active ? C.ink : C.txm)),
          ]),
        ),
      );

  // ── Today at a Glance — quick shortcut into today's Poll/Activity,
  // shown only when there's actually something today (see the
  // (_todayPollCount > 0 || _todayActivityCount > 0) check at the
  // call site) so it never sits there empty.
  Widget _todayAtGlanceStrip() => Row(children: [
        if (_todayPollCount > 0)
          Expanded(
            child: _glancePill(
              Icons.how_to_vote_rounded,
              _todayPollCount == 1 ? '1 Poll today' : '$_todayPollCount Polls today',
              const Color(0xFFE8F0FE),
              const Color(0xFF1D4ED8),
              () => _openSpikeTab(2), // Polls sub-tab
            ),
          ),
      ]);

  Widget _glancePill(IconData icon, String label, Color bg, Color fg,
          VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            color: C.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: C.ink.withOpacity(.06),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(fg, Colors.white, 0.75)!,
                    Color.lerp(fg, Colors.white, 0.4)!,
                  ],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: poppins(13, w: FontWeight.w800, c: fg, h: 1.2)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: fg),
          ]),
        ),
      );

  // Deep-links into Spike's Polls (2) or Activities (3) sub-tab,
  // matching the same navigation pattern already used for
  // notification-tap routing elsewhere in the app.
  void _openSpikeTab(int communityTab) {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.home,
      (route) => false,
      arguments: {'tab': 2, 'communityTab': communityTab},
    );
  }

  Widget _secLabel(IconData icon, String label) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 8),
        child: Row(
          children: [
            Icon(icon, size: 14, color: C.yellowDark),
            const SizedBox(width: 6),
            Text(
              label.toUpperCase(),
              style: poppins(11, w: FontWeight.w700, c: C.txl),
            ),
          ],
        ),
      );

  // ── Activity chip from home activities API ────────────────
  Widget _activityChip(dynamic a) {
    final name = a['title'] ?? a['name'] ?? '';
    final emoji = a['emoji'] ?? '🏃';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.bd),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: poppins(13, w: FontWeight.w600, c: C.ink),
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 18, color: C.txl),
        ],
      ),
    );
  }

  // ── Calendar ──────────────────────────────────────────────
  // Counts everything SPECIAL scheduled for a given date — activities,
  // polls, and dated reminders (family birthdays/anniversaries, custom
  // one-time reminders). Deliberately excludes routine daily medical/
  // food alarms, since those recur every single day and would make
  // every future date show the same baseline count, diluting the
  // badge's usefulness for spotting genuinely special upcoming items.
  // Reuses data already fetched elsewhere on Home — no new API calls.
  int _upcomingCountForDay(DateTime day) {
    bool matchesDate(dynamic d) {
      if (d is! Map) return false;
      final date = DateTime.tryParse(d['date']?.toString() ?? '');
      if (date == null) return false;
      return date.year == day.year &&
          date.month == day.month &&
          date.day == day.day;
    }

    final activityCount = _activityDays.where(matchesDate).length;
    final pollCount = _pollDays.where(matchesDate).length;
    final datedReminderCount = _reminders.where((item) {
      final raw =
          (item['date'] ?? item['event_date'] ?? item['reminder_date'] ?? '')
              .toString();
      if (raw.isEmpty) return false;
      final parsed = _tryParseDate(raw);
      if (parsed == null) return false;
      return parsed.year == day.year &&
          parsed.month == day.month &&
          parsed.day == day.day;
    }).length;
    return activityCount + pollCount + datedReminderCount;
  }

  Widget _weekStrip() {
    const weekdays = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
    final weekStart = _focusedWeekStart;
    final weekEnd = weekStart.add(const Duration(days: 6));
    final now = DateTime.now();
    final currentWeekStart = now.subtract(Duration(days: now.weekday % 7));
    final _isCurrentWeek = _dateOnly(weekStart) == _dateOnly(currentWeekStart);
    final rangeLabel = weekStart.month == weekEnd.month
        ? '${_monthShort(weekStart)} ${weekStart.day} - ${weekEnd.day}'
        : '${_monthShort(weekStart)} ${weekStart.day} - ${_monthShort(weekEnd)} ${weekEnd.day}';

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -200) {
          // Swiped left → next week
          setState(() => _focusedWeekStart = weekStart.add(const Duration(days: 7)));
        } else if (velocity > 200) {
          // Swiped right → previous week
          setState(() => _focusedWeekStart = weekStart.subtract(const Duration(days: 7)));
        }
      },
      child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: C.ink.withOpacity(.07),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 56,
                child: !_isCurrentWeek
                    ? GestureDetector(
                        onTap: () => setState(() => _focusedWeekStart =
                            now.subtract(Duration(days: now.weekday % 7))),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: C.yellowLight,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('Today',
                              style: poppins(10.5, w: FontWeight.w800, c: C.yellowDeep)),
                        ),
                      )
                    : null,
              ),
              Row(children: [
                GestureDetector(
                  onTap: () => setState(() =>
                      _focusedWeekStart = weekStart.subtract(const Duration(days: 7))),
                  child: const Icon(Icons.chevron_left_rounded, size: 18, color: C.txl),
                ),
                const SizedBox(width: 6),
                Text(rangeLabel, style: poppins(13, w: FontWeight.w700, c: C.ink)),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => setState(() =>
                      _focusedWeekStart = weekStart.add(const Duration(days: 7))),
                  child: const Icon(Icons.chevron_right_rounded, size: 18, color: C.txl),
                ),
              ]),
              const SizedBox(width: 56),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(7, (i) {
              final cellDate = weekStart.add(Duration(days: i));
              final type = _dayType(cellDate);
              final isSel = _dateOnly(_selectedDay) == _dateOnly(cellDate);
              final moodEmoji = type == 'checkin' ? _moodEmojiForDay(cellDate) : '';
              Color bg, fg;
              switch (type) {
                case 'checkin':
                  bg = C.greenLight;
                  fg = C.green;
                  break;
                case 'miss':
                  bg = C.bg3;
                  fg = C.txl;
                  break;
                case 'event':
                  bg = C.yellowMid;
                  fg = C.yellowDeep;
                  break;
                case 'today':
                  bg = C.ink;
                  fg = Colors.white;
                  break;
                default:
                  bg = C.bg3;
                  fg = const Color(0xFFCCCCCC);
                  break;
              }
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i != 6 ? 4 : 0),
                  child: GestureDetector(
                    onTap: type != 'future'
                        ? () {
                            setState(() => _selectedDay = cellDate);
                            // Today's own status already has a
                            // permanent card just below — only past
                            // dates need the pop-up.
                            if (!_isToday(cellDate)) {
                              _openDayDetailSheet(cellDate);
                            }
                          }
                        : null,
                    child: Container(
                      height: 62,
                      decoration: BoxDecoration(
                        gradient: type == 'today'
                            ? const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF2A2438), C.ink],
                              )
                            : isSel
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color(0xFFFFDD66), C.yellow],
                                  )
                                : null,
                        color: (isSel || type == 'today') ? null : bg,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: type == 'today'
                            ? [
                                BoxShadow(
                                  color: C.ink.withOpacity(.25),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : isSel
                                ? [
                                    BoxShadow(
                                      color: C.yellow.withOpacity(.3),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(weekdays[i],
                              style: poppins(9, w: FontWeight.w700,
                                  c: type == 'today'
                                      ? Colors.white70
                                      : isSel ? C.ink.withOpacity(.7) : fg.withOpacity(.7))),
                          const SizedBox(height: 2),
                          Text('${cellDate.day}',
                              style: poppins(13, w: FontWeight.w800,
                                  c: type == 'today'
                                      ? Colors.white
                                      : isSel ? C.ink : fg)),
                          const SizedBox(height: 2),
                          Builder(builder: (_) {
                            if (moodEmoji.isNotEmpty) {
                              return Text(moodEmoji,
                                  style: const TextStyle(fontSize: 12, height: 1));
                            }
                            final showCount = type == 'future' || type == 'miss';
                            final upcomingCount =
                                showCount ? _upcomingCountForDay(cellDate) : 0;
                            if (upcomingCount > 0) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: type == 'miss' ? C.txl : C.yellowDeep,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  upcomingCount > 9 ? '9+' : '$upcomingCount',
                                  style: poppins(8, w: FontWeight.w800, c: Colors.white),
                                ),
                              );
                            }
                            return SizedBox(
                              width: 5, height: 5,
                              child: type == 'event'
                                  ? const DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: C.orange, shape: BoxShape.circle))
                                  : null,
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _leg(C.green, 'Memories'),
              const SizedBox(width: 12),
              _leg(C.orange, 'Bookmarks'),
              const SizedBox(width: 12),
              _leg(C.txl.withOpacity(0.4), 'Empty pages'),
            ],
          ),
        ],
      ),
      ),
    );
  }


  Widget _leg(Color c, String t) => Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            t,
            style: poppins(10, w: FontWeight.w600, c: C.txl),
          ),
        ],
      );

  String _moodEmojiForDay(DateTime target) {
    Map<String, dynamic>? match;
    for (final item in _monthData) {
      if (item is! Map) continue;
      final parsed = _tryParseDate(
        (item['date'] ?? item['activity_date'] ?? item['created_at'] ?? '')
            .toString(),
      );
      if (parsed == null) continue;
      if (parsed.year == target.year &&
          parsed.month == target.month &&
          parsed.day == target.day) {
        match = Map<String, dynamic>.from(item);
        break;
      }
    }
    if (match == null &&
        target.year == DateTime.now().year &&
        target.month == DateTime.now().month &&
        target.day == DateTime.now().day) {
      match = _todayActivity;
    }
    final raw = _field(match, ['mood_emoji', 'emoji', 'mood_icon', 'icon']);
    if (raw.isNotEmpty && raw.length <= 4) return raw;
    final mood = _field(match, ['mood', 'mood_name', 'feeling']).toLowerCase();
    if (mood.contains('sad')) return '😔';
    if (mood.contains('okay')) return '🙂';
    if (mood.contains('calm')) return '😌';
    if (mood.contains('love')) return '🥰';
    if (mood.contains('angry')) return '😤';
    if (mood.contains('fear')) return '😨';
    if (mood.contains('confus')) return '😕';
    if (mood.contains('excited')) return '🤩';
    if (mood.contains('happy')) return '😊';
    return '';
  }

  String _detailLabel() {
    final t = _dayType(_selectedDay);
    final d = _selectedDay.day;
    final m = _monthShort(_selectedDay);
    if (t == 'checkin') return '$m $d · Check-in entry';
    if (t == 'event') return '$m $d · Events & reminders';
    if (t == 'miss') return '$m $d · Missed';
    if (t == 'today') return 'Today · $m $d';
    return 'Reminders & Events';
  }

  // Opens the tapped date's entry as a bottom sheet — an overlay on
  // top of the whole screen rather than a card inserted into the
  // scrollable list, so it's visible the instant you tap regardless
  // of where the calendar strip is scrolled to. _selectedDay is
  // already set by the caller before this runs, so _detailCard()
  // (which reads _selectedDay directly) renders the right day.
  void _openDayDetailSheet(DateTime day) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          left: 14,
          right: 14,
          top: 8,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Drag handle — signals this is a dismissible
                  // pop-up (swipe down, tap the dimmed backdrop, or
                  // the card's own close button all dismiss it).
                  Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: C.bd,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 2),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _detailLabel(),
                        style: poppins(11, w: FontWeight.w700, c: C.txl),
                      ),
                    ),
                  ),
                  _detailCard(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailCard() {
    final t = _dayType(_selectedDay);
    final d = _selectedDay.day;
    final m = _monthShort(_selectedDay);
    void close() {
      setState(() => _selectedDay = DateTime.now());
      Navigator.of(context).maybePop();
    }

    final dayReminders = _datedRemindersForDay(_selectedDay);
    final checkIn = _checkInForSelectedDay();
    debugPrint('=== _detailCard: selectedDay=$_selectedDay, dayType=$t ===');
    debugPrint('=== _detailCard: checkIn=$checkIn ===');

    switch (t) {
      case 'checkin':
        final notes = _field(checkIn, ['notes', 'note', 'description']);
        final summary = _buildFullDaySummary(checkIn);
        final rows = _checkInRows(checkIn);
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFF1FFF6), Color(0xFFFFFFFF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: C.green, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0B000000),
                blurRadius: 14,
                offset: Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: C.greenLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_rounded,
                        color: C.green, size: 25),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$m $d · Daily check-in saved',
                            style: poppins(14, w: FontWeight.w800, c: C.ink)),
                        const SizedBox(height: 3),
                        Text(
                          summary.isNotEmpty
                              ? summary
                              : 'Your check-in has been recorded',
                          style: poppins(12, c: C.txm, h: 1.35),
                        ),
                      ],
                    ),
                  ),
                  // Only shown when viewing a past date (this card is
                  // promoted right under the calendar strip for that
                  // case) — an easy way back to today's own card,
                  // matching the close affordance already on the
                  // 'event'/'miss' cards below.
                  if (!_isToday(_selectedDay))
                    GestureDetector(
                      onTap: close,
                      child: const Padding(
                        padding: EdgeInsets.only(left: 6, top: 2),
                        child: Icon(Icons.close, size: 16, color: C.txl),
                      ),
                    ),
                ],
              ),
              if (_isToday(_selectedDay)) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: C.greenLight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(_diaryStatusLabel,
                      style: poppins(10.5, w: FontWeight.w800, c: C.green)),
                ),
              ],
              _activityPollStatusSection(_selectedDay),
              if (_checkInEmojiSequence(checkIn).isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _checkInEmojiSequence(checkIn)
                      .map((e) => _colorChip(e.key, e.value))
                      .toList(),
                ),
              ],
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: C.white.withOpacity(.72),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.bd),
                  ),
                  child: Text(
                    notes,
                    style: poppins(12, c: C.txm, h: 1.6),
                  ),
                ),
              ],
              if (rows.isEmpty && notes.isEmpty)
                Text('Check-in submitted for this date',
                    style: poppins(12, c: C.txl)),
              const SizedBox(height: 12),
              _whatsAppShareButton(_selectedDay, checkedIn: true, checkIn: checkIn),
            ],
          ),
        );
      case 'event':
        return _card(
          borderColor: C.orange,
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    '$m $d · Events',
                    style: poppins(14, w: FontWeight.w700, c: C.ink),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: close,
                    child: const Icon(Icons.close, size: 16, color: C.txl),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (dayReminders.isEmpty)
                Text(
                  'No reminders returned for this date',
                  style: poppins(12, c: C.txl),
                )
              else
                ...dayReminders.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: C.blueLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.notifications_active_outlined,
                            size: 20,
                            color: C.blue,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r['title']?.toString() ?? 'Reminder',
                                style: poppins(
                                  13,
                                  w: FontWeight.w700,
                                  c: C.ink,
                                ),
                              ),
                              Text(
                                '${r['type'] ?? 'Reminder'} · ${r['time'] ?? ''}',
                                style: poppins(11, c: C.txl),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      case 'miss':
        return _card(
          dashed: true,
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: GestureDetector(
                  onTap: close,
                  child: const Icon(Icons.close, size: 16, color: C.txl),
                ),
              ),
              const Text('😴', style: TextStyle(fontSize: 30)),
              const SizedBox(height: 8),
              Text(
                'No check-in on $m $d',
                style: poppins(13, w: FontWeight.w700, c: C.ink),
              ),
              const SizedBox(height: 4),
              Text(
                "You didn't submit your daily check-in this day",
                style: poppins(12, c: C.txl),
                textAlign: TextAlign.center,
              ),
              _activityPollStatusSection(_selectedDay),
              const SizedBox(height: 12),
              _whatsAppShareButton(_selectedDay, checkedIn: false),
            ],
          ),
        );
      case 'today':
        return _card(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: const BoxDecoration(
                  color: C.yellowLight,
                  shape: BoxShape.circle,
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/images/home_header_photo.jpg',
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today · $m $d",
                      style: poppins(14, w: FontWeight.w700, c: C.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _diaryStatusLabel,
                      style: poppins(12, w: FontWeight.w700, c: C.txl),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: _openCheckIn,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                        decoration: BoxDecoration(
                          color: C.yellow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _isCheckInWindowOpen ? 'Do check-in now →' : _diaryStatusLabel,
                          style: poppins(13, w: FontWeight.w700, c: C.ink),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      default:
        // Default: reminders list
        return _card(
          child: Column(
            children: [
              if (dayReminders.isEmpty)
                Text('No reminders for this date', style: poppins(12, c: C.txl))
              else
                ...dayReminders.asMap().entries.map(
                      (e) => Column(
                        children: [
                          _remindRow(
                            Icons.notifications_active_outlined,
                            C.yellowLight,
                            C.yellowDark,
                            e.value['title']?.toString() ?? 'Reminder',
                            '${e.value['time'] ?? ''}',
                            e.value['type']?.toString() ?? 'Reminder',
                            C.yellowMid,
                            C.yellowDeep,
                          ),
                          if (e.key != dayReminders.length - 1)
                            const Divider(height: 1),
                        ],
                      ),
                    ),
            ],
          ),
        );
    }
  }

  Map<String, dynamic>? _nextReminderForToday() {
    final reminders = _remindersForDay(DateTime.now())
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList(growable: false);
    if (reminders.isEmpty) return null;
    reminders.sort((a, b) {
      final at = _minutesOfDay(a['time']?.toString() ?? '');
      final bt = _minutesOfDay(b['time']?.toString() ?? '');
      return at.compareTo(bt);
    });
    final now = TimeOfDay.now();
    final current = now.hour * 60 + now.minute;
    for (final reminder in reminders) {
      if (_minutesOfDay(reminder['time']?.toString() ?? '') >= current) {
        return reminder;
      }
    }
    return reminders.first;
  }

  int _activeDaysInFocusedMonth() {
    final days = <int>{};
    for (final item in _monthData) {
      if (item is! Map) continue;
      final parsed = _tryParseDate(
        (item['date'] ?? item['activity_date'] ?? item['created_at'] ?? '')
            .toString(),
      );
      if (parsed == null ||
          parsed.year != _focusedMonth.year ||
          parsed.month != _focusedMonth.month) {
        continue;
      }
      if (_truthy(item['has_checkin']) ||
          _truthy(item['is_completed']) ||
          _truthy(item['submitted']) ||
          item['mood'] != null) {
        days.add(parsed.day);
      }
    }
    final now = DateTime.now();
    if (_checkInDone &&
        now.year == _focusedMonth.year &&
        now.month == _focusedMonth.month) {
      days.add(now.day);
    }
    return days.length;
  }

  int _minutesOfDay(String raw) {
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return 24 * 60;
    final amPm = clean.contains('pm')
        ? 'pm'
        : clean.contains('am')
            ? 'am'
            : '';
    final digits = clean.replaceAll(RegExp(r'[^0-9:]'), '');
    final parts = digits.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 24;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
    var h = hour;
    if (amPm == 'pm' && h < 12) h += 12;
    if (amPm == 'am' && h == 12) h = 0;
    return h * 60 + minute;
  }

  String _monthTitle(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  String _timeBasedGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _monthShort(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[date.month - 1];
  }

  List _remindersForSelectedDay() {
    return _remindersForDay(_selectedDay);
  }

  // Dated reminders only — excludes daily medical/food alarms, which
  // apply to every day and should never make an otherwise-ordinary
  // day look like it has a specific "event" on Home.
  List _datedRemindersForDay(DateTime day) {
    return _reminders.where((item) {
      final raw =
          (item['date'] ?? item['event_date'] ?? item['reminder_date'] ?? '')
              .toString();
      final repeat = _truthy(item['repeat']) ||
          _truthy(item['is_repeat']) ||
          _truthy(item['is_recurring']);
      if (raw.isEmpty) return repeat;
      final parsed = _tryParseDate(raw);
      if (parsed == null) return repeat;
      return parsed.year == day.year &&
          parsed.month == day.month &&
          parsed.day == day.day;
    }).toList();
  }

  List _remindersForDay(DateTime day) {
    final dated = _reminders.where((item) {
      final raw =
          (item['date'] ?? item['event_date'] ?? item['reminder_date'] ?? '')
              .toString();
      final repeat = _truthy(item['repeat']) ||
          _truthy(item['is_repeat']) ||
          _truthy(item['is_recurring']);
      if (raw.isEmpty) return repeat;
      final parsed = _tryParseDate(raw);
      if (parsed == null) return repeat;
      return parsed.year == day.year &&
          parsed.month == day.month &&
          parsed.day == day.day;
    }).toList();

    final daily = _dailyAlarmReminders();
    return [...dated, ...daily];
  }

  List<Map<String, dynamic>> _dailyAlarmReminders() {
    final d = _medicalRecord;
    if (d == null) return [];
    final items = <Map<String, dynamic>>[];
    void add(String key, String statusKey, String label, String type) {
      if (!_truthy(d[statusKey])) return;
      final value = d[key];
      if (value == null || value.toString().trim().isEmpty) return;
      items.add({
        'title': label,
        'time': value.toString(),
        'type': type,
        'repeat': 1
      });
    }

    if (_truthy(d['medical_alarm'])) {
      add('m_before_food', 'morning_status', 'Morning medicine before food', 'Medical');
      add('m_after_food', 'morning_status', 'Morning medicine after food', 'Medical');
      add('af_before_food', 'afternoon_status', 'Afternoon medicine before food', 'Medical');
      add('af_after_food', 'afternoon_status', 'Afternoon medicine after food', 'Medical');
      add('n_before_food', 'night_status', 'Night medicine before food', 'Medical');
      add('n_after_food', 'night_status', 'Night medicine after food', 'Medical');
    }
    // Note: actual DB column is 'food_alaram' (typo in the database
    // itself, not a mistake here) — matching it exactly since that's
    // what the live API actually returns.
    if (_truthy(d['food_alaram'])) {
      add('bf_time', 'breakfast_status', 'Breakfast reminder', 'Food');
      add('l_time', 'lunch_status', 'Lunch reminder', 'Food');
      add('d_time', 'dinner_status', 'Dinner reminder', 'Food');
    }
    return items;
  }

  Map<String, dynamic>? _checkInForSelectedDay() {
    final now = DateTime.now();
    if (_selectedDay.year == now.year &&
        _selectedDay.month == now.month &&
        _selectedDay.day == now.day &&
        _todayActivity != null &&
        _todayActivity!.isNotEmpty) {
      return _todayActivity;
    }
    for (final item in _monthData) {
      if (item is! Map) continue;
      final parsed = _tryParseDate(
        (item['date'] ?? item['activity_date'] ?? item['created_at'] ?? '')
            .toString(),
      );
      if (parsed == null) continue;
      if (parsed.year == _selectedDay.year &&
          parsed.month == _selectedDay.month &&
          parsed.day == _selectedDay.day) {
        return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  // Maps a check-in field's text value to a representative emoji —
  // covers the common mood/weather/people/activity selections, with
  // a sensible fallback per field type for anything unmapped.
  String _emojiForFieldValue(String fieldType, String value) {
    final v = value.toLowerCase();
    switch (fieldType) {
      case 'mood':
        if (v.contains('happy') || v.contains('great') || v.contains('good')) return '😊';
        if (v.contains('sad') || v.contains('down')) return '😔';
        if (v.contains('tired') || v.contains('exhaust')) return '😴';
        if (v.contains('excit') || v.contains('joy')) return '🤩';
        if (v.contains('calm') || v.contains('peace')) return '😌';
        if (v.contains('anxious') || v.contains('worried') || v.contains('stress')) return '😟';
        if (v.contains('angry') || v.contains('frustrat')) return '😠';
        if (v.contains('sick') || v.contains('unwell') || v.contains('pain')) return '🤒';
        return '🙂';
      case 'weather':
        if (v.contains('sun') || v.contains('clear')) return '☀️';
        if (v.contains('rain')) return '🌧️';
        if (v.contains('cloud')) return '☁️';
        if (v.contains('storm') || v.contains('thunder')) return '⛈️';
        if (v.contains('cold') || v.contains('cool')) return '🌤️';
        if (v.contains('hot') || v.contains('warm')) return '🌡️';
        return '🌤️';
      case 'people':
        if (v.contains('family')) return '👨‍👩‍👧';
        if (v.contains('friend')) return '🧑‍🤝‍🧑';
        if (v.contains('grandchild') || v.contains('grandkid')) return '🧒';
        if (v.contains('alone') || v.contains('no one') || v.contains('nobody')) return '🧍';
        return '👥';
      case 'places':
        if (v.contains('home')) return '🏠';
        if (v.contains('park')) return '🌳';
        if (v.contains('temple') || v.contains('church') || v.contains('mosque')) return '🛕';
        if (v.contains('market') || v.contains('shop')) return '🛒';
        if (v.contains('hospital') || v.contains('clinic') || v.contains('doctor')) return '🏥';
        return '📍';
      case 'activity':
        if (v.contains('walk')) return '🚶';
        if (v.contains('yoga') || v.contains('exercise') || v.contains('workout')) return '🧘';
        if (v.contains('read')) return '📖';
        if (v.contains('cook')) return '🍳';
        if (v.contains('tv') || v.contains('movie')) return '📺';
        if (v.contains('garden')) return '🌱';
        return '🎯';
      default:
        return '✨';
    }
  }

  // Builds the ordered list of (emoji, label) pairs for a check-in,
  // used by the animated staggered-reveal row.
  List<MapEntry<String, String>> _checkInEmojiSequence(Map<String, dynamic>? item) {
    debugPrint('=== _checkInEmojiSequence raw item ===');
    debugPrint('$item');
    debugPrint('=== end raw item ===');
    final sequence = <MapEntry<String, String>>[];

    // Single-value fields — one emoji each.
    void addSingle(String fieldType, List<String> keys, String label) {
      final value = _field(item, keys);
      if (value.isEmpty) return;
      sequence.add(MapEntry(_emojiForFieldValue(fieldType, value), label));
    }

    // Multi-value fields (People/Places/Activities can each have
    // several selections) — one emoji PER selected item, not one
    // combined emoji for the whole field. This was the actual bug
    // behind "not all submitted emojis showing".
    void addMulti(String fieldType, List<String> keys, String label) {
      if (item == null) return;
      final matchedKey = keys.firstWhere((k) => item[k] != null, orElse: () => '');
      final raw = matchedKey.isEmpty ? null : item[matchedKey];
      List<String> values;
      if (raw is List) {
        values = raw
            .map((e) => e is Map
                ? (e['name'] ?? e['label'] ?? e['title'] ?? e['value'])?.toString()
                : e?.toString())
            .whereType<String>()
            .where((s) => s.trim().isNotEmpty)
            .toList();
      } else {
        // Fall back to comma-splitting a single combined string, in
        // case the API ever sends this field as text instead of a
        // real list.
        final combined = _field(item, keys);
        values = combined.isEmpty
            ? []
            : combined.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      }
      for (final value in values) {
        sequence.add(MapEntry(_emojiForFieldValue(fieldType, value), '$label: $value'));
      }
    }

    addSingle('mood', ['mood', 'mood_name', 'feeling'], 'Mood');
    addSingle('weather', ['weather', 'weather_name'], 'Weather');
    addMulti('people', ['people', 'persons', 'met_people', 'people_met'], 'People met');
    addMulti('places', ['places', 'place', 'locations', 'places_visited'], 'Places');
    addMulti('activity', ['activities', 'activity', 'activity_name', 'activities_done'], 'Activity');
    return sequence;
  }

  List<MapEntry<String, String>> _checkInRows(Map<String, dynamic>? item) {
    final rows = <MapEntry<String, String>>[];
    void add(String label, List<String> keys) {
      final value = _field(item, keys);
      if (value.isNotEmpty &&
          !rows.any((row) => row.value.toLowerCase() == value.toLowerCase())) {
        rows.add(MapEntry(label, value));
      }
    }

    add('Mood', ['mood', 'mood_name', 'feeling']);
    add('People', ['people', 'persons', 'met_people', 'people_met']);
    add('Places', ['places', 'place', 'locations', 'places_visited']);
    add('Activity', ['activity', 'activities', 'activity_name', 'activities_done']);
    add('Weather', ['weather', 'weather_name']);
    add('Sleep', ['sleep', 'sleep_time', 'sleeping']);
    add('Notes', ['notes', 'note', 'description']);
    return rows;
  }


  List<Widget> _buildCheckInChips(Map<String, dynamic> data) {
    final chips = <Widget>[];
    final fields = [
      {'keys': ['mood', 'mood_name', 'feeling'], 'icon': '😊', 'label': 'Mood'},
      {'keys': ['weather', 'weather_type'], 'icon': '🌤️', 'label': 'Weather'},
      {'keys': ['sleep_time', 'sleep', 'sleeping_time'], 'icon': '😴', 'label': 'Sleep'},
      {'keys': ['energy', 'energy_level'], 'icon': '⚡', 'label': 'Energy'},
      {'keys': ['exercise', 'activity_name'], 'icon': '💪', 'label': 'Exercise'},
      {'keys': ['water', 'water_intake'], 'icon': '💧', 'label': 'Water'},
      {'keys': ['pain', 'pain_level'], 'icon': '🩺', 'label': 'Pain'},
      {'keys': ['notes', 'note', 'description'], 'icon': '📝', 'label': 'Note'},
    ];
    for (final f in fields) {
      final val = _field(data, List<String>.from(f['keys'] as List));
      if (val.isEmpty) continue;
      chips.add(_checkInChip('${f['icon']} ${f['label']}: $val'));
    }
    return chips;
  }

  // Colour-coded chip (icon-in-dot + label) for a single check-in
  // field — mood, activity, people met, places, weather each get
  // their own tint so the set reads at a glance instead of everything
  // being the same colour. `label` comes from _checkInEmojiSequence,
  // e.g. "Mood", "Activity: Walked", "People met: John" — the part
  // before ':' (or the whole label for single-value fields) picks
  // the category.
  (Color, Color) _chipColorsForLabel(String label) {
    final category = label.split(':').first.trim().toLowerCase();
    if (category.startsWith('mood')) return (C.purpleLight, C.purple);
    if (category.startsWith('activity')) return (C.greenLight, C.green);
    const pink = Color(0xFFEE6B9E);
    const pinkLight = Color(0xFFFDEAF1);
    if (category.startsWith('people')) return (pinkLight, pink);
    if (category.startsWith('places')) return (pinkLight, pink);
    if (category.startsWith('weather')) return (C.yellowMid, C.yellowDeep);
    return (C.bg2, C.txm);
  }

  Widget _colorChip(String emoji, String label) {
    final (bg, iconBg) = _chipColorsForLabel(label);
    // Multi-value labels arrive as "Category: Value" (e.g. "Activity:
    // Walked") — show just the value, since the coloured dot already
    // signals the category.
    final text = label.contains(':') ? label.split(':').last.trim() : label;
    return Container(
      padding: const EdgeInsets.only(left: 4, right: 10, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 11, height: 1)),
          ),
          const SizedBox(width: 6),
          Text(text, style: poppins(11, w: FontWeight.w700, c: C.ink)),
        ],
      ),
    );
  }

  Widget _checkInChip(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: C.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: C.yellowBorder),
    ),
    child: Text(label,
        style: poppins(11, w: FontWeight.w600, c: C.txm)),
  );

  String _checkInSummary(Map<String, dynamic>? item) {
    final explicit = _field(item, ['summary', 'one_word', 'word']);
    final mood = _field(item, ['mood', 'mood_name', 'feeling']);
    final activity = _field(item, ['activity', 'activities', 'activity_name']);
    final weather = _field(item, ['weather', 'weather_name']);
    for (final value in [explicit, mood, activity, weather]) {
      final clean = value.trim();
      if (clean.isNotEmpty)
        return clean.split(',').first.trim().split(' ').first;
    }
    return '';
  }

  String _fmtDateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<Map> _activitiesOnDay(DateTime day) {
    final key = _fmtDateKey(day);
    return _activityDays
        .where((d) => d is Map && d['date']?.toString() == key)
        .cast<Map>()
        .toList();
  }

  List<Map> _pollsOnDay(DateTime day) {
    final key = _fmtDateKey(day);
    return _pollDays
        .where((d) => d is Map && d['date']?.toString() == key)
        .cast<Map>()
        .toList();
  }

  // "a, b and c" — natural comma+and joining for any list length.
  String _joinNatural(List<String> items) {
    if (items.isEmpty) return '';
    if (items.length == 1) return items.first;
    if (items.length == 2) return '${items[0]} and ${items[1]}';
    return '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';
  }

  // Richer multi-field summary (mood + people + places + activities
  // + weather + sleep), mirroring the composer built for the
  // check-in submission success screen — reused here so a past
  // day's detail reads the same way.
  String _buildFullDaySummary(Map<String, dynamic>? checkIn) {
    if (checkIn == null) return '';
    final mood = _field(checkIn, ['mood', 'mood_name', 'feeling']);
    final peopleRaw = checkIn['people_met'] ?? checkIn['people'];
    final placesRaw = checkIn['places_visited'] ?? checkIn['places'];
    final actsRaw = checkIn['activities_done'] ?? checkIn['activities'];
    final weather = _field(checkIn, ['weather', 'weather_name']);
    final sleep = _field(checkIn, ['sleep_time', 'sleep']);

    List<String> asList(dynamic raw) {
      if (raw is List) return raw.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
      return [];
    }
    final people = asList(peopleRaw);
    final places = asList(placesRaw);
    final acts = asList(actsRaw);

    final parts = <String>[];
    if (mood.isNotEmpty) parts.add('felt $mood');
    if (people.isNotEmpty) parts.add('met ${_joinNatural(people)}');
    if (places.isNotEmpty) parts.add('visited ${_joinNatural(places)}');
    if (acts.isNotEmpty) parts.add('did ${_joinNatural(acts)}');
    String firstSentence = parts.isNotEmpty ? 'That day you ${_joinNatural(parts)}.' : '';

    final secondParts = <String>[];
    if (weather.isNotEmpty) secondParts.add('it was $weather');
    if (sleep.isNotEmpty) secondParts.add('you slept $sleep');
    String secondSentence = '';
    if (secondParts.isNotEmpty) {
      final joined = _joinNatural(secondParts);
      secondSentence = '${joined[0].toUpperCase()}${joined.substring(1)}.';
    }

    return [firstSentence, secondSentence].where((s) => s.isNotEmpty).join(' ');
  }

  // Compact section showing Activities responded/missed and Polls
  // answered/missed for a specific past day — independent of
  // whether a daily check-in was submitted that day, since these
  // are separate systems.
  Widget _shareCardContent() {
    final day = _shareCardDay ?? DateTime.now();
    final checkedIn = _shareCardCheckedIn;
    final checkIn = _shareCardCheckIn;
    final emojiSeq = checkedIn ? _checkInEmojiSequence(checkIn) : <MapEntry<String, String>>[];
    final activities = _activitiesOnDay(day);
    final polls = _pollsOnDay(day);
    final activitiesReplied = activities.where((a) => a['status'] == 'completed').length;
    final pollsAnswered = polls.where((p) {
      final poll = p['poll'];
      return p['status'] == 'past' && poll is Map && poll['has_voted'] == true;
    }).length;

    return Container(
      width: 340,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: C.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFDD66), C.yellow],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(checkedIn ? Icons.check_rounded : Icons.nightlight_round,
                  color: C.ink, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${_monthShort(day)} ${day.day}, ${day.year}',
                      style: poppins(14, w: FontWeight.w800, c: C.ink)),
                  Text(checkedIn ? 'Daily check-in' : 'No check-in this day',
                      style: poppins(11, c: C.txm)),
                ],
              ),
            ),
          ]),
          if (emojiSeq.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: emojiSeq.map((e) {
              return Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: C.yellowLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(e.key, style: const TextStyle(fontSize: 18)),
              );
            }).toList()),
          ],
          if (checkedIn && _buildFullDaySummary(checkIn).isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _buildFullDaySummary(checkIn),
              style: poppins(12, c: C.txm, h: 1.5),
            ),
          ],
          if (activities.isNotEmpty || polls.isNotEmpty) ...[
            const SizedBox(height: 14),
            if (activities.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '📅 Activities: ${activities.length} posted · replied to $activitiesReplied',
                  style: poppins(11.5, c: C.txm),
                ),
              ),
            if (polls.isNotEmpty)
              Text(
                '🗳️ Polls: ${polls.length} posted · answered $pollsAnswered',
                style: poppins(11.5, c: C.txm),
              ),
          ],
          const SizedBox(height: 18),
          Container(height: 1, color: C.bd),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Team ElderZha 💛',
                  style: poppins(12, w: FontWeight.w800, c: C.yellowDeep)),
              // TODO: replace with the real Play Store listing URL
              // once the app is published.
              Text('play.google.com/elderzha',
                  style: poppins(9.5, c: C.txl)),
            ],
          ),
        ],
      ),
    );
  }

  String _buildShareCaptionText(DateTime day, {
    required bool checkedIn,
    Map<String, dynamic>? checkIn,
  }) {
    final label = '${_monthShort(day)} ${day.day}, ${day.year}';
    final buffer = StringBuffer('*My day — $label*\n\n');

    if (checkedIn) {
      final summary = _buildFullDaySummary(checkIn);
      buffer.writeln(summary.isNotEmpty ? summary : 'Checked in for the day ✅');
      final notes = _field(checkIn, ['notes', 'note', 'description']);
      if (notes.isNotEmpty) {
        buffer.writeln('Notes: $notes');
      }
    } else {
      buffer.writeln('Did not check in this day 😴');
    }

    final activities = _activitiesOnDay(day);
    final polls = _pollsOnDay(day);
    if (activities.isNotEmpty) {
      final replied = activities.where((a) => a['status'] == 'completed').length;
      buffer.writeln('\n📅 Activities: ${activities.length} posted, replied to $replied');
    }
    if (polls.isNotEmpty) {
      final answered = polls.where((p) {
        final poll = p['poll'];
        return p['status'] == 'past' && poll is Map && poll['has_voted'] == true;
      }).length;
      buffer.writeln('🗳️ Polls: ${polls.length} posted, answered $answered');
    }

    buffer.write('\nShared from ElderZha 💛');
    return buffer.toString();
  }

  Future<void> _shareDayViaWhatsApp(DateTime day, {
    required bool checkedIn,
    Map<String, dynamic>? checkIn,
  }) async {
    // Load the off-screen share card with this day's data, then wait
    // for it to actually finish painting before capturing it — a
    // fixed delay isn't reliable across devices, so wait for two full
    // frames via the scheduler instead.
    setState(() {
      _shareCardDay = day;
      _shareCardCheckedIn = checkedIn;
      _shareCardCheckIn = checkIn;
    });

    Future<void> waitForFrame() {
      final completer = Completer<void>();
      WidgetsBinding.instance.addPostFrameCallback((_) => completer.complete());
      return completer.future;
    }

    await waitForFrame();
    await waitForFrame();
    if (!mounted) return;

    try {
      final renderObject = _shareCardKey.currentContext?.findRenderObject();
      if (renderObject == null) {
        throw Exception('Share card render object not found — context was null');
      }
      if (renderObject is! RenderRepaintBoundary) {
        throw Exception('Render object was ${renderObject.runtimeType}, not RenderRepaintBoundary');
      }
      final image = await renderObject.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw Exception('image.toByteData returned null');

      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/elderzha_day_${day.year}${day.month}${day.day}.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());

      await Share.shareXFiles(
        [XFile(file.path)],
        text: _buildShareCaptionText(day, checkedIn: checkedIn, checkIn: checkIn),
      );
    } catch (e, stack) {
      debugPrint('WhatsApp share card failed: $e\n$stack');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not share this card', style: poppins(12, c: C.white)),
          backgroundColor: C.ink,
        ));
      }
    }
  }

  Widget _whatsAppShareButton(DateTime day, {
    required bool checkedIn,
    Map<String, dynamic>? checkIn,
  }) {
    return GestureDetector(
      onTap: () => _shareDayViaWhatsApp(day, checkedIn: checkedIn, checkIn: checkIn),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFF25D366).withOpacity(.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.share_rounded, size: 15, color: Color(0xFF128C7E)),
          const SizedBox(width: 6),
          Text('Share via WhatsApp',
              style: poppins(11.5, w: FontWeight.w700, c: const Color(0xFF128C7E))),
        ]),
      ),
    );
  }

  Widget _activityPollStatusSection(DateTime day) {
    final activities = _activitiesOnDay(day);
    final polls = _pollsOnDay(day);
    if (activities.isEmpty && polls.isEmpty) return const SizedBox.shrink();

    final activitiesReplied =
        activities.where((a) => a['status'] == 'completed').length;
    final pollsAnswered = polls.where((p) {
      final poll = p['poll'];
      return p['status'] == 'past' && poll is Map && poll['has_voted'] == true;
    }).length;

    Widget row(String emoji, String label, int posted, int done) => Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: C.bg2,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Text(emoji, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 7),
                Text(label, style: poppins(12.5, w: FontWeight.w700, c: C.ink)),
              ]),
              RichText(
                text: TextSpan(children: [
                  TextSpan(
                      text: '$posted posted · replied to ',
                      style: poppins(11.5, c: C.txm)),
                  TextSpan(
                      text: '$done',
                      style: poppins(11.5, w: FontWeight.w800,
                          c: done > 0 ? C.green : C.red)),
                ]),
              ),
            ],
          ),
        );

    return Column(children: [
      if (activities.isNotEmpty)
        row('📅', 'Activities', activities.length, activitiesReplied),
      if (polls.isNotEmpty)
        row('🗳️', 'Polls', polls.length, pollsAnswered),
    ]);
  }

  String _field(Map<String, dynamic>? item, List<String> keys) {
    if (item == null) return '';
    for (final key in keys) {
      final value = item[key];
      if (value == null) continue;
      if (value is List) {
        final text = value
            .map((e) => e is Map
                ? (e['name'] ?? e['label'] ?? e['title'] ?? e['value'])
                : e)
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .join(', ');
        if (text.isNotEmpty) return text;
      } else if (value is Map) {
        final text =
            value['name'] ?? value['label'] ?? value['title'] ?? value['value'];
        if (text != null && text.toString().trim().isNotEmpty)
          return text.toString();
      } else if (value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return '';
  }

  DateTime _parseDate(dynamic raw) =>
      _tryParseDate(raw.toString()) ?? DateTime(1900);

  DateTime? _tryParseDate(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      return DateTime.parse(raw).toLocal();
    } catch (_) {
      final dateOnly = raw.split(' ').first.split('T').first;
      final parts = dateOnly.split('-');
      if (parts.length == 3) {
        final first = int.tryParse(parts[0]);
        final second = int.tryParse(parts[1]);
        final third = int.tryParse(parts[2]);
        if (first != null && second != null && third != null) {
          if (parts[0].length == 4) return DateTime(first, second, third);
          return DateTime(third, second, first);
        }
      }
    }
    return null;
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  bool _isToday(DateTime d) => _dateOnly(d) == _dateOnly(DateTime.now());

  bool _truthy(dynamic value) {
    if (value == true) return true;
    if (value is num) return value != 0;
    final text = value?.toString().toLowerCase().trim();
    return text == '1' || text == 'true' || text == 'yes' || text == 'active';
  }

  Widget _card({Widget? child, Color? borderColor, bool dashed = false}) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.white,
          borderRadius: BorderRadius.circular(20),
          border: dashed
              ? Border.all(color: C.bd2, style: BorderStyle.solid)
              : Border.all(color: borderColor ?? C.bd),
        ),
        child: child,
      );

  Widget _remindRow(
    IconData icon,
    Color bg,
    Color fg,
    String label,
    String sub,
    String tag,
    Color tagBg,
    Color tagFg,
  ) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: fg.withOpacity(0.3)),
              ),
              child: Icon(icon, size: 18, color: fg),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: poppins(13, w: FontWeight.w700, c: C.ink),
                  ),
                  Text(sub, style: poppins(11, c: C.txl)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tagBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tag,
                style: poppins(10, w: FontWeight.w700, c: tagFg),
              ),
            ),
          ],
        ),
      );

  Widget _p(String l, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          l,
          style: poppins(11, w: FontWeight.w700, c: fg),
        ),
      );
}

class _StaggeredEmojiRow extends StatefulWidget {
  const _StaggeredEmojiRow({required this.items});
  final List<MapEntry<String, String>> items;

  @override
  State<_StaggeredEmojiRow> createState() => _StaggeredEmojiRowState();
}

class _StaggeredEmojiRowState extends State<_StaggeredEmojiRow> {
  int _visibleCount = 0;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  Future<void> _reveal() async {
    for (var i = 0; i < widget.items.length; i++) {
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      setState(() => _visibleCount = i + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(widget.items.length, (i) {
        final visible = i < _visibleCount;
        final entry = widget.items[i];
        return AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: AnimatedScale(
            scale: visible ? 1 : 0.4,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: C.yellowLight,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(entry.key, style: const TextStyle(fontSize: 18)),
            ),
          ),
        );
      }),
    );
  }
}

class _PulsingEmoji extends StatefulWidget {
  const _PulsingEmoji({required this.emoji, required this.size});
  final String emoji;
  final double size;

  @override
  State<_PulsingEmoji> createState() => _PulsingEmojiState();
}

class _PulsingEmojiState extends State<_PulsingEmoji>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _scale = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Text(widget.emoji, style: TextStyle(fontSize: widget.size)),
    );
  }
}
