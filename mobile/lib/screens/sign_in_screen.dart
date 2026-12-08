import 'package:flutter/material.dart';

import '../auth_service.dart';
import '../widgets/slide.dart';

/// Two slides: enter email, then the code that arrives by email. No password to remember.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.onDone, required this.onSkip});
  final Future<void> Function() onDone;
  final VoidCallback onSkip;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _pages = PageController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  int _page = 0;

  bool get _emailOk => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());
  bool get _codeOk => RegExp(r'^\d{6,10}$').hasMatch(_code.text.trim());

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } catch (e) {
      setState(() => _error = _friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(Object e) {
    final s = '$e'.toLowerCase();
    if (s.contains('rate') || s.contains('429')) return 'Too many codes asked for. Please wait a few minutes and try again.';
    if (s.contains('expired') || s.contains('invalid') || s.contains('otp')) return 'That code did not work. Check it, or ask for a new one.';
    if (s.contains('socket') || s.contains('network') || s.contains('host')) return 'No internet connection. Please check and try again.';
    return 'Something went wrong. Please try again.';
  }

  Future<void> _send() => _run(() async {
        await AuthService.sendCode(_email.text);
        _code.clear();
        setState(() => _page = 1);
        await _pages.animateToPage(1, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  Future<void> _verify() => _run(() async {
        await AuthService.verifyCode(_email.text, _code.text);
        await widget.onDone();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 12),
          StepDots(count: 2, index: _page),
          Expanded(
            child: PageView(
              controller: _pages,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                Slide(
                  image: ClipOval(child: Image.asset('assets/logo.png', width: 120, height: 120)),
                  title: 'Welcome to AyurvedaMitra',
                  subtitle: 'Your friendly guide to balanced Indian meals, the Ayurvedic way.\n\n'
                      'Sign in with your email so your profile and meal history are kept safe, even if you change phones.',
                  nextLabel: _busy ? 'Sending...' : 'Email me a sign-in link',
                  onNext: _busy || !_emailOk ? null : _send,
                  secondary: TextButton(onPressed: widget.onSkip, child: const Text('Use without an account')),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      style: const TextStyle(fontSize: 18),
                      decoration: const InputDecoration(
                          labelText: 'Your email', prefixIcon: Icon(Icons.email_outlined), border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (_error != null) _errorText(),
                  ]),
                ),
                Slide(
                  emoji: '📬',
                  title: 'Check your email',
                  subtitle: 'We sent an email to ${_email.text.trim()}.\n\n'
                      'Open it on this phone and tap "Log In" — the app opens and signs you in.\n\n'
                      'If the email shows a number code instead, type it below.',
                  nextLabel: _busy ? 'Checking...' : 'Sign in',
                  onNext: _busy || !_codeOk ? null : _verify,
                  secondary: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () {
                              setState(() => _page = 0);
                              _pages.animateToPage(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                            },
                      child: const Text('Change email'),
                    ),
                    TextButton(onPressed: _busy ? null : _send, child: const Text('Send again')),
                  ]),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    TextField(
                      controller: _code,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 10,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      style: const TextStyle(fontSize: 30, letterSpacing: 8, fontWeight: FontWeight.bold),
                      decoration: const InputDecoration(hintText: '••••••', counterText: '', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (_error != null) _errorText(),
                  ]),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _errorText() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontSize: 15)),
      );
}
