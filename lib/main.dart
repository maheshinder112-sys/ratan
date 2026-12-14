import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_config.dart';
import 'prefs.dart';
import 'screens/main_shell.dart';
import 'screens/login_screen.dart';
import 'screens/age_screen.dart';
import 'screens/demo_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/setup_screen.dart';
import 'services/game_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? error;
  if (firebaseConfigured) {
    try {
      await Firebase.initializeApp(options: huntFirebaseOptions);
    } catch (e) {
      error = '$e';
    }
  } else {
    error = 'Firebase setup is pending (lib/firebase_config.dart).';
  }
  await Prefs.load();
  runApp(HuntApp(error: error));
}

class HuntApp extends StatelessWidget {
  final String? error;
  const HuntApp({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hunt',
      debugShowCheckedModeBanner: false,
      theme: huntTheme(),
      home: error != null ? _SetupError(error!) : const SplashScreen(next: StartGate()),
    );
  }
}

class StartGate extends StatefulWidget {
  const StartGate({super.key});
  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  bool? seen;

  @override
  void initState() {
    super.initState();
    OnboardingScreen.seen().then((v) {
      if (mounted) setState(() => seen = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (seen == null) return const Scaffold(backgroundColor: HuntColors.bg);
    if (seen == false) {
      if (Prefs.birthYear == null) return AgeScreen(onDone: () => setState(() {}));
      return DemoScreen(onDone: () async {
        (await SharedPreferences.getInstance()).setBool('onboarded', true);
        if (mounted) setState(() => seen = true);
      });
    }
    return const AuthGate();
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snap.data == null) return const LoginScreen();
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: userRef(snap.data!.uid).snapshots(),
          builder: (context, us) {
            final u = us.data?.data();
            if (us.hasData && us.data!.exists == false) {
              final au = snap.data!;
              GameService.ensureUser(au.displayName ?? (au.email ?? 'Player').split('@').first);
            }
            if (u == null) {
              // New account: the login screen creates the profile in a moment.
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (u['birthYear'] == null && Prefs.birthYear != null) {
              userRef(snap.data!.uid).set({'birthYear': Prefs.birthYear}, SetOptions(merge: true));
              return SetupScreen(user: {...u, 'birthYear': Prefs.birthYear});
            }
            if (u['birthYear'] == null || u['safeAgreed'] != true) return SetupScreen(user: u);
            return const MainShell();
          },
        );
      },
    );
  }
}

class _SetupError extends StatelessWidget {
  final String msg;
  const _SetupError(this.msg);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text('Hunt could not start:\n\n$msg',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }
}
