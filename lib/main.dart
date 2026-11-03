import 'services/services.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;

import 'firebase_options.dart';
import 'navigation_key.dart';
import 'network/connectivity_wrapper.dart';
import 'providers/auth_provider.dart';
import 'services/api_client.dart';
import 'services/notification_service.dart';
import 'services/plan_state.dart';
import 'theme/app_theme.dart';
import 'utils/app_routes.dart';
import 'widgets/main_scaffold.dart';
import 'widgets/plan_lapsed_overlay.dart';

// ── Screens ───────────────────────────────────────────────────────────────────
import 'screens/onboarding/splash_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/otp_screen.dart';
import 'screens/auth/setup_profile_screen.dart';
import 'screens/auth/payment_screen.dart';
import 'screens/auth/benefits_showcase_screen.dart';
import 'screens/auth/payment_success_screen.dart';
import 'screens/alarms/alarm_setup_screen.dart';
import 'screens/alarms/alarms_screen.dart';
import 'screens/home/check_in_screen.dart';
import 'screens/reminders/reminder_screen.dart';
import 'screens/profile/notifications_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/profile/edit_profile_screen.dart';
import 'screens/profile/subscription_screen.dart';
import 'screens/auth/subscription_gate_screen.dart';
import 'screens/auth/autopay_setup_screen.dart';
import 'screens/profile/autopay_settings_screen.dart';
import 'screens/profile/settings_screen.dart';
import 'screens/profile/family_members_screen.dart';
import 'screens/profile/family_tree_screen.dart';
import 'screens/profile/add_member_screen.dart';
import 'screens/profile/polls_screen.dart';
import 'screens/offers/offers_screen.dart';
import 'screens/community/community_screen.dart';
import 'screens/community/activity_detail_screen.dart';
import 'screens/offers/offer_details_screen.dart';
import 'screens/policy/privacy_policy_screen.dart';
import 'screens/policy/terms_screen.dart';
import 'screens/profile/support_screen.dart';
import 'screens/profile/refer_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  FCM + local notifications globals
// ─────────────────────────────────────────────────────────────────────────────
final FlutterLocalNotificationsPlugin _localNotifs =
    FlutterLocalNotificationsPlugin();Timer? _notificationHistoryTimer;
bool _notificationHistoryLoading = false;

const AndroidNotificationChannel _channel = AndroidNotificationChannel(
  'high_importance_channel',
  'High Importance Notifications',
  description: 'ElderZha important notifications',
  importance: Importance.max,
);

