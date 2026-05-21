import 'package:flutter_local_notifications/flutter_local_notifications.dart' as fln;
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final fln.FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      fln.FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    tz.initializeTimeZones();
    print("Initializing Notification Service...");
    try {
      final dynamic timeZoneResult = await FlutterTimezone.getLocalTimezone();
      // On older versions it returns String, on newer it returns TimezoneInfo
      final String timeZoneName = timeZoneResult is String 
          ? timeZoneResult 
          : timeZoneResult.identifier;
      print("Detected System Timezone: $timeZoneName");
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (e) {
      print("Failed to get system timezone: $e");
      print("Falling back to Asia/Kolkata");
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    
    print("Final Local Timezone set to: ${tz.local.name}");
    print("Current Time in this TZ: ${tz.TZDateTime.now(tz.local)}");

    const fln.AndroidInitializationSettings initializationSettingsAndroid =
        fln.AndroidInitializationSettings('@mipmap/ic_launcher');

    final fln.DarwinInitializationSettings initializationSettingsDarwin =
        fln.DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    final fln.InitializationSettings initializationSettings = fln.InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
      macOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (fln.NotificationResponse response) async {
        // Handle notification tap
      },
    );
    
    final fln.AndroidFlutterLocalNotificationsPlugin? androidImplementation =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            fln.AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
      await androidImplementation.requestExactAlarmsPermission();
      
      // Explicitly create channel for Android 8+ (Oreo and above)
      const fln.AndroidNotificationChannel channel = fln.AndroidNotificationChannel(
        'medicine_channel_id',
        'Medicine Reminders',
        description: 'Channel for medicine reminders',
        importance: fln.Importance.max,
        playSound: true,
      );
      await androidImplementation.createNotificationChannel(channel);
    }
  }

  // Shared Notification Details for consistency
  fln.NotificationDetails get _notificationDetails {
    const fln.AndroidNotificationDetails androidPlatformChannelSpecifics =
        fln.AndroidNotificationDetails(
      'medicine_channel_id',
      'Medicine Reminders',
      channelDescription: 'Channel for medicine reminders',
      importance: fln.Importance.max,
      priority: fln.Priority.high,
      showWhen: true,
      icon: '@mipmap/ic_launcher',
    );
    return const fln.NotificationDetails(android: androidPlatformChannelSpecifics);
  }

  Future<void> showNotification(String title, String body) async {
    await flutterLocalNotificationsPlugin.show(
      0,
      title,
      body,
      _notificationDetails,
    );
  }

  Future<void> scheduleNotification(
      int id, String title, String body, DateTime scheduledTime) async {
    await flutterLocalNotificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(scheduledTime, tz.local),
      _notificationDetails,
      androidScheduleMode: fln.AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: fln.DateTimeComponents.time, // Repeats daily at this time
    );
  }

  Future<void> scheduleWeeklyNotification({
    required int id,
    required String title,
    required String body,
    required int weekday, // 1=Mon ... 7=Sun
    required int hour,
    required int minute,
  }) async {
    final tz.TZDateTime scheduled = _nextInstanceOfWeekday(hour, minute, weekday);
    await flutterLocalNotificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      scheduled,
      _notificationDetails,
      androidScheduleMode: fln.AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: fln.DateTimeComponents.dayOfWeekAndTime,
    );
  }

  tz.TZDateTime _nextInstanceOfWeekday(int hour, int minute, int weekday) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    // advance to the requested weekday and future time
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    print("Scheduling notification:");
    print("  Now: $now");
    print("  Target Weekday: $weekday");
    print("  Target Time: $hour:$minute");
    print("  Scheduled For: $scheduled");
    return scheduled;
  }

  Future<void> cancelNotification(int id) async {
    await flutterLocalNotificationsPlugin.cancel(id);
  }
}
