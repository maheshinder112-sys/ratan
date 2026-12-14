import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Thin progress bar + step label used across the first-run screens.
class StepBar extends StatelessWidget {
  final int step, of;
  final VoidCallback? onBack;
  const StepBar(this.step, this.of, {super.key, this.onBack});

  @override
  Widget build(BuildContext context) => Row(children: [
        if (onBack != null)
          IconButton(onPressed: onBack, icon: const Icon(Icons.arrow_back), visualDensity: VisualDensity.compact)
        else
          const SizedBox(width: 4),
        Expanded(
          child: Row(children: [
            for (var i = 1; i <= of; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: i <= step ? HuntColors.hunter : HuntColors.raised,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        Text('$step of $of', style: const TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
      ]);
}

Widget _title(String t) => Text(t, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1));
Widget _sub(String t) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(t, style: const TextStyle(color: HuntColors.muted, fontSize: 16, height: 1.4)),
    );

// ------------------------------------------------------------------ NAME

class NameScreen extends StatefulWidget {
  final VoidCallback onDone;
  const NameScreen({super.key, required this.onDone});
  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final c = TextEditingController(text: Prefs.name ?? '');
  String? err;

  Future<void> go() async {
    final v = c.text.trim();
    if (v.length < 2) {
      setState(() => err = 'At least 2 letters');
      return;
    }
    await Prefs.setName(v);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const StepBar(1, 2),
              const SizedBox(height: 30),
              _title('What should we call you?'),
              _sub('This is the name your crew sees on the map and in chat.'),
              const SizedBox(height: 26),
              TextField(
                controller: c,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                decoration: InputDecoration(hintText: 'First name', errorText: err),
                onChanged: (_) => err == null ? null : setState(() => err = null),
                onSubmitted: (_) => go(),
              ),
              const Spacer(),
              SizedBox(height: 56, child: ElevatedButton(onPressed: go, child: const Text('Continue'))),
              TextButton(
                onPressed: () async {
                  await Prefs.setFlag('haveAccount', true);
                  widget.onDone();
                },
                child: const Text('I already have an account', style: TextStyle(color: HuntColors.muted)),
              ),
            ]),
          ),
        ),
      );
}

// -------------------------------------------------------------- USERNAME

class UsernameScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const UsernameScreen({super.key, required this.user});
  @override
  State<UsernameScreen> createState() => _UsernameScreenState();
}

class _UsernameScreenState extends State<UsernameScreen> {
  late final c = TextEditingController(
      text: ((widget.user['name'] ?? Prefs.name ?? '') as String).toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), ''));
  String? status; // null, 'checking', 'free', 'taken', 'bad'
  bool saving = false;
  int seq = 0;

  @override
  void initState() {
    super.initState();
    check();
  }

  bool valid(String v) => RegExp(r'^[a-z0-9_]{3,15}$').hasMatch(v);

  Future<void> check() async {
    final v = c.text.trim();
    final my = ++seq;
    if (!valid(v)) {
      setState(() => status = v.isEmpty ? null : 'bad');
      return;
    }
    setState(() => status = 'checking');
    await Future.delayed(const Duration(milliseconds: 350));
    if (my != seq) return;
    try {
      final d = await FirebaseFirestore.instance.collection('usernames').doc(v).get();
      if (my != seq || !mounted) return;
      setState(() => status = (!d.exists || d.data()?['uid'] == myUid) ? 'free' : 'taken');
      return;
    } catch (_) {
      if (mounted) setState(() => status = 'free');
    }
  }

  Future<void> save() async {
    final v = c.text.trim();
    if (status != 'free') return;
    setState(() => saving = true);
    final db = FirebaseFirestore.instance;
    try {
      await db.runTransaction((tx) async {
        final ref = db.collection('usernames').doc(v);
        final d = await tx.get(ref);
        if (d.exists && d.data()?['uid'] != myUid) throw 'taken';
        tx.set(ref, {'uid': myUid});
        tx.set(userRef(), {'username': v}, SetOptions(merge: true));
      });
    } catch (e) {
      if (e == 'taken') {
        if (mounted) {
          setState(() {
            saving = false;
            status = 'taken';
          });
        }
        return;
      }
      // Could not reserve the name (for example the server rules are not
      // updated yet). Save it on the profile so nobody gets stuck here.
      try {
        await userRef().set({'username': v}, SetOptions(merge: true));
      } catch (_) {
        if (mounted) {
          setState(() => saving = false);
          toast(context, 'Could not save right now. Check your internet and try again.');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = c.text.trim();
    final (msg, col) = switch (status) {
      'checking' => ('Checking...', HuntColors.muted),
      'free' => ('@$v is all yours', HuntColors.hunter),
      'taken' => ('@$v is taken. Try another.', HuntColors.danger),
      'bad' => ('3 to 15 letters, numbers or _ only', HuntColors.danger),
      _ => ('Letters, numbers and _ only', HuntColors.muted),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const StepBar(1, 3),
            const SizedBox(height: 30),
            _title('Pick a username'),
            _sub('Your name on the leaderboards. Nobody else can have it.'),
            const SizedBox(height: 26),
            TextField(
              controller: c,
              autofocus: true,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
                LengthLimitingTextInputFormatter(15),
                TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toLowerCase())),
              ],
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                prefixText: '@',
                suffixIcon: status == 'free' ? const Icon(Icons.check_circle, color: HuntColors.hunter) : null,
              ),
              onChanged: (_) => check(),
              onSubmitted: (_) => save(),
            ),
            const SizedBox(height: 8),
            Text(msg, style: TextStyle(color: col, fontWeight: FontWeight.w700)),
            const Spacer(),
            SizedBox(
              height: 56,
              child: ElevatedButton(
                  onPressed: status == 'free' && !saving ? save : null, child: const Text('Continue')),
            ),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- LOCATION

class LocationIntroScreen extends StatelessWidget {
  final VoidCallback onDone;
  const LocationIntroScreen({super.key, required this.onDone});

  Widget point(IconData i, String t, String s) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: card(),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, color: HuntColors.hunter),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(s, style: const TextStyle(color: HuntColors.muted, height: 1.4)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const StepBar(2, 3),
              const SizedBox(height: 24),
              _title('Your location, your rules'),
              _sub('HUNT is played on real streets. Here is exactly who sees you, and when.'),
              const SizedBox(height: 18),
              Container(
                height: 120,
                decoration: BoxDecoration(color: HuntColors.surface, borderRadius: BorderRadius.circular(20)),
                child: Stack(alignment: Alignment.center, children: [
                  for (var k = 1; k <= 3; k++)
                    Container(
                      width: 40.0 * k,
                      height: 40.0 * k,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: HuntColors.hunter.withOpacity(0.5 / k)),
                      ),
                    ),
                  MapPin(name: Prefs.name ?? 'You', ring: HuntColors.hunter, glow: true, size: 36),
                ]),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(children: [
                  point(Icons.radar, 'Hunters only see pings',
                      'Your own team sees you live. Hunters get a snapshot on the host\'s timer, or see you live only if you leave the zone.'),
                  point(Icons.timer_outlined, 'Only while a round is on',
                      'Sharing starts when the host starts the round and stops the moment it ends.'),
                  point(Icons.lock_outline, 'Private games only',
                      'Only people with your game code can join, and old games are deleted after 7 days.'),
                ]),
              ),
              SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: () async {
                    await LocationService.instance.ensurePermission();
                    await Prefs.setFlag('locSeen', true);
                    onDone();
                  },
                  child: const Text('Continue'),
                ),
              ),
            ]),
          ),
        ),
      );
}