// ─────────────────────────────────────────────────────────────────────────────
//  Background FCM handler (top-level, vm:entry-point required)
// ─────────────────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _bgHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (message.notification == null) {
    await _ensureLocalNotificationsReady();
    await _showRemoteMessageNotification(message);
  } else {
    // Android shows this one itself, so nothing below ever ran for it and it
    // never reached the Notifications screen unless the user tapped it.
    // Save it here so every push appears in the list.
    try {
      final n = message.notification!;
      await _rememberNotification({
        ...message.data,
        if (n.title != null) 'title': n.title,
        if (n.body != null) 'body': n.body,
      });
    } catch (_) {}
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  MAIN
// ─────────────────────────────────────────────────────────────────────────────
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Portrait only ──
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // ── Firebase ──
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onBackgroundMessage(_bgHandler);

  // ── Timezone ──
  tz.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

  await _ensureLocalNotificationsReady(onTap: _onNotifTap);

  if (Platform.isAndroid) {
    await _localNotifs
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  // ── FCM setup ──
  await _setupFCM();
  _startNotificationHistoryPolling();

  runApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider()..checkAuth(),
      child: const ElderZhaApp(),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
//  FCM SETUP
// ─────────────────────────────────────────────────────────────────────────────
Future<void> _setupFCM() async {
  final messaging = FirebaseMessaging.instance;

  await messaging.requestPermission(alert: true, badge: true, sound: true);

  final token = await messaging.getToken();
  debugPrint('FCM Token: $token');
  await _syncFCMToken(token);

  messaging.onTokenRefresh.listen(_syncFCMToken);

  FirebaseMessaging.onMessage.listen(_showRemoteMessageNotification);

  // Background tap
  FirebaseMessaging.onMessageOpenedApp.listen(_handleNotifData);

  // Terminated state tap
  final initial = await FirebaseMessaging.instance.getInitialMessage();
  if (initial != null) {
    _handleNotifData(initial, delayed: true);
  }
}

Future<void> _syncFCMToken(String? token) async {
  if (token == null || token.isEmpty) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('fcm_device_token', token);

  final authToken = prefs.getString('auth_token') ?? '';
  if (authToken.isEmpty) return;

  // POST /user/device-token
  try {
    final res = await ApiClient().safePost(
      '/user/device-token',
      data: {'fcm_token': token},
    );
    debugPrint('FCM token synced to server');
    debugPrint('FCM token sync response: $res');
  } catch (e) {
    debugPrint('FCM token sync error: $e');
  }
}

// Simplified — using Dio from api_client
Future<void> _handleNotifData(RemoteMessage msg, {bool delayed = false}) async {
  if (delayed) await Future.delayed(const Duration(seconds: 3));
  final data = {
    ...msg.data,
    if (msg.notification?.title != null) 'title': msg.notification!.title,
    if (msg.notification?.body != null) 'body': msg.notification!.body,
  };
  debugPrint('Notification data: $data');
  if (!_isUsableNotification(data)) return;
  await _rememberNotification(data);
  _openNotificationTarget(data);
}

Future<void> _onNotifTap(NotificationResponse res) async {
  debugPrint('Notification tapped: ${res.payload}');
  if (res.payload == null || res.payload!.trim().isEmpty) return;
  try {
    final decoded = jsonDecode(res.payload!);
    if (decoded is Map) {
      final data = Map<String, dynamic>.from(decoded);
      if (_isUsableNotification(data)) _openNotificationTarget(data);
    }
  } catch (e) {
    debugPrint('Notification payload decode error: $e');
  }
}

/// Shows a notification on this phone right away (used for in-app
/// confirmations such as "Fall detection is ON").
Future<void> showLocalNotice(String title, String body) async {
  try {
    await _ensureLocalNotificationsReady();
    await _localNotifs.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@drawable/ic_notification',
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  } catch (_) {}
}

Future<void> _ensureLocalNotificationsReady({
  void Function(NotificationResponse)? onTap,
}) async {
  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  );
  await _localNotifs.initialize(
    initSettings,
    onDidReceiveNotificationResponse: onTap,
  );
  await _localNotifs
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(_channel);
}

Future<void> _showRemoteMessageNotification(RemoteMessage msg) async {
  final notif = msg.notification;
  final data = msg.data;
  final title = _firstText([
        notif?.title,
        data['title'],
        data['notification_title'],
        data['heading'],
        data['type'],
      ]) ??
      'ElderZha';
  final body = _firstText([
        notif?.body,
        data['body'],
        data['message'],
        data['notification'],
        data['description'],
      ]) ??
      'You have a new update';
  final payload = {
    ...data,
    'title': title,
    'body': body,
    'created_at': DateTime.now().toIso8601String(),
  };
  if (!_isUsableNotification(payload)) return;
  await _rememberNotification(payload);

  // Rich image — FCM's native notification.image field, previously
  // completely ignored here since the OS never gets a chance to
  // auto-display it (this function manually builds every
  // notification via flutter_local_notifications for both
  // foreground and background messages). Falls back to a plain
  // data['image'] key too, in case a caller ever sends it that way
  // instead of through the native notification field.
  final imageUrl = _firstText([notif?.android?.imageUrl, data['image']]);
  AndroidBitmap<Object>? bigPicture;
  if (imageUrl != null && imageUrl.isNotEmpty) {
    try {
      final response = await http.get(Uri.parse(imageUrl)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/notif_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await file.writeAsBytes(response.bodyBytes);
        bigPicture = FilePathAndroidBitmap(file.path);
      }
    } catch (_) {
      // Image failed to download — notification still shows fine
      // without it, just as text-only, rather than failing entirely.
    }
  }

  await _localNotifs.show(
    (msg.messageId ?? '$title-$body-${data.hashCode}').hashCode,
    _cleanNotificationText(title),
    _cleanNotificationText(body),
    NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        channelDescription: _channel.description,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/ic_notification',
        largeIcon: bigPicture,
        styleInformation: bigPicture != null
            ? BigPictureStyleInformation(
                bigPicture,
                contentTitle: _cleanNotificationText(title),
                summaryText: _cleanNotificationText(body),
              )
            : null,
      ),
      iOS: const DarwinNotificationDetails(),
    ),
    payload: jsonEncode(payload),
  );
}

