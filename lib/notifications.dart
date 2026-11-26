import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static int _id = 0;

  static Future<void> init() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  static Future<void> show(String title, String subject, String body) async {
    try {
      await _plugin.show(
        id: _id++,
        title: title,
        body: subject.isEmpty ? body : '$subject\n$body',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('mail', 'New mail',
              importance: Importance.high, priority: Priority.high),
        ),
      );
    } catch (_) {}
  }
}
