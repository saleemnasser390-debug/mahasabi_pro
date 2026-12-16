import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/database/database_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/format.dart';
import 'features/auth/login_screen.dart';
import 'features/dashboard/dashboard_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MahsabiProApp());
}

class MahsabiProApp extends StatelessWidget {
  const MahsabiProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'محاسبي برو',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const _StartupGate(),
    );
  }
}

/// يقرأ الإعدادات عند الإقلاع: يضبط العملة ويقرر عرض شاشة الدخول أو لوحة التحكم.
class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  late final Future<bool> _needsLogin = _init();

  Future<bool> _init() async {
    final s = await DatabaseService.instance.getStoreSettings();
    Fmt.currency = s.currency;
    return s.requireLogin;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _needsLogin,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر فتح قاعدة البيانات\n${snap.error}', textAlign: TextAlign.center))));
        }
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppTheme.goldPrimary)));
        }
        return snap.data! ? const LoginScreen() : const DashboardScreen();
      },
    );
  }
}