void _openNotificationTarget(Map<String, dynamic> data) {
  final nav = appNavigatorKey.currentState;
  if (nav == null) {
    Future.delayed(
      const Duration(milliseconds: 600),
      () => _openNotificationTarget(data),
    );
    return;
  }
  SharedPreferences.getInstance().then((prefs) {
    final token = prefs.getString('auth_token') ?? '';
    if (token.isEmpty) return; // Not logged in — ignore

    // Deep link: route to specific screen based on notification type.
    // The actual backend sender (SendScheduledNotifications.php) sends
    // this discriminator under the key 'screen' — data['type'] and
    // data['module_type'] don't exist in the real payload at all,
    // which is why every notification was silently falling through
    // to the generic notification list regardless of its real type.
    final type = (data['screen'] ?? data['type'] ?? data['module_type'] ?? '')
        .toString()
        .toLowerCase();

    switch (type) {
      case 'poll':
      case 'pools':
        // Open Spike tab → Polls (tab index 2)
        nav.pushNamed(AppRoutes.community, arguments: {'initialTab': 2});
        break;
      case 'activity':
        // Open Spike tab → Activities (tab index 3)
        nav.pushNamed(AppRoutes.community, arguments: {'initialTab': 3});
        break;
      case 'feed':
      case 'admin_post':
        // Open Spike tab → Feed (tab index 1)
        nav.pushNamed(AppRoutes.community, arguments: {'initialTab': 1});
        break;
      case 'offer':
      case 'coupon':
        nav.pushNamed(AppRoutes.offers);
        break;
      case 'checkin_reminder':
        // Confirmed sent by SendCheckinReminders.php (the daily 8pm
        // reminder) but had no case here at all — was silently
        // falling through to the generic notification list.
        nav.pushNamed(AppRoutes.checkIn);
        break;
      default:
        // Fallback → notifications list
        nav.pushNamed(
          AppRoutes.notifications,
          arguments: {'notification': data, 'fromPush': true},
        );
    }
  });
}

void _startNotificationHistoryPolling() {
  _pollNotificationHistory(showNew: false);
  _notificationHistoryTimer ??= Timer.periodic(
    const Duration(minutes: 5), // was 45s — reduced to save battery
    (_) => _pollNotificationHistory(),
  );
}

Future<void> _pollNotificationHistory({bool showNew = true}) async {
  if (_notificationHistoryLoading) return;
  _notificationHistoryLoading = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    final authToken = prefs.getString('auth_token') ?? '';
    if (authToken.isEmpty) return;

    final res = await NotificationService().getNotifications();
    final notifications =
        _extractNotificationItems(res).where(_isUsableNotification).toList();
    if (notifications.isEmpty) return;

    final seen = prefs.getStringList('seen_notification_ids')?.toSet() ?? {};
    final ids = notifications.map(_notificationId).whereType<String>().toSet();

    if (seen.isEmpty || !showNew) {
      await prefs.setStringList('seen_notification_ids', ids.toList());
      return;
    }

    final newItems = notifications
        .where((n) {
          final id = _notificationId(n);
          return id != null && !seen.contains(id);
        })
        .take(3)
        .toList();

    for (final n in newItems.reversed) {
      await _rememberNotification(n);
    }
    await prefs.setStringList(
      'seen_notification_ids',
      {...seen, ...ids}.take(100).toList(),
    );
  } catch (e) {
    debugPrint('Notification history poll error: $e');
  } finally {
    _notificationHistoryLoading = false;
  }
}

Future<void> _showHistoryNotification(Map<String, dynamic> n) async {
  if (!_isUsableNotification(n)) return;
  final title = _firstText([
        n['title'],
        n['type'],
        n['category'],
      ]) ??
      'ElderZha';
  final body = _firstText([
        n['message'],
        n['body'],
        n['notification'],
        n['description'],
      ]) ??
      'You have a new update';
  final payload = {
    ...n,
    'title': title,
    'body': body,
    'created_at': n['created_at'] ?? DateTime.now().toIso8601String(),
  };
  await _rememberNotification(payload);
  await _localNotifs.show(
    (_notificationId(n) ?? '$title-$body').hashCode,
    _cleanNotificationText(title),
    _cleanNotificationText(body),
    NotificationDetails(
      android: AndroidNotificationDetails(
        _channel.id,
        _channel.name,
        channelDescription: _channel.description,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@drawable/ic_notification',
      ),
      iOS: const DarwinNotificationDetails(),
    ),
    payload: jsonEncode(payload),
  );
}

