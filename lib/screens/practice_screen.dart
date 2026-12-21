import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng, Distance;

import '../prefs.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../ui/fx.dart';
import '../widgets.dart';
import 'game_hud.dart';

/// A practice round on your own: you hunt, the runners are bots. Has its own
/// clock that you can speed up, skip, ping early and end.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key});
  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _Bot {
  final String name, photo;
  LatLng pos;
  LatLng target;
  bool caught = false;
  int caughtAt = 0;
  LatLng? seen; // last ping position
  int seenAt = 0;
  _Bot(this.name, this.photo, this.pos) : target = pos;
}

class _Msg {
  final String who; // '' = system
  final String text;
  final int at;
  _Msg(this.who, this.text, this.at);
}

class _PracticeScreenState extends State<PracticeScreen> with SingleTickerProviderStateMixin {
  static final _dist = Distance();
  final rnd = Random();
  final map = MapController();
  late final Ticker ticker;
  Duration lastTick = Duration.zero;

  LatLng? center;
  late Game g;
  int simMs = 0; // practice clock (ms since epoch-like, starts at 0)
  int speed = 1;
  final bots = <_Bot>[];
  final radio = <_Msg>[];
  int flashAt = -1, lastSlot = -1, warned = 0, shrinkSeen = 0, nextLeoTag = 0, nextQuip = 0;
  bool over = false;
  String? banner;
  int bannerAt = 0;

  static const _quips = [
    'Checking behind the shops.',
    'I\'ll take the main road, you take the park.',
    'Someone\'s dog is judging me.',
    'If anyone is up on a roof, I\'m calling it.',
    'Footsteps near the market. Going in.',
    'They\'re fast today.',
  ];

  @override
  void initState() {
    super.initState();
    ticker = createTicker(onFrame)..start();
    start();
  }

  Future<void> start() async {
    final p = LocationService.instance.last ?? await LocationService.instance.current().catchError((_) => null);
    center = p == null ? LatLng(30.9010, 75.8573) : LatLng(p.latitude, p.longitude);
    reset();
  }

  void reset() {
    final c = center!;
    g = Game('PRACTICE', {
      'mode': 'classic',
      'status': 'running',
      'startedAt': 1,
      'endsAt': 1 + 30 * 60000,
      'headStartMin': 3,
      'durationMin': 30,
      'pingSec': 180,
      'zoneKm': 1.2,
      'centerLat': c.latitude,
      'centerLng': c.longitude,
    });
    simMs = 1;
    speed = 1;
    over = false;
    flashAt = -1;
    lastSlot = -1;
    warned = 0;
    shrinkSeen = 0;
    nextLeoTag = g.firstPingAt + 5 * 60000;
    nextQuip = 90000;
    radio.clear();
    bots
      ..clear()
      ..addAll([
        for (final (n, ph) in [('Riya', 'cat'), ('Kabir', 'owl'), ('Meher', 'panda'), ('Arjun', 'fox')])
          _Bot(n, 'asset:$ph', _randomIn(c, 120)),
      ]);
    for (final b in bots) {
      b.target = _randomIn(c, g.zoneRadiusM(simMs) * 0.85);
    }
    say('', 'Demo round started. Runners have a 3 min head start.');
    setState(() {});
  }

  LatLng _randomIn(LatLng c, double r) {
    final a = rnd.nextDouble() * 2 * pi, d = sqrt(rnd.nextDouble()) * r;
    return _dist.offset(c, d, a * 180 / pi);
  }

  void say(String who, String text) => radio.add(_Msg(who, text, simMs));

  void showBanner(String t) {
    banner = t;
    bannerAt = DateTime.now().millisecondsSinceEpoch;
  }

  // ------------------------------------------------------------ simulation

  void onFrame(Duration now) {
    final dt = lastTick == Duration.zero ? 0.0 : (now - lastTick).inMicroseconds / 1e6;
    lastTick = now;
    if (center == null || over) {
      if (banner != null) setState(() {});
      return;
    }
    advance((dt * 1000 * speed).round());
    setState(() {});
  }

  void advance(int ms) {
    if (ms <= 0) return;
    // walk in small steps so fast speeds still move smoothly
    final step = 1000;
    var left = ms;
    while (left > 0 && !over) {
      final d = min(step, left);
      left -= d;
      simMs += d;
      simulate(d / 1000);
    }
  }

