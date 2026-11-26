import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'notifications.dart';
import 'store.dart';

const _fgChannel = 'unimail_sync';

/// Starts an Android foreground service that keeps IMAP IDLE / Resend polling
/// alive while the app is closed, and posts a notification for each new mail.
Future<void> initBackground() async {
  await FlutterLocalNotificationsPlugin()
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(const AndroidNotificationChannel(
          _fgChannel, 'Background sync',
          description: 'Keeps UniMail connected so new mail arrives instantly',
          importance: Importance.min));

  final service = FlutterBackgroundService();
  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      autoStart: true,
      autoStartOnBoot: true,
      isForegroundMode: true,
      notificationChannelId: _fgChannel,
      initialNotificationTitle: 'UniMail',
      initialNotificationContent: 'Listening for new mail',
      foregroundServiceTypes: [AndroidForegroundType.dataSync],
    ),
    iosConfiguration: IosConfiguration(),
  );
  await service.startService();
}

/// Runs in its own isolate. Only syncs while the UI is in the background.
@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  WidgetsFlutterBinding.ensureInitialized();
  await Notifier.init();
  final store = MailStore();
  await store.init(realtime: false);

  service.on('pause').listen((_) => store.stopRealtime()); // UI is visible
  service.on('resume').listen((_) async {
    await store.reload(); // pick up whatever the UI changed
    store.startRealtime();
  });
  service.on('stop').listen((_) => service.stopSelf());

  store.startRealtime(); // default: app closed -> we own syncing
}

void setUiActive(bool active) =>
    FlutterBackgroundService().invoke(active ? 'pause' : 'resume');
