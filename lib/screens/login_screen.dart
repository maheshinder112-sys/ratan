import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../theme.dart';
import '../widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool signup = false;
  bool busy = false;
  String? error;
  final name = TextEditingController();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const Row(children: [
              Image(image: AssetImage('assets/logo.png'), height: 40),
              SizedBox(width: 10),
              Text('HUNT',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 4)),
            ]),
            const SizedBox(height: 28),
            const Text('Hide. Seek.\nWin.',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.15)),
            const SizedBox(height: 8),
            const Text('Real-world hide & seek with friends — live map, teams and levels.',
                style: TextStyle(color: HuntColors.muted, fontSize: 15)),
            const SizedBox(height: 24),
            Segmented(
              labels: const ['Log in', 'Sign up'],
              index: signup ? 1 : 0,
              onChanged: (i) => setState(() => signup = i == 1),
            ),
            const SizedBox(height: 18),
            if (signup) ...[
              TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Your name')),
              const SizedBox(height: 12),
            ],
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email')),
            const SizedBox(height: 12),
            TextField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password')),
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
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'Please wait...' : (signup ? 'Create account' : 'Log in')),
            ),
            const SizedBox(height: 28),
            const Text(
              'Your location is shared only during a game you join, and stops as soon as the game ends.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF7E8597), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
