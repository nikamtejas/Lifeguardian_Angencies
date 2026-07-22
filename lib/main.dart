// ignore_for_file: prefer_typing_uninitialized_variables
import 'package:agencies_app/view/screens/splash_screen.dart';
import 'package:agencies_app/view/screens/tabs.dart';
import 'package:agencies_app/view/screens/welcome_screen.dart';
import 'package:agencies_app/view/theme/custom_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // These three are independent, so run them concurrently instead of
  // sequentially awaiting each one.
  final orientationFuture = SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  final dotenvFuture = dotenv.load(fileName: ".env");
  final prefsFuture = SharedPreferences.getInstance();

  await Future.wait([orientationFuture, dotenvFuture]);
  _warmUpServer();
  SharedPreferences prefs = await prefsFuture;
  String? myToken = prefs.getString('token');

  runApp(
    ProviderScope(
      child: MyApp(
        token: myToken,
      ),
    ),
  );
}

/// Free-tier hosts (e.g. Render) spin the backend down after inactivity and
/// take 30-60s+ to wake back up on the next request. Firing this at app
/// launch (without awaiting it) lets that cold-start delay overlap with the
/// user navigating the splash/welcome screens instead of happening after
/// they hit Login.
void _warmUpServer() {
  final baseUrl = dotenv.env['BASE_URL'];
  if (baseUrl == null || baseUrl.isEmpty) return;
  http.get(Uri.parse(baseUrl)).timeout(
    const Duration(seconds: 90),
    onTimeout: () => http.Response('', 408),
  ).catchError((_) => http.Response('', 500));
}

Future initialization(BuildContext? context) async {
  await Future.delayed(
    const Duration(seconds: 3),
  );
}

class MyApp extends StatefulWidget {
  final String? token;

  const MyApp({super.key, this.token});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late Widget activeWidget;

  @override
  void initState() {
    super.initState();
    if (widget.token != null) {
      activeWidget = const SplashScreen();
      assignAppScreen();
    } else {
      activeWidget = const WelcomeScreen();
    }
  }

  Widget assignAppScreen() {
    // TabsBottom shows its own shimmer while it loads real data, so this
    // only needs to hold long enough for the splash's brand animation to
    // read, not pad out the actual loading time.
    Future.delayed(
      const Duration(milliseconds: 800),
      () {
        if (!mounted) return;
        activeWidget = TabsBottom(
          myToken: widget.token,
        );
        setState(() {});
      },
    );

    return activeWidget;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Angencies',
      theme: lightTheme,
      darkTheme: darkTheme,
      home: activeWidget,
    );
  }
}
