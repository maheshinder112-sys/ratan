import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_config.dart';
import 'prefs.dart';
import 'screens/main_shell.dart';
import 'screens/login_screen.dart';
import 'screens/age_screen.dart';
import 'screens/demo_screen.dart';
import 'screens/onboard_flow.dart';
import 'screens/onboarding_screen.dart';
import 'screens/setup_screen.dart';
import 'services/game_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/splash_screen.dart';
import 'screens/gates.dart';
import 'plans.dart';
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
  HuntColors.light = Prefs.light;
  runApp(HuntApp(error: error));
}

/// Bumped when the look changes (dark / light); rebuilds the whole app.
final appearance = ValueNotifier<int>(0);

class HuntApp extends StatelessWidget {
  final String? error;
  const HuntApp({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: appearance,
      builder: (context, n, _) => _app(n),
    );
  }

  Widget _app(int n) {
    SystemChrome.setSystemUIOverlayStyle(HuntColors.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light);
    return MaterialApp(
      key: ValueKey(n),
      title: 'Hunt',
      debugShowCheckedModeBanner: false,
      theme: huntTheme(),
      home: error != null ? _SetupError(error!) : const SplashScreen(next: StartGate()),
    );
  }
}

/// Before sign-in: year of birth, then name (or "I already have an account").
class StartGate extends StatefulWidget {
  const StartGate({super.key});
  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  @override
  Widget build(BuildContext context) {
    final returning = FirebaseAuth.instance.currentUser != null;
    if (!returning && Prefs.birthYear == null) return AgeScreen(onDone: () => setState(() {}));
    if (!returning && Prefs.name == null && !Prefs.haveAccount) return NameScreen(onDone: () => setState(() {}));
    return const AuthGate();
  }
}

/// After sign-in: username, location explainer, demo round, play safe.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool nameSynced = false;

  void refresh() => setState(() {});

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
            final au = snap.data!;
            final u = us.data?.data();
            if (us.hasData && us.data!.exists == false) {
              GameService.ensureUser(Prefs.name ?? au.displayName ?? (au.email ?? 'Player').split('@').first);
            }
            if (u == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
            final extra = <String, dynamic>{};
            if (u['birthYear'] == null && Prefs.birthYear != null) extra['birthYear'] = Prefs.birthYear;
            if (!nameSynced && Prefs.name != null && u['nameSet'] != true) {
              extra['name'] = Prefs.name;
              extra['nameSet'] = true;
            }
            nameSynced = true;
            if (extra.isNotEmpty) userRef(au.uid).set(extra, SetOptions(merge: true));
            final user = {...u, ...extra};
            if (user['birthYear'] == null) return SetupScreen(user: user);
            if (user['username'] == null) return UsernameScreen(user: user);
            if (!Prefs.locSeen) return LocationIntroScreen(onDone: refresh);
            if (!Prefs.demoSeen) {
              return DemoScreen(onDone: () async {
                await Prefs.setFlag('onboarded', true);
                refresh();
              });
            }
            if (user['safeAgreed'] != true) return SetupScreen(user: user);
            if (user['banned'] == true && !isAdmin) return const BannedScreen();
            return const ConfigGate(child: MainShell());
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
