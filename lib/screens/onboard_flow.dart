import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../prefs.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';
import '../ui/fx.dart';

/// Thin progress bar + step label used across the first-run screens.
class StepBar extends StatelessWidget {
  final int step, of;
  final VoidCallback? onBack;
  const StepBar(this.step, this.of, {super.key, this.onBack});

  @override
  Widget build(BuildContext context) => Row(children: [
        if (onBack != null)
          IconButton(onPressed: onBack, icon: Icon(Icons.arrow_back), visualDensity: VisualDensity.compact)
        else
          SizedBox(width: 4),
        Expanded(
          child: Row(children: [
            for (var i = 1; i <= of; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: Duration(milliseconds: 250),
                  height: 4,
                  margin: EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: i <= step ? HuntColors.hunter : HuntColors.raised,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ]),
        ),
        SizedBox(width: 12),
        Text('$step of $of', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
      ]);
}

Widget _title(String t) => Text(t, style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1.1));
Widget _sub(String t) => Padding(
      padding: EdgeInsets.only(top: 10),
      child: Text(t, style: TextStyle(color: HuntColors.muted, fontSize: 16, fontWeight: FontWeight.w600, height: 1.4)),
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
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              StepBar(1, 2),
              SizedBox(height: 30),
              _title('What do your friends call you?'),
              _sub('This name shows up on the map, in chat and when you tag someone.'),
              SizedBox(height: 26),
              TextField(
                controller: c,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                decoration: InputDecoration(hintText: 'First name', errorText: err),
                onChanged: (_) => err == null ? null : setState(() => err = null),
                onSubmitted: (_) => go(),
              ),
              Spacer(),
              SizedBox(height: 56, child: ElevatedButton(onPressed: go, child: Text('Continue'))),
              TextButton(
                onPressed: () async {
                  await Prefs.setFlag('haveAccount', true);
                  widget.onDone();
                },
                child: Text('I already have an account', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w800)),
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
    await Future.delayed(Duration(milliseconds: 350));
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
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StepBar(1, 4),
            SizedBox(height: 30),
            _title('Claim your @username'),
            _sub('One of a kind. It is how friends find you, invite you and see you on the leaderboard.'),
            SizedBox(height: 26),
            TextField(
              controller: c,
              autofocus: true,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
                LengthLimitingTextInputFormatter(15),
                TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toLowerCase())),
              ],
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              decoration: InputDecoration(
                prefixText: '@',
                suffixIcon: status == 'free' ? Icon(Icons.check_circle, color: HuntColors.hunter) : null,
              ),
              onChanged: (_) => check(),
              onSubmitted: (_) => save(),
            ),
            SizedBox(height: 8),
            Text(msg, style: TextStyle(color: col, fontWeight: FontWeight.w700)),
            Spacer(),
            SizedBox(
              height: 56,
              child: ElevatedButton(
                  onPressed: status == 'free' && !saving ? save : null, child: Text('Continue')),
            ),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- LOCATION

class LocationIntroScreen extends StatefulWidget {
  final VoidCallback onDone;
  const LocationIntroScreen({super.key, required this.onDone});
  @override
  State<LocationIntroScreen> createState() => _LocationIntroScreenState();
}

class _LocationIntroScreenState extends State<LocationIntroScreen> with TickerProviderStateMixin {
  late final AnimationController drift = AnimationController(vsync: this, duration: Duration(seconds: 40))..repeat();
  late final AnimationController pulse = AnimationController(vsync: this, duration: Duration(milliseconds: 2200))..repeat();
  bool asking = false;

  @override
  void dispose() {
    drift.dispose();
    pulse.dispose();
    super.dispose();
  }

