import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../prefs.dart';
import '../seasons.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool signup = Prefs.name != null && !Prefs.haveAccount;
  bool busy = false;
  String? error;
  final name = TextEditingController(text: Prefs.name ?? '');
  final email = TextEditingController();
  final pass = TextEditingController();

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final auth = FirebaseAuth.instance;
    try {
      if (signup) {
        if (name.text.trim().isEmpty) throw 'Enter your name';
        await auth.createUserWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
        await GameService.ensureUser(name.text.trim());
        await GameService.setName(name.text.trim());
      } else {
        await auth.signInWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
      }
    } on FirebaseAuthException catch (e) {
      error = switch (e.code) {
        'invalid-email' => 'That email is not valid',
        'weak-password' => 'Password must be at least 6 characters',
        'email-already-in-use' => 'This email is already registered. Please log in',
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Wrong email or password',
        _ => e.message ?? e.code,
      };
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> forgot() async {
    if (email.text.trim().isEmpty) {
      setState(() => error = 'Enter your email first');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.text.trim());
      if (mounted) toast(context, 'Password reset link sent to your email');
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  InputDecoration field(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: HuntColors.muted),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: HuntColors.text, width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: HuntColors.line),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0E10),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            const Text('H U N T',
                style: TextStyle(color: HuntColors.muted, fontSize: 16, letterSpacing: 6, fontWeight: FontWeight.w700)),
            const SizedBox(height: 28),
            Center(
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: HuntColors.surface,
                  border: Border.all(color: HuntColors.line),
                  boxShadow: [BoxShadow(color: Colors.white.withOpacity(0.12), blurRadius: 40, spreadRadius: 2)],
                ),
                child: const SeasonLogo(height: 78),
              ),
            ),
            const SizedBox(height: 26),
            Text(signup ? 'JOIN THE\nHUNT' : 'WELCOME\nBACK',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4, height: 1.2)),
            const SizedBox(height: 10),
            Text(signup ? 'Create your account in 10 seconds.' : 'Log in and get back to the chase.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: HuntColors.muted, fontSize: 15)),
            const SizedBox(height: 24),
            Segmented(
              labels: const ['LOG IN', 'SIGN UP'],
              index: signup ? 1 : 0,
              onChanged: (i) => setState(() => signup = i == 1),
            ),
            const SizedBox(height: 18),
            if (signup) ...[
              TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: field('Your name', Icons.person_outline)),
              const SizedBox(height: 12),
            ],
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: field('Email', Icons.alternate_email)),
            const SizedBox(height: 12),
            TextField(
                controller: pass,
                obscureText: true,
                decoration: field('Password', Icons.lock_outline)),
            if (!signup)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: forgot, child: const Text('Forgot password?')),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: const TextStyle(color: HuntColors.danger)),
              ),
            const SizedBox(height: 18),
            Container(
              height: 60,
              decoration: BoxDecoration(
                color: HuntColors.text,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: HuntColors.text.withOpacity(0.4), blurRadius: 24)],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: busy ? null : submit,
                  child: Center(
                    child: Text(busy ? 'PLEASE WAIT...' : (signup ? 'CREATE ACCOUNT' : 'LOG IN'),
                        style: const TextStyle(
                            color: Color(0xFF0E0E10), fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 3)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'Your location is shared only during a game you join, and stops as soon as the game ends.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF6E7078), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