Future<void> _rememberNotification(Map<String, dynamic> n) async {
  if (!_isUsableNotification(n)) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload(); // the background and main isolates each cache prefs
  final existing = prefs.getStringList('local_notification_history') ?? [];
  final id = _notificationId(n) ??
      '${DateTime.now().millisecondsSinceEpoch}|${n['title'] ?? ''}';
  final normalized = {
    ...n,
    'id': id,
    'created_at': n['created_at'] ?? DateTime.now().toIso8601String(),
  };
  final encoded = jsonEncode(normalized);
  final filtered = existing.where((raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is! Map || decoded['id'] != id;
    } catch (_) {
      return false;
    }
  }).toList();
  await prefs.setStringList(
    'local_notification_history',
    [encoded, ...filtered].take(100).toList(),
  );
  final seen = prefs.getStringList('seen_notification_ids')?.toSet() ?? {};
  await prefs.setStringList(
    'seen_notification_ids',
    {...seen, id}.take(150).toList(),
  );
}

List<Map<String, dynamic>> _extractNotificationItems(
    Map<String, dynamic>? res) {
  if (res == null) return [];
  final out = <Map<String, dynamic>>[];
  _collectNotificationItems(res, out);
  return out;
}

void _collectNotificationItems(
  dynamic value,
  List<Map<String, dynamic>> out, {
  String? groupDate,
}) {
  if (value is List) {
    for (final item in value) {
      _collectNotificationItems(item, out, groupDate: groupDate);
    }
    return;
  }
  if (value is! Map) return;

  final map = Map<String, dynamic>.from(value);
  final nextGroup = (map['date'] ?? map['group_date'])?.toString();
  if (!_isNotificationApiEnvelope(map) && _looksLikeNotificationItem(map)) {
    out.add({
      ...map,
      if (groupDate != null && map['group_date'] == null)
        'group_date': groupDate,
    });
    return;
  }

  for (final key in [
    'data',
    'notifications',
    'notification',
    'notification_history',
    'histories',
    'items',
    'list',
    'history',
    'today',
    'yesterday',
    'earlier',
    'unread',
    'read',
  ]) {
    final child = map[key];
    if (child != null) {
      _collectNotificationItems(child, out, groupDate: nextGroup ?? groupDate);
    }
  }
}

bool _isNotificationApiEnvelope(Map map) {
  final hasListChild = [
    'data',
    'notifications',
    'notification_history',
    'histories',
    'items',
    'list',
    'history',
    'today',
    'yesterday',
    'earlier',
    'unread',
    'read',
  ].any((key) => map[key] is List || map[key] is Map);
  final hasStatusMessage = map.containsKey('status') &&
      (map.containsKey('message') || map.containsKey('msg'));
  return hasListChild && hasStatusMessage;
}

bool _looksLikeNotificationItem(Map map) {
  if (!_isUsableNotification(Map<String, dynamic>.from(map))) return false;
  const keys = [
    'title',
    'message',
    'body',
    'notification',
    'description',
    'module_type',
    'notification_type',
    'type',
    'category',
    'timeline',
    'created_at',
  ];
  return keys.any((key) {
    final value = map[key];
    return value != null && value.toString().trim().isNotEmpty;
  });
}

String? _notificationId(Map<String, dynamic> n) {
  final moduleType = _firstText([
    n['module_type'],
    n['notification_type'],
    n['type'],
    n['category'],
    n['data'] is Map ? n['data']['module_type'] : null,
  ]);
  final moduleId = _firstText([
    n['module_id'],
    n['feed_id'],
    n['post_id'],
    n['poll_id'],
    n['activity_id'],
    n['offer_id'],
    n['coupon_id'],
    n['data'] is Map ? n['data']['module_id'] : null,
  ]);
  if (moduleType != null && moduleId != null) {
    return '${moduleType.toLowerCase()}|$moduleId';
  }
  final id = _firstText([
    n['id'],
    n['notification_id'],
    n['created_at'],
    n['timeline'],
  ]);
  final body = _firstText([n['message'], n['body'], n['title']]);
  if (id == null && body == null) return null;
  return '${id ?? ''}|${body ?? ''}';
}

bool _isUsableNotification(Map<String, dynamic> n) {
  final title = _firstText([n['title'], n['notification_title'], n['heading']]);
  final body = _firstText([
    n['body'],
    n['message'],
    n['notification'],
    n['description'],
    n['response'],
  ]);
  final combined = '${title ?? ''} ${body ?? ''}'.toLowerCase();
  if (combined.trim().isEmpty) return true;
  return !combined.contains('server error') &&
      !combined.contains('client error') &&
      !combined.contains('exception') &&
      !combined.contains('invalid_grant') &&
      !combined.contains('firebase token missing') &&
      !combined.contains('notification history fetched successfully') &&
      !combined.contains('fetched successfully') &&
      !combined.contains('network error');
}

String? _firstText(List values) {
  for (final value in values) {
    if (value == null) continue;
    final text = value.toString().trim();
    if (text.isNotEmpty && text.toLowerCase() != 'null') return text;
  }
  return null;
}