  void simulate(double sec) {
    final c = center!;
    final zr = g.zoneRadiusM(simMs);
    final runners = bots.where((b) => !b.caught).toList();
    for (final b in runners) {
      final dTarget = _dist(b.pos, b.target);
      final outside = _dist(c, b.target) > zr * 0.92;
      if (dTarget < 8 || outside) {
        b.target = _randomIn(c, zr * 0.85);
      } else {
        final v = 1.5 + (b.name.length % 3) * 0.3; // m/s
        final f = min(1.0, v * sec / dTarget);
        b.pos = LatLng(b.pos.latitude + (b.target.latitude - b.pos.latitude) * f,
            b.pos.longitude + (b.target.longitude - b.pos.longitude) * f);
      }
    }

    // pings
    final slot = g.slotAt(simMs);
    if (slot > lastSlot) {
      lastSlot = slot;
      ping();
    }

    // zone shrink
    final ns = g.nextShrinkAt(simMs);
    if (ns > 0 && ns - simMs < 60000 && warned != ns) {
      warned = ns;
      final r = g.radiusAfter(g.shrinkProgress(simMs).floorToDouble() + 1);
      say('', 'Zone shrinks to ${distText(r * 2)} in 1 min.');
    }
    final st = g.shrinkingStep(simMs);
    if (st > shrinkSeen) {
      shrinkSeen = st;
      say('', 'Zone shrinking. Runners must get inside.');
      showBanner('Zone is shrinking');
    }

    // the bot hunter Leo
    if (simMs >= nextQuip) {
      nextQuip = simMs + 70000 + rnd.nextInt(80000);
      say('Leo', _quips[rnd.nextInt(_quips.length)]);
    }
    if (simMs >= nextLeoTag && runners.length > 1) {
      nextLeoTag = simMs + 6 * 60000 + rnd.nextInt(4 * 60000);
      final b = runners[rnd.nextInt(runners.length)];
      tag(b, by: 'Leo');
    }

    // end of the round
    if (bots.every((b) => b.caught) || simMs >= g.endsAt) finish();
  }

  void ping() {
    for (final b in bots.where((b) => !b.caught)) {
      b.seen = b.pos;
      b.seenAt = simMs;
    }
    final n = bots.where((b) => !b.caught).length;
    say('', 'Ping! $n runner${n == 1 ? '' : 's'} just lit up.');
    flashAt = DateTime.now().millisecondsSinceEpoch;
    HapticFeedback.heavyImpact();
  }

  void tag(_Bot b, {String by = 'You'}) {
    b.caught = true;
    b.caughtAt = simMs;
    say('', '$by tagged ${b.name}.');
    showBanner(by == 'You' ? 'You got ${b.name}!' : '$by got ${b.name}!');
    HapticFeedback.mediumImpact();
  }

  void finish() {
    if (over) return;
    over = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => showOver());
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ UI

  List<Player> get fakePlayers => [
        for (final b in bots) Player({'uid': b.name, 'name': b.name, 'role': 'hider', 'caught': b.caught}),
      ];

