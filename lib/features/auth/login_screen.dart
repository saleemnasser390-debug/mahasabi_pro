import 'package:flutter/material.dart';
import '../../core/database/database_service.dart';
import '../../core/theme/app_theme.dart';
import '../dashboard/dashboard_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  String? _error;
  int _fails = 0;

  Future<void> _login() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    // تأخير تصاعدي بعد المحاولات الفاشلة
    if (_fails >= 3) await Future<void>.delayed(Duration(seconds: _fails - 2));
    final u = await DatabaseService.instance.verifyLogin(_user.text, _pass.text);
    if (!mounted) return;
    if (u == null) {
      setState(() {
        _fails++;
        _busy = false;
        _error = 'اسم المستخدم أو كلمة المرور غير صحيحة';
      });
      return;
    }
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.account_balance_wallet, size: 64, color: AppTheme.goldPrimary),
                const SizedBox(height: 12),
                const Text('محاسبي برو', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppTheme.goldPrimary)),
                const SizedBox(height: 28),
                TextField(controller: _user, decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixIcon: Icon(Icons.person))),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: true,
                  onSubmitted: (_) => _login(),
                  decoration: const InputDecoration(labelText: 'كلمة المرور', prefixIcon: Icon(Icons.lock)),
                ),
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.goldPrimary, foregroundColor: Colors.black),
                    onPressed: _busy ? null : _login,
                    child: Text(_busy ? 'جارٍ التحقق...' : 'دخول', style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
