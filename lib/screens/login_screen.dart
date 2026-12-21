import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/game_service.dart';
import '../prefs.dart';
import '../seasons.dart';
import '../theme.dart';
import '../ui/fx.dart';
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

  /// Google account sign-in (opens Google's own sign-in page).
  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final cred = await FirebaseAuth.instance.signInWithProvider(
        GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
      );
      final u = cred.user;
      if (u != null && (cred.additionalUserInfo?.isNewUser ?? false)) {
        final n = (Prefs.name?.trim().isNotEmpty ?? false) ? Prefs.name!.trim() : (u.displayName ?? 'Player').trim();
        await GameService.ensureUser(n);
        await GameService.setName(n);
      } else if (u != null) {
        await GameService.ensureUser((u.displayName ?? Prefs.name ?? 'Player').trim());
      }
    } on FirebaseAuthException catch (e) {
      error = switch (e.code) {
        'web-context-canceled' || 'canceled' || 'popup-closed-by-user' => null,
        'operation-not-allowed' => 'Google sign-in is not switched on yet. Please use email for now.',
        'account-exists-with-different-credential' =>
          'This email already has a HUNT account. Log in with your email and password.',
        'network-request-failed' => 'No internet. Try again.',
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
          borderSide: BorderSide(color: HuntColors.text, width: 1.6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: HuntColors.line),
        ),
      );

  bool emailMode = false;

  Widget googleBtn() =>
            SizedBox(
              height: 56,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: busy ? null : google,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Image.asset('assets/brand/google_g.png', width: 24, height: 24),
                    SizedBox(width: 12),
                    Text('Continue with Google',
                        style: TextStyle(color: Color(0xFF1F1F1F), fontSize: 16.5, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            );

  Widget emailBtn() => SizedBox(
        height: 56,
        child: Material(
          color: HuntColors.raised,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: busy ? null : () => setState(() {
                  emailMode = true;
                  signup = true;
                  error = null;
                }),
            child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18), border: Border.all(color: HuntColors.line, width: 1.5)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.mail_outline_rounded, size: 24, color: HuntColors.text),
                SizedBox(width: 12),
                Text('Continue with Email',
                    style: TextStyle(color: HuntColors.text, fontSize: 16.5, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );

  /// Guest step: only the player's name is asked.
  bool guestMode = false;
  final guestName = TextEditingController(text: Prefs.name ?? '');

  /// Play without an account. Progress lives on this phone only.
  Future<void> guest() async {
    final n = guestName.text.trim();
    if (n.isEmpty) {
      setState(() => error = 'Enter your name');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await FirebaseAuth.instance.signInAnonymously();
      await GameService.ensureUser(n);
      await GameService.setName(n);
    } on FirebaseAuthException catch (e) {
      error = switch (e.code) {
        'operation-not-allowed' => 'Guest play is not switched on yet. Please use Google or email for now.',
        'network-request-failed' => 'No internet. Try again.',
        _ => e.message ?? e.code,
      };
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Widget logoBadge(double size) => Center(
        child: Container(
          padding: EdgeInsets.all(20),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HuntColors.bg,
            border: Border.all(color: HuntColors.line),
            boxShadow: [BoxShadow(color: Colors.white.withOpacity(0.12), blurRadius: 40, spreadRadius: 2)],
          ),
          child: SeasonLogo(height: size),
        ),
      );

  /// The card that holds every login choice (like the reference design).
  Widget card(List<Widget> children) => Container(
        padding: EdgeInsets.fromLTRB(22, 28, 22, 26),
        decoration: BoxDecoration(
          color: HuntColors.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: HuntColors.line),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget guestBtn() => SizedBox(
        height: 56,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: busy ? null : () => setState(() {
                  guestMode = true;
                  error = null;
                }),
            child: Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18), border: Border.all(color: HuntColors.line, width: 1.5)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.person_outline_rounded, size: 24, color: HuntColors.muted),
                SizedBox(width: 12),
                Text('Continue as Guest',
                    style: TextStyle(color: HuntColors.muted, fontSize: 16.5, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );

  Widget errorText() => error == null
      ? SizedBox.shrink()
      : Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(error!, textAlign: TextAlign.center, style: TextStyle(color: HuntColors.danger)),
        );

  /// Guest screen: just a name, then straight into the game.
  Widget guestForm(BuildContext context) {
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Row(children: [
              IconButton(
                onPressed: () => setState(() {
                  guestMode = false;
                  error = null;
                }),
                icon: Icon(Icons.arrow_back),
              ),
              Text('HUNT', style: display(16, color: HuntColors.muted, letterSpacing: 6, weight: FontWeight.w900)),
            ]),
            SizedBox(height: 20),
            card([
              logoBadge(70),
              SizedBox(height: 22),
              Text('WHAT SHOULD WE\nCALL YOU?',
                  textAlign: TextAlign.center,
                  style: display(26, weight: FontWeight.w900, letterSpacing: 1.5, height: 1.15)),
              SizedBox(height: 8),
              Text('Your crew will see this name in the game.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HuntColors.muted, fontSize: 15, fontWeight: FontWeight.w600)),
              SizedBox(height: 22),
              TextField(
                controller: guestName,
                autofocus: true,
                maxLength: 20,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => busy ? null : guest(),
                decoration: field('Your name', Icons.person_outline).copyWith(counterText: ''),
              ),
              errorText(),
              SizedBox(height: 18),
              Container(
                height: 58,
                decoration: BoxDecoration(
                  color: HuntColors.text,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [BoxShadow(color: HuntColors.text.withOpacity(0.35), blurRadius: 24)],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: busy ? null : guest,
                    child: Center(
                      child: Text(busy ? 'PLEASE WAIT...' : 'START PLAYING',
                          style: TextStyle(
                              color: HuntColors.bg, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 3)),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 14),
              Text('Guest ID is temporary. You can save it to Google or Email any time.',
                  textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            ]),
          ],
        ),
      ),
    );
  }

  /// First screen: pick how to continue.
  Widget picker(BuildContext context) {
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Text('HUNT', style: display(16, color: HuntColors.muted, letterSpacing: 6, weight: FontWeight.w900)),
            SizedBox(height: 28),
            card([
              logoBadge(80),
              SizedBox(height: 24),
              Text('JOIN THE HUNT',
                  textAlign: TextAlign.center,
                  style: display(30, weight: FontWeight.w900, letterSpacing: 2, height: 1.15)),
              SizedBox(height: 8),
              Center(
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('Or ', style: TextStyle(color: HuntColors.muted, fontSize: 15.5, fontWeight: FontWeight.w600)),
                  GestureDetector(
                    onTap: busy
                        ? null
                        : () => setState(() {
                              emailMode = true;
                              signup = false;
                              error = null;
                            }),
                    child: Text('sign in to your account',
                        style: TextStyle(
                            color: HuntColors.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            decoration: TextDecoration.underline,
                            decorationColor: HuntColors.muted)),
                  ),
                ]),
              ),
              SizedBox(height: 28),
              googleBtn(),
              SizedBox(height: 12),
              emailBtn(),
              SizedBox(height: 16),
              Text('- or -',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: HuntColors.muted, fontSize: 15, fontWeight: FontWeight.w700)),
              SizedBox(height: 16),
              guestBtn(),
              errorText(),
            ]),
            SizedBox(height: 22),
            Text(
              'Your location is shared only during a game you join, and stops as soon as the game ends.',
              textAlign: TextAlign.center,
              style: TextStyle(color: HuntColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => guestMode
      ? PopScope(
          canPop: false,
          onPopInvoked: (_) => setState(() {
            guestMode = false;
            error = null;
          }),
          child: guestForm(context),
        )
      : emailMode
      ? PopScope(
          canPop: false,
          onPopInvoked: (_) => setState(() {
            emailMode = false;
            error = null;
          }),
          child: emailForm(context),
        )
      : picker(context);

  Widget emailForm(BuildContext context) {
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            Row(children: [
              IconButton(
                onPressed: () => setState(() {
                  emailMode = false;
                  error = null;
                }),
                icon: Icon(Icons.arrow_back),
              ),
              Text('HUNT', style: display(16, color: HuntColors.muted, letterSpacing: 6, weight: FontWeight.w900)),
            ]),
            SizedBox(height: 28),
            Center(
              child: Container(
                padding: EdgeInsets.all(22),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: HuntColors.surface,
                  border: Border.all(color: HuntColors.line),
                  boxShadow: [BoxShadow(color: Colors.white.withOpacity(0.12), blurRadius: 40, spreadRadius: 2)],
                ),
                child: SeasonLogo(height: 78),
              ),
            ),
            SizedBox(height: 26),
            Text(signup ? 'JOIN THE\nHUNT' : 'WELCOME\nBACK',
                textAlign: TextAlign.center,
                style: display(30, weight: FontWeight.w900, letterSpacing: 2, height: 1.15)),
            SizedBox(height: 10),
            Text(signup ? 'Create your account in 10 seconds. Your crew is waiting.' : 'Log in and get back to the chase.',
                textAlign: TextAlign.center,
                style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600)),
            SizedBox(height: 24),
            Segmented(
              labels: ['LOG IN', 'SIGN UP'],
              index: signup ? 1 : 0,
              onChanged: (i) => setState(() => signup = i == 1),
            ),
            SizedBox(height: 18),
            if (signup) ...[
              TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: field('Your name', Icons.person_outline)),
              SizedBox(height: 12),
            ],
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: field('Email', Icons.alternate_email)),
            SizedBox(height: 12),
            TextField(
                controller: pass,
                obscureText: true,
                decoration: field('Password', Icons.lock_outline)),
            if (!signup)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: forgot, child: Text('Forgot password?')),
              ),
            if (error != null)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(error!, style: TextStyle(color: HuntColors.danger)),
              ),
            SizedBox(height: 18),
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
                        style: TextStyle(
                            color: HuntColors.bg, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 3)),
                  ),
                ),
              ),
            ),
            SizedBox(height: 26),
            Text(
              'Your location is shared only during a game you join, and stops as soon as the game ends.',
              textAlign: TextAlign.center,
              style: TextStyle(color: HuntColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