  @override
  Widget build(BuildContext context) {
    if (center == null) {
      return Scaffold(backgroundColor: HuntColors.bg, body: Center(child: CircularProgressIndicator()));
    }
    final c = center!;
    final pad = MediaQuery.of(context).padding;
    final now = DateTime.now().millisecondsSinceEpoch;
    final flashT = (now - flashAt) / 1000.0;
    final bannerOn = banner != null && now - bannerAt < 2600;
    final last = radio.isEmpty ? null : radio.last;
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: c,
            initialZoom: 15,
            interactionOptions: InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            mapTiles(),
            CircleLayer(circles: [
              CircleMarker(
                point: c,
                radius: g.zoneRadiusM(simMs),
                useRadiusInMeter: true,
                color: HuntColors.danger.withOpacity(0.06),
                borderColor: HuntColors.danger,
                borderStrokeWidth: 2.5,
              ),
            ]),
            MarkerLayer(markers: [
              for (final b in bots)
                if (b.seen != null || b.caught)
                  Marker(
                    point: b.caught ? b.pos : b.seen!,
                    width: MapPin.width,
                    height: MapPin.h(40),
                    alignment: Alignment.topCenter,
                    child: MapPin(
                      name: b.name,
                      photo: b.photo,
                      sub: b.caught ? 'tagged' : '${mmss(simMs - b.seenAt)} ago',
                      ring: b.caught ? HuntColors.muted : HuntColors.hider,
                      faded: b.caught,
                      size: 40,
                    ),
                  ),
              Marker(
                point: c,
                width: MapPin.width,
                height: MapPin.h(44),
                alignment: Alignment.topCenter,
                child: MapPin(name: 'You', photo: 'asset:wolf', ring: HuntColors.hunter, glow: true, size: 44),
              ),
            ]),
          ],
        ),
        Positioned(
          left: 14,
          right: 14,
          top: pad.top + 10,
          child: GameHud.of(g, fakePlayers,
              accent: HuntColors.hunter, at: simMs, tag: speed > 1 ? '$speed×' : 'DEMO', onExit: () => Navigator.pop(context)),
        ),
        if (bannerOn)
          Positioned(
            left: 14,
            right: 14,
            top: pad.top + 180,
            child: Glass(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              radius: BorderRadius.circular(18),
              child: Text(banner!, style: display(20, weight: FontWeight.w900)),
            ),
          ),
        Positioned(
          left: 14,
          right: 14,
          bottom: pad.bottom + 14,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (last != null)
              GestureDetector(
                onTap: openRadio,
                child: Glass(
                  padding: EdgeInsets.fromLTRB(16, 14, 10, 14),
                  radius: BorderRadius.circular(18),
                  child: Row(children: [
                    Text(last.who.isEmpty ? 'Radio' : last.who,
                        style: TextStyle(
                            fontWeight: FontWeight.w900, color: last.who.isEmpty ? HuntColors.danger : HuntColors.text)),
                    SizedBox(width: 10),
                    Expanded(child: Text(last.text, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Icon(Icons.chevron_right, color: HuntColors.muted),
                  ]),
                ),
              ),
            SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: over ? null : tagNearest,
                    icon: Icon(Icons.back_hand_rounded),
                    label: Text('Tag nearest runner'),
                  ),
                ),
              ),
              SizedBox(width: 10),
              GlassFab(
                heroTag: 'practice_more',
                tooltip: 'Demo controls',
                backgroundColor: HuntColors.surface,
                onPressed: openControls,
                child: Icon(Icons.more_horiz_rounded, color: HuntColors.text),
              ),
            ]),
          ]),
        ),
        if (flashAt > 0 && flashT < 1.8) Positioned.fill(child: PingFlash(t: flashT, hunter: true)),
      ]),
    );
  }

  void tagNearest() {
    final c = center!;
    final runners = bots.where((b) => !b.caught).toList();
    if (runners.isEmpty) return;
    runners.sort((a, b) => _dist(c, a.pos).compareTo(_dist(c, b.pos)));
    tag(runners.first);
    if (bots.every((b) => b.caught)) finish();
  }

  Future<void> openControls() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: HuntColors.surface,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget item(String t, VoidCallback f, {Color? color}) => ListTile(
              title: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color)),
              onTap: () {
                f();
                Navigator.pop(ctx);
              },
            );
        Widget pills(List<String> labels, int sel, void Function(int) on) => Container(
              padding: EdgeInsets.all(3),
              decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < labels.length; i++)
                  GestureDetector(
                    onTap: () => set(() => on(i)),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          color: i == sel ? HuntColors.hunter : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                      child: Text(labels[i],
                          style: TextStyle(
                              fontWeight: FontWeight.w800, color: i == sel ? HuntColors.onHunter : HuntColors.text)),
                    ),
                  ),
              ]),
            );
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, 14, 8, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Try a demo', style: display(26, weight: FontWeight.w900)),
                  SizedBox(height: 4),
                  Text('A demo round. The runners are bots.', style: TextStyle(color: HuntColors.muted, fontSize: 15)),
                ]),
              ),
              SizedBox(height: 10),
              ListTile(
                title: Text('Map', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                trailing: pills(['Standard', 'Night', 'Satellite'],
                    ['standard', 'night', 'satellite'].indexOf(Prefs.mapStyle).clamp(0, 2), (i) {
                  Prefs.setMapStyle(['standard', 'night', 'satellite'][i]);
                  setState(() {});
                }),
              ),
              ListTile(
                title: Text('Speed', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                trailing: pills(['1×', '5×', '20×'], [1, 5, 20].indexOf(speed), (i) => setState(() => speed = [1, 5, 20][i])),
              ),
              Divider(color: HuntColors.line),
              item('Ping now', () => setState(ping)),
              item('Tag the nearest runner', () => setState(tagNearest)),
              item('Skip 1 minute', () => setState(() => advance(60000))),
              item('End the round', () => setState(finish)),
              item('Leave demo', () => Navigator.pop(context), color: HuntColors.danger),
            ]),
          ),
        );
      }),
    );
  }

  static const _quick = ['Spotted one!', 'Cover the market', 'Where are you?', 'On my way', 'Going left', 'Need backup'];
  static const _replies = ['Copy that.', 'On it!', 'Heading there now.', 'Nice, keep going.', 'I\'m near the park.', 'Got it, boss.'];

  void sendMine(String text, void Function() refresh) {
    final t = text.trim();
    if (t.isEmpty) return;
    say('You', t);
    HapticFeedback.selectionClick();
    refresh();
    Future.delayed(Duration(milliseconds: 1500 + rnd.nextInt(2000)), () {
      if (!mounted || over) return;
      say('Leo', _replies[rnd.nextInt(_replies.length)]);
      refresh();
    });
  }

  Future<void> openRadio() async {
    final input = TextEditingController();
    await showModalBottomSheet(
      context: context,
      backgroundColor: HuntColors.surface,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        void refresh() {
          if (ctx.mounted) set(() {});
        }

        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: Column(children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Row(children: [
                  Text('Radio', style: display(28, weight: FontWeight.w900)),
                  Spacer(),
                  Text('Hunters channel · 2 on air', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700)),
                ]),
              ),
              Expanded(
                child: ListView(
                  reverse: true,
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                  children: [
                    for (final m in radio.reversed)
                      m.who.isEmpty
                          ? Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('${mmss(m.at)} · ${m.text}',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: HuntColors.danger, fontWeight: FontWeight.w800)),
                            )
                          : Align(
                              alignment: m.who == 'You' ? Alignment.centerRight : Alignment.centerLeft,
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                    crossAxisAlignment: m.who == 'You' ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                    children: [
                                      Text('${m.who} · ${mmss(m.at)}',
                                          style: TextStyle(
                                              color: HuntColors.muted, fontSize: 12.5, fontWeight: FontWeight.w700)),
                                      SizedBox(height: 4),
                                      Container(
                                        constraints: BoxConstraints(maxWidth: 280),
                                        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                        decoration: BoxDecoration(
                                            color: m.who == 'You' ? HuntColors.hunter : HuntColors.raised,
                                            borderRadius: BorderRadius.circular(18)),
                                        child: Text(m.text,
                                            style: TextStyle(
                                                fontSize: 16,
                                                color: m.who == 'You' ? HuntColors.onHunter : HuntColors.text)),
                                      ),
                                    ]),
                              ),
                            ),
                  ],
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final q in _quick)
                      Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: ActionChip(label: Text(q), onPressed: () => sendMine(q, refresh)),
                      ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (v) {
                          sendMine(v, refresh);
                          input.clear();
                        },
                        decoration: InputDecoration(hintText: 'Message your team'),
                      ),
                    ),
                    SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () {
                        sendMine(input.text, refresh);
                        input.clear();
                      },
                      icon: Icon(Icons.send_rounded),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> showOver() async {
    final caught = bots.where((b) => b.caught).length;
    final mine = radio.where((m) => m.text.startsWith('You tagged')).length;
    final clean = caught == bots.length;
    final r = await showModalBottomSheet<String>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: HuntColors.surface,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration:
                    BoxDecoration(color: HuntColors.danger.withOpacity(0.16), borderRadius: BorderRadius.circular(99)),
                child: Text('Game over · ${mmss(simMs)}',
                    style: TextStyle(color: HuntColors.danger, fontWeight: FontWeight.w800)),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: HuntColors.raised, borderRadius: BorderRadius.circular(99)),
                child: Text('You tagged $mine', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
            SizedBox(height: 18),
            Text(clean ? 'Clean sweep.' : 'They got away.', style: display(50, weight: FontWeight.w900, height: 1)),
            SizedBox(height: 12),
            Text(
                clean
                    ? 'Every single runner was tagged. Bragging rights: unlimited.'
                    : '${bots.length - caught} runner${bots.length - caught == 1 ? '' : 's'} made it to the end. Run it back?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(onPressed: () => Navigator.pop(ctx, 'again'), child: Text('Play again')),
            ),
            SizedBox(height: 8),
            Center(child: TextButton(onPressed: () => Navigator.pop(ctx, 'home'), child: Text('Back home'))),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    if (r == 'again') {
      reset();
    } else {
      Navigator.pop(context);
    }
  }
}