String _cleanNotificationText(String value) {
  return value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

// ─────────────────────────────────────────────────────────────────────────────
//  APP
// ─────────────────────────────────────────────────────────────────────────────
class ElderZhaApp extends StatefulWidget {
  const ElderZhaApp({super.key});
  @override
  State<ElderZhaApp> createState() => _ElderZhaAppState();
}

class _ElderZhaAppState extends State<ElderZhaApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _onResume);
    // Native fall-detection SOS reads the auth token from a native-only
    // cache (Flutter's own storage isn't readable by native code on this
    // shared_preferences plugin version). Sync it on every app start so
    // already-logged-in users get it without needing to log out/in.
    ApiClient().syncCurrentTokenToNative();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _onResume() async {
    // Coming back to the app (from the background, a UPI app, the photo
    // picker, a permission dialog...) never moves the user to another
    // screen. It only refreshes whether the plan is active: if the server
    // clearly says it is not, the blurred "Renew" prompt appears over the
    // current screen and alarms pause; if the answer is unclear, nothing
    // changes. (The old code threw people onto a payment screen here.)
    await PlanState.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'ElderZha',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      initialRoute: AppRoutes.splash,
      navigatorObservers: [PlanRouteObserver()],
      builder: (context, child) => ConnectivityWrapper(
          child: PlanLapsedHost(child: child ?? const SizedBox())),
      routes: {
        AppRoutes.splash: (_) => const SplashScreen(),
        AppRoutes.onboarding: (_) => const OnboardingScreen(),
        AppRoutes.register: (_) => const RegisterScreen(),
        AppRoutes.otp: (_) => const OtpScreen(),
        AppRoutes.setupProfile: (_) => const SetupProfileScreen(),
        AppRoutes.alarmSetup: (_) => const AlarmSetupScreen(),
        AppRoutes.benefitsShowcase: (_) => const BenefitsShowcaseScreen(),
        AppRoutes.payment: (_) => const PaymentScreen(),
        AppRoutes.paymentSuccess: (_) => const PaymentSuccessScreen(),
        AppRoutes.reminder: (_) => const ReminderScreen(),
        AppRoutes.home: (ctx) {
          final args = ModalRoute.of(ctx)?.settings.arguments;
          final map = args is Map ? Map<String, dynamic>.from(args) : const {};
          return MainScaffold(
            initialIndex: int.tryParse((map['tab'] ?? 0).toString()) ?? 0,
            communityInitialTab:
                int.tryParse((map['communityTab'] ?? 0).toString()) ?? 0,
          );
        },
        AppRoutes.checkIn: (_) => const CheckInScreen(),
        AppRoutes.notifications: (_) => const NotificationsScreen(),
        AppRoutes.profile: (_) => const ProfileScreen(),
        AppRoutes.alarms: (_) => const AlarmsScreen(),
        AppRoutes.subscription: (_) => const SubscriptionScreen(),
        AppRoutes.autopaySettings: (_) => const AutoPaySettingsScreen(),
        AppRoutes.settings: (_) => const SettingsScreen(),
        AppRoutes.familyMembers: (_) => const FamilyMembersScreen(),
        AppRoutes.familyTree: (_) => const FamilyTreeScreen(),
        AppRoutes.addMember: (_) => const AddMemberScreen(),
        AppRoutes.editProfile: (_) => const EditProfileScreen(),
        AppRoutes.polls: (_) => const PollsScreen(),
        AppRoutes.refer: (_) => const ReferScreen(),
        AppRoutes.offers: (_) => const OffersScreen(),
        AppRoutes.community: (ctx) {
          final args = ModalRoute.of(ctx)?.settings.arguments;
          final map = args is Map ? Map<String, dynamic>.from(args) : const {};
          return CommunityScreen(
            initialTab: int.tryParse(
                    (map['communityTab'] ?? map['tab'] ?? 0).toString()) ??
                0,
          );
        },
        AppRoutes.subscriptionGate: (_) => const SubscriptionGateScreen(),
        AppRoutes.autopaySetup: (_) => const AutoPaySetupScreen(),
        AppRoutes.coupons: (_) => const SubscriptionGateScreen(), // coupon entry
        '/activity-detail': (_) => const ActivityDetailScreen(),
        '/offer-detail': (ctx) {
          final id = ModalRoute.of(ctx)!.settings.arguments as int;
          return OfferDetailsScreen(offerId: id);
        },
        '/privacy-policy': (_) => const PrivacyPolicyScreen(),
        '/terms': (_) => const TermsScreen(),
        '/support': (_) => const SupportScreen(),
      },
    );
  }
}
