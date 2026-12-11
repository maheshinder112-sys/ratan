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
        if (name.text.trim().isEmpty) throw 'Apna naam daalo';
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
        'invalid-email' => 'Email sahi nahi hai',
        'weak-password' => 'Password kam se kam 6 letters ka rakho',
        'email-already-in-use' => 'Ye email pehle se registered hai, Log in karo',
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Email ya password galat hai',
        _ => e.message ?? e.code,
      };
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> forgot() async {
    if (email.text.trim().isEmpty) {
      setState(() => error = 'Pehle email daalo');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.text.trim());
      if (mounted) toast(context, 'Password reset link email pe bhej diya');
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
              Icon(Icons.gps_fixed, color: HuntColors.hunter, size: 34),
              SizedBox(width: 10),
              Text('HUNT',
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 4)),
            ]),
            const SizedBox(height: 28),
            const Text('Chhupo. Dhoondo.\nJeeto.',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.15)),
            const SizedBox(height: 8),
            const Text('Doston ke saath real-life hide & seek — live map, teams aur levels.',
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
                  decoration: const InputDecoration(labelText: 'Aapka naam')),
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
                child: TextButton(onPressed: forgot, child: const Text('Password bhool gaye?')),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(error!, style: const TextStyle(color: HuntColors.danger)),
              ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'Ruko...' : (signup ? 'Account banao' : 'Log in')),
            ),
            const SizedBox(height: 28),
            const Text(
              'Location sirf us game ke dauraan share hoti hai jo aapne join kiya hai, aur game khatam hote hi band ho jaati hai.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF7D8796), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
