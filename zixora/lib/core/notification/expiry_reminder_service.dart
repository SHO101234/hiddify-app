import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hiddify/features/profile/model/profile_entity.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Zixora: reminds the user on the day a subscription expires.
///
/// The app already knows each subscription's end date ([SubInfo.expire]); this
/// service keeps one scheduled local notification per subscription, firing at
/// 09:00 local time on the expiry day. It is driven by the profiles stream
/// ([ProfilesNotifier.build]): every emission re-syncs, so adding, refreshing
/// or deleting a subscription updates or cancels its reminder by itself.
/// Scheduled notifications survive reboots; the stored id list lets a later
/// sync cancel reminders for subscriptions that are gone.
///
/// Note: on some phones (e.g. Xiaomi/Redmi) the system may hold back a
/// scheduled notification while the app is closed unless the app is allowed
/// to run in the background.
class ExpiryReminderService {
  ExpiryReminderService._();

  static final instance = ExpiryReminderService._();

  static const _prefsKey = 'zixora_expiry_reminder_profile_ids';
  static const _channelId = 'zixora_expiry';
  static const _channelName = 'Subscription expiry';
  static const _channelDescription = 'Reminds you on the day a VPN subscription expires';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _inited = false;

  Future<void> _ensureInit() async {
    if (_inited) return;
    tz.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_launcher')),
    );
    _inited = true;
  }

  /// A stable id per profile (Dart's String.hashCode is not stable across runs).
  int _notificationId(String profileId) {
    var hash = 0x811c9dc5;
    for (final unit in profileId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return (hash % 0x7fffffff) + 1;
  }

  /// 09:00 local on the expiry day; if that already passed, the expiry moment
  /// itself when still ahead. Null when the subscription already expired.
  DateTime? _fireTime(DateTime expire) {
    final local = expire.toLocal();
    final now = DateTime.now();
    final morning = DateTime(local.year, local.month, local.day, 9);
    if (morning.isAfter(now)) return morning;
    if (local.isAfter(now)) return local;
    return null;
  }

  Future<void> syncAll(List<ProfileEntity> profiles) async {
    try {
      await _ensureInit();
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      final prefs = await SharedPreferences.getInstance();
      final previous = prefs.getStringList(_prefsKey) ?? const [];
      final wanted = <String, DateTime>{};
      for (final profile in profiles.whereType<RemoteProfileEntity>()) {
        final expire = profile.subInfo?.expire;
        if (expire == null) continue;
        final fire = _fireTime(expire);
        if (fire == null) continue;
        wanted[profile.id] = fire;
      }
      for (final id in previous) {
        if (!wanted.containsKey(id)) {
          await _plugin.cancel(id: _notificationId(id));
        }
      }
      for (final entry in wanted.entries) {
        await _plugin.zonedSchedule(
          id: _notificationId(entry.key),
          title: 'Zixora Premium',
          body:
              'မင်္ဂလာပါခင်ဗျာ၊ ဝယ်ယူထားတဲ့ VPN လေးက ဒီနေ့ Expire ဖြစ်တော့မယ်ဆိုတာ သတိပေးတာပါခင်ဗျာ။ သက်တမ်းထပ်တိုးဖြစ်တယ်ဆို ငွေလေး လွှဲထားလို့ရပါတယ်ခင်ဗျ။',
          scheduledDate: tz.TZDateTime.from(entry.value.toUtc(), tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDescription,
              importance: Importance.max,
              priority: Priority.high,
              icon: 'ic_stat_logo',
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      await prefs.setStringList(_prefsKey, wanted.keys.toList());
    } catch (e) {
      debugPrint('expiry reminder sync failed: $e');
    }
  }
}
