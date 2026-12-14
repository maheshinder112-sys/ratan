import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../plans.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';

/// Shows a "back soon" screen to players while the admin has maintenance on.
class ConfigGate extends StatelessWidget {
  final Widget child;
  const ConfigGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: appConfigRef.snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data() ?? {};
        if (d['maintenance'] == true && !isAdmin) {
          final msg = ((d['maintenanceText'] ?? '') as String).trim();
          return _Wall(
            icon: Icons.construction,
            title: 'Back soon',
            body: msg.isEmpty ? 'We are making HUNT even better. Please check back in a little while.' : msg,
          );
        }
        return child;
      },
    );
  }
}

class BannedScreen extends StatelessWidget {
  const BannedScreen({super.key});
  @override
  Widget build(BuildContext context) => _Wall(
        icon: Icons.block,
        title: 'Account blocked',
        body: 'This account can no longer play HUNT. If you think this is a mistake, contact support.',
        color: HuntColors.danger,
        action: TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: Text('Log out')),
      );
}

class _Wall extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final Color? color;
  final Widget? action;
  const _Wall({required this.icon, required this.title, required this.body, this.color, this.action});

  @override
  Widget build(BuildContext context) {
    final c = color ?? HuntColors.hunter;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: c.withOpacity(0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 46, color: c),
            ),
            SizedBox(height: 24),
            Text(title, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
            SizedBox(height: 10),
            Text(body, textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 15, height: 1.4)),
            if (action != null) ...[SizedBox(height: 20), action!],
          ]),
        ),
      ),
    );
  }
}

/// The admin's announcement on Home. Each one can be closed once.
class HomeAnnouncement extends StatefulWidget {
  const HomeAnnouncement({super.key});
  @override
  State<HomeAnnouncement> createState() => _HomeAnnouncementState();
}

class _HomeAnnouncementState extends State<HomeAnnouncement> {
  int seen = -1;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => seen = p.getInt('annSeen') ?? 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (seen < 0) return SizedBox.shrink();
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: appConfigRef.snapshots(),
      builder: (context, snap) {
        final a = snap.data?.data()?['announce'];
        if (a is! Map) return SizedBox.shrink();
        final ms = ((a['ms'] ?? 0) as num).toInt();
        if ((a['text'] ?? '').toString().isEmpty || ms <= seen) return SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(top: 16),
          child: AnnouncementCard(
            data: Map<String, dynamic>.from(a),
            onClose: () async {
              setState(() => seen = ms);
              (await SharedPreferences.getInstance()).setInt('annSeen', ms);
            },
          ),
        );
      },
    );
  }
}
