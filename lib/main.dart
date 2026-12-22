import 'dart:async';

import 'widgets/shuttle_theme.dart';
import 'widgets/display_division.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'providers/auth_provider.dart';
import 'providers/reservation_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/ride_history_provider.dart';
import 'providers/brightness_provider.dart';
import 'providers/visualization_settings_provider.dart';
import 'screens/login/login_page.dart';
import 'screens/main/main_page.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
            create: (_) => BrightnessProvider()..initialize()),
        ChangeNotifierProxyProvider<AuthProvider, ReservationProvider>(
          create: (context) => ReservationProvider(
            Provider.of<AuthProvider>(context, listen: false),
          ),
          update: (context, auth, previous) => ReservationProvider(auth),
        ),
        ChangeNotifierProxyProvider<AuthProvider, RideHistoryProvider>(
          create: (context) => RideHistoryProvider(
            Provider.of<AuthProvider>(context, listen: false),
          ),
          update: (context, auth, previous) => RideHistoryProvider(auth),
        ),
        ChangeNotifierProvider(
          create: (_) => VisualizationSettingsProvider(),
        ),
      ],
      child: MyApp(),
    ),
  );

  // 添加全局错误处理
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint(details.toString());
  };
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // An automatic sign-out can happen atop any route, including dialogs or
    // a full-screen pass after LoginPage has replaced the original home.
    final expirations =
        context.select<AuthProvider, int>((auth) => auth.expirationCount);
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, child) {
        final lightTheme =
            shuttleTheme(themeProvider.selectedColor, Brightness.light);
        final darkTheme =
            shuttleTheme(themeProvider.selectedColor, Brightness.dark);
        return MaterialApp(
          key: ValueKey(expirations),
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          title: 'Marchkov Helper',
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: themeProvider.themeMode,
          home: const AuthWrapper(),
          builder: (context, child) {
            // Read the resolved app theme here, including manual mode changes
            // that disagree with the device's own appearance.
            final theme = Theme.of(context);
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: shuttleOverlay(theme),
              child: DisplayDivision(child: LifecycleWrapper(child: child!)),
            );
          },
        );
      },
    );
  }
}

class LifecycleWrapper extends StatefulWidget {
  final Widget child;

  const LifecycleWrapper({super.key, required this.child});

  @override
  LifecycleWrapperState createState() => LifecycleWrapperState();
}

class LifecycleWrapperState extends State<LifecycleWrapper>
    with WidgetsBindingObserver {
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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final brightnessProvider =
        Provider.of<BrightnessProvider>(context, listen: false);

    switch (state) {
      case AppLifecycleState.resumed:
        // 从后台恢复时，同步系统亮度
        brightnessProvider.syncWithSystemBrightness();
        final auth = context.read<AuthProvider>();
        if (auth.isLoggedIn) unawaited(auth.silentlyRefreshCookie());
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // 进入后台时暂时解除应用亮度覆盖，恢复系统控制
        brightnessProvider.suspendOverride();
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  // Window changes must not start another sign-in check or replace the tabs.
  late final _login = context.read<AuthProvider>().checkLoginState();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _login,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final isLoggedIn = snapshot.data ?? false;
        return isLoggedIn
            ? MainPage()
            : LoginPage(
                sessionFailure: context.read<AuthProvider>().expirationReason);
      },
    );
  }
}