  Widget point(IconData i, String t, String s) => Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: HuntColors.hunter.withOpacity(0.14),
              shape: BoxShape.circle,
              border: Border.all(color: HuntColors.hunter.withOpacity(0.45)),
            ),
            child: Icon(i, color: HuntColors.hunter, size: 19),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
              SizedBox(height: 2),
              Text(s, style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w600, fontSize: 13, height: 1.35)),
            ]),
          ),
        ]),
      );

  Future<void> allow() async {
    if (asking) return;
    setState(() => asking = true);
    await LocationService.instance.ensurePermission();
    await Prefs.setFlag('locSeen', true);
    if (mounted) setState(() => asking = false);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final wallH = size.height * 0.56;
    final bg = HuntColors.bg;
    return Scaffold(
      backgroundColor: bg,
      body: Stack(children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: wallH,
          child: AnimatedBuilder(animation: drift, builder: (_, __) => _PhotoWall(t: drift.value)),
        ),
        // fade the photos into the page, darker at the top for the step bar
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: wallH + 2,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [bg.withOpacity(0.85), bg.withOpacity(0.15), bg.withOpacity(0.35), bg],
                  stops: const [0, 0.25, 0.62, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: wallH * 0.5 - 70,
          left: 0,
          right: 0,
          child: Center(child: AnimatedBuilder(animation: pulse, builder: (_, __) => _RadarPin(t: pulse.value))),
        ),
        SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 0), child: StepBar(3, 4)),
            Spacer(),
            Padding(
              padding: EdgeInsets.fromLTRB(22, 0, 22, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: HuntColors.hunter.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.shield_rounded, size: 14, color: HuntColors.hunter),
                    SizedBox(width: 6),
                    Text('PRIVACY FIRST',
                        style: TextStyle(color: HuntColors.hunter, fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 1.6)),
                  ]),
                ),
                SizedBox(height: 12),
                Text('Your location,\nyour rules.', style: display(32, weight: FontWeight.w900, height: 1.08)),
                SizedBox(height: 10),
                Text('HUNT is played on real streets with your crew. Here is exactly who sees you, and when.',
                    style: TextStyle(color: HuntColors.muted, fontSize: 15, fontWeight: FontWeight.w600, height: 1.4)),
                SizedBox(height: 18),
                point(Icons.radar, 'Hunters only see pings',
                    'Your team sees you live. Hunters only get a snapshot on the ping timer.'),
                point(Icons.timer_outlined, 'Only while a round is on', 'Sharing starts with the round and stops when it ends.'),
                point(Icons.lock_outline_rounded, 'Private games only', 'Only people with your game code can join.'),
                SizedBox(height: 8),
                GlowButton(label: asking ? 'Just a sec...' : 'Allow location', icon: Icons.near_me_rounded, onTap: asking ? null : allow),
                SizedBox(height: 10),
                Center(
                  child: Text('You can change this anytime in your phone settings.',
                      style: TextStyle(color: HuntColors.muted, fontSize: 12)),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Three columns of street photos drifting up and down, slightly tilted.
class _PhotoWall extends StatelessWidget {
  final double t; // 0..1, loops
  const _PhotoWall({required this.t});

  static const cols = [
    ['phonedelhi', 'bmxnight', 'alleykids'],
    ['running', 'darkstreet', 'phonedelhi'],
    ['alleykids', 'darkstreet', 'running'],
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth + 90;
      final colW = (w - 2 * 10) / 3;
      final tileH = colW * 4 / 3;
      final loop = 3 * (tileH + 10);
      return ClipRect(
        child: OverflowBox(
          maxWidth: w,
          maxHeight: box.maxHeight + 200,
          child: Transform.rotate(
            angle: -0.07,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = 0; c < 3; c++) ...[
                SizedBox(
                  width: colW,
                  height: box.maxHeight + 200,
                  child: Stack(clipBehavior: Clip.hardEdge, children: [
                    for (var i = 0; i < 7; i++)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: i * (tileH + 10) - ((c.isEven ? t : 1 - t) * loop + c * tileH * 0.45) % loop - tileH * 0.3,
                        height: tileH,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: ColorFiltered(
                            colorFilter: const ColorFilter.matrix([
                              0.78, 0.05, 0.05, 0, -6,
                              0.04, 0.80, 0.06, 0, -4,
                              0.06, 0.08, 0.92, 0, 8,
                              0, 0, 0, 1, 0,
                            ]),
                            child: Image.asset('assets/photos/${cols[c][i % 3]}.jpg', fit: BoxFit.cover),
                          ),
                        ),
                      ),
                  ]),
                ),
                if (c < 2) SizedBox(width: 10),
              ],
            ]),
          ),
        ),
      );
    });
  }
}

/// Your pin with radar rings, over the photo wall.
class _RadarPin extends StatelessWidget {
  final double t;
  const _RadarPin({required this.t});

  @override
  Widget build(BuildContext context) {
    final blue = HuntColors.hunter;
    return SizedBox(
      width: 220,
      height: 140,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        for (var k = 0; k < 3; k++)
          Builder(builder: (_) {
            final u = (t + k / 3) % 1.0;
            return Container(
              width: 40 + 180 * u,
              height: 40 + 180 * u,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: blue.withOpacity(0.8 * (1 - u)), width: 2),
                color: blue.withOpacity(0.06 * (1 - u)),
              ),
            );
          }),
        Container(
          padding: EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HuntColors.bg,
            boxShadow: [BoxShadow(color: blue.withOpacity(0.7), blurRadius: 24, spreadRadius: 2)],
          ),
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(shape: BoxShape.circle, color: blue),
            child: Icon(Icons.near_me_rounded, color: HuntColors.onHunter, size: 28),
          ),
        ),
      ]),
    );
  }
}
