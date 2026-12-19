import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/home/presentation/home_shell.dart';
import '../features/setup/presentation/setup_screen.dart';

class AaShatApp extends StatefulWidget {
  const AaShatApp({super.key});

  @override
  State<AaShatApp> createState() => _AaShatAppState();
}

class _AaShatAppState extends State<AaShatApp> {
  bool _initialized = false;
  Object? _initializationError;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (!SupabaseConfig.isConfigured) {
      if (mounted) setState(() => _initialized = true);
      return;
    }

    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
    } catch (error) {
      _initializationError = error;
    }

    if (mounted) setState(() => _initialized = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const MaterialApp(
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    if (!SupabaseConfig.isConfigured) {
      return const SetupApp();
    }

    if (_initializationError != null) {
      return SetupApp(error: _initializationError.toString());
    }

    return MaterialApp(
      title: 'AA.shat',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeMode: ThemeMode.light,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      home: StreamBuilder<User?>(
        initialData: Supabase.instance.client.auth.currentUser,
        stream: Supabase.instance.client.auth.onAuthStateChange.map(
          (event) => event.session?.user,
        ),
        builder: (context, snapshot) {
          return snapshot.data == null
              ? const LoginScreen()
              : const HomeShell();
        },
      ),
    );
  }

  static ThemeData get _lightTheme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B8F6A),
      brightness: Brightness.light,
    ),
  );

  static ThemeData get _darkTheme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B8F6A),
      brightness: Brightness.dark,
    ),
  );
}
