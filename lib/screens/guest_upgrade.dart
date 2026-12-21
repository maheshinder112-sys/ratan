import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../prefs.dart';
import '../theme.dart';

/// Guests play with a temporary ID. Now and then we invite them to turn it
/// into a real Google or Email account. Same ID is kept, so nothing is lost.
Future<void> maybeShowGuestUpgrade(BuildContext context) async {
  final u = FirebaseAuth.instance.currentUser;
  if (u == null || !u.isAnonymous) return;
  try {
    final p = await SharedPreferences.getInstance();
    final opens = (p.getInt('guestOpens') ?? 0) + 1;
    await p.setInt('guestOpens', opens);
    final last = p.getInt('guestNudgeMs') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    // Not on the very first open, then at most once a day.
    if (opens < 2 || now - last < const Duration(hours: 20).inMilliseconds) return;
    await p.setInt('guestNudgeMs', now);
  } catch (_) {
    return;
  }
  await Future.delayed(const Duration(seconds: 2));
  if (!context.mounted) return;
  await showGuestUpgrade(context);
}

/// The popup itself. Can also be opened from anywhere (e.g. profile).
Future<void> showGuestUpgrade(BuildContext context) => showDialog(
      context: context,
      builder: (_) => const _UpgradeDialog(),
    );

class _UpgradeDialog extends StatefulWidget {
  const _UpgradeDialog();
  @override
  State<_UpgradeDialog> createState() => _UpgradeDialogState();
}

class _UpgradeDialogState extends State<_UpgradeDialog> {
  bool busy = false;
  bool emailMode = false;
  String? error;
  final email = TextEditingController();
  final pass = TextEditingController();
  final pass2 = TextEditingController();

  String _msg(FirebaseAuthException e) => switch (e.code) {
        'credential-already-in-use' || 'email-already-in-use' =>
          'This account already has a HUNT profile. Use a different one.',
        'invalid-email' => 'That email is not valid',
        'weak-password' => 'Password must be at least 6 characters',
        'operation-not-allowed' => 'This sign-in is not switched on yet.',
        'network-request-failed' => 'No internet. Try again.',
        'web-context-canceled' || 'canceled' || 'popup-closed-by-user' => '',
        _ => e.message ?? e.code,
      };

  Future<void> _done() async {
    await Prefs.setFlag('haveAccount', true);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Account saved! Your progress is safe now.')));
  }

  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await FirebaseAuth.instance.currentUser!
          .linkWithProvider(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));
      await _done();
      return;
    } on FirebaseAuthException catch (e) {
      final m = _msg(e);
      error = m.isEmpty ? null : m;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> saveEmail() async {
    if (pass.text != pass2.text) {
      setState(() => error = 'Passwords do not match');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await FirebaseAuth.instance.currentUser!
          .linkWithCredential(EmailAuthProvider.credential(email: email.text.trim(), password: pass.text));
      await _done();
      return;
    } on FirebaseAuthException catch (e) {
      final m = _msg(e);
      error = m.isEmpty ? null : m;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget btn(String label, {required VoidCallback? onTap, Color? bg, Color? fg, Widget? icon}) => SizedBox(
        height: 52,
        child: Material(
          color: bg ?? HuntColors.raised,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: busy ? null : onTap,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[icon, const SizedBox(width: 10)],
              Text(label, style: TextStyle(color: fg ?? HuntColors.text, fontSize: 15.5, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );

  InputDecoration field(String label, IconData icon) =>
      InputDecoration(labelText: label, prefixIcon: Icon(icon, color: HuntColors.muted));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(emailMode ? 'Save with Email' : 'Save your progress'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!emailMode) ...[
            const Text('You are playing with a temporary guest ID. Turn it into a Google or Email account '
                'so you never lose your levels, badges and Pass.'),
            const SizedBox(height: 18),
            btn('Continue with Google',
                onTap: google,
                bg: Colors.white,
                fg: const Color(0xFF1F1F1F),
                icon: Image.asset('assets/brand/google_g.png', width: 22, height: 22)),
            const SizedBox(height: 10),
            btn('Continue with Email',
                onTap: () => setState(() {
                      emailMode = true;
                      error = null;
                    }),
                icon: Icon(Icons.mail_outline_rounded, color: HuntColors.text, size: 22)),
          ] else ...[
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: field('Email', Icons.alternate_email)),
            const SizedBox(height: 10),
            TextField(controller: pass, obscureText: true, decoration: field('Password', Icons.lock_outline)),
            const SizedBox(height: 10),
            TextField(
                controller: pass2, obscureText: true, decoration: field('Confirm password', Icons.lock_outline)),
            const SizedBox(height: 16),
            btn(busy ? 'Please wait...' : 'SAVE ACCOUNT', onTap: saveEmail, bg: HuntColors.text, fg: HuntColors.bg),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(error!, textAlign: TextAlign.center, style: TextStyle(color: HuntColors.danger)),
            ),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => emailMode
                  ? setState(() {
                      emailMode = false;
                      error = null;
                    })
                  : Navigator.pop(context),
          child: Text(emailMode ? 'Back' : 'Later'),
        ),
      ],
    );
  }
}
