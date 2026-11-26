import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'background.dart';
import 'notifications.dart';
import 'screens/home.dart';
import 'store.dart';

final store = MailStore();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Notifier.init();
  await store.init();
  await initBackground();
  setUiActive(true); // UI owns syncing while visible
  // The service isolate may not be listening yet on a cold start; repeat once.
  Future.delayed(const Duration(seconds: 4), () {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) setUiActive(true);
  });
  runApp(ChangeNotifierProvider.value(value: store, child: const UniMailApp()));
}

class UniMailApp extends StatefulWidget {
  const UniMailApp({super.key});
  @override
  State<UniMailApp> createState() => _UniMailAppState();
}

class _UniMailAppState extends State<UniMailApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) async {
    if (s == AppLifecycleState.resumed) {
      setUiActive(true);
      await store.reload(); // mails the service fetched while we were away
      store.startRealtime();
    } else if (s == AppLifecycleState.paused || s == AppLifecycleState.detached) {
      store.stopRealtime();
      setUiActive(false); // hand over to the background service
    }
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF8AB4F8);
    final scheme = ColorScheme.dark(
      primary: accent,
      onPrimary: Colors.black,
      primaryContainer: const Color(0xFF1E2A3D),
      onPrimaryContainer: accent,
      surface: Colors.black,
      surfaceContainerHighest: const Color(0xFF1A1A1A),
      onSurface: const Color(0xFFE8EAED),
      outlineVariant: const Color(0xFF2A2A2A),
    );
    return MaterialApp(
      title: 'UniMail',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: Colors.black,
        dividerColor: const Color(0xFF2A2A2A),
        appBarTheme: const AppBarTheme(backgroundColor: Colors.black, elevation: 0),
        drawerTheme: const DrawerThemeData(backgroundColor: Color(0xFF0A0A0A)),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
            backgroundColor: Color(0xFF1E2A3D), foregroundColor: accent),
        inputDecorationTheme: const InputDecorationTheme(hintStyle: TextStyle(color: Colors.white38)),
      ),
      home: const HomeScreen(),
    );
  }
}
