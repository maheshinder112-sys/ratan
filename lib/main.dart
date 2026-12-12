import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_config.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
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
      home: error != null ? _SetupError(error!) : const SplashScreen(next: AuthGate()),
    );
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
        return snap.data == null ? const LoginScreen() : const HomeScreen();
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
