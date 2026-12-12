import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../fx.dart';
import '../plans.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'result_screen.dart';

class GameScreen extends StatefulWidget {
  final String code;
  const GameScreen({super.key, required this.code});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final loc = LocationService.instance;
  StreamSubscription? _gSub, _pSub;
  Timer? _tick;
  Game? game;
  List<Player> players = [];
  int lastSlotSent = -1;
  int lastRadarHandled = 0;
  bool sending = false;
  bool finished = false;
  final lastEmote = <String, int>{};
  bool firstPlayers = true;
  bool wasCaught = false;
  int prevRadar = -1;
  int prevFreeze = -1;
  StreamSubscription? _shake;
  int lastShake = 0;
  bool emoteOpen = false;
  int countdownEnd = 0;

  Player? get me {
    for (final p in players) {
      if (p.uid == myUid) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    loc.ensurePermission().then((err) {
      if (err != null && mounted) toast(context, err);
      loc.start();
    });
    _gSub = gameRef(widget.code).snapshots().listen((s) {
      final d = s.data();
      if (d == null) return;
      setState(() => game = Game(widget.code, d));
      final g = game!;
      if (countdownEnd == 0 && g.startedAt > 0 && nowMs() - g.startedAt < 3500) {
        countdownEnd = g.startedAt + 4000;
      }
      if (lastRadarHandled == 0) lastRadarHandled = g.radarAt;
      final m = me;
      if (prevRadar >= 0 && g.radarAt > prevRadar && m != null && !m.isHunter && !m.caught) {
        showFx(context, 'RADAR!', icon: Icons.radar, color: HuntColors.danger, sub: 'Hunters just scanned everyone');
      }
      if (prevFreeze >= 0 && g.freezeUntil > prevFreeze && m != null && m.isHunter) {
        showFx(context, 'FROZEN!', icon: Icons.ac_unit, color: HuntColors.hider, sub: 'A hider froze your map for 1 min');
      }
      prevRadar = g.radarAt;
      prevFreeze = g.freezeUntil;
    });
    _pSub = playersRef(widget.code).snapshots().listen((s) {
      setState(() => players = s.docs.map((d) => Player(d.data())).toList());
      onPlayers();
    });
    _shake = userAccelerometerEventStream().listen((e) {
      final g = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
      final t = nowMs();
      if (g > 16 && t - lastShake > 1500 && !emoteOpen) {
        lastShake = t;
        HapticFeedback.mediumImpact();
        openEmotes();
      }
    }, onError: (_) {});
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => onTick());
  }

  void onPlayers() {
    final t = nowMs();
    for (final p in players) {
      final prev = lastEmote[p.uid];
      lastEmote[p.uid] = p.emoteMs;
      if (firstPlayers || prev == null) continue;
      if (p.emoteMs > prev && t - p.emoteMs < 15000 && p.emote.isNotEmpty) {
        showEmoteBanner(context, p.uid == myUid ? 'You' : p.name, p.emote,
            p.plan == 'vip' ? HuntColors.gold : (p.isHunter ? HuntColors.hunter : HuntColors.hider));
      }
    }
    final m = me;
    if (m != null) {
      if (!firstPlayers && m.caught && !wasCaught && m.d['left'] != true) {
        HapticFeedback.heavyImpact();
        showFx(context, 'CAUGHT!',
            icon: Icons.back_hand,
            color: HuntColors.danger,
            sub: m.isHunter ? 'You joined the hunters!' : 'You are now a spectator');
      }
      wasCaught = m.caught;
    }
    firstPlayers = false;
  }

  Future<void> openEmotes() async {
    final m = me;
    if (m == null || emoteOpen || !mounted) return;
    emoteOpen = true;
    final vip = m.plan == 'vip';
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: HuntColors.bg,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Send an emote', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const Text('Tip: shake your phone to open this', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in freeEmotes)
                ActionChip(label: Text(e), onPressed: () => Navigator.pop(ctx, e)),
              for (final e in vipEmotes)
                ActionChip(
                  avatar: Icon(vip ? Icons.star : Icons.lock, size: 16, color: HuntColors.gold),
                  label: Text(e, style: TextStyle(color: vip ? HuntColors.gold : HuntColors.muted)),
                  onPressed: vip ? () => Navigator.pop(ctx, e) : () => toast(ctx, 'VIP emote'),
                ),
            ]),
          ]),
        ),
      ),
    );
    emoteOpen = false;
    if (pick == null) return;
    try {
      await GameService.sendEmote(widget.code, pick);
    } catch (_) {}
  }

  Future<void> onTick() async {
    final g = game, m = me;
    if (!mounted || g == null) return;
    setState(() {});
    if (g.status == 'finished') return finish();
    if (m == null) return;
    final t = nowMs();

    // Host ends the game when time is up or every hider is caught.
    if (g.isHost) {
      final hidersLeft = players.where((p) => p.role == 'hider' && !p.caught).length;
      if (t >= g.endsAt || (players.isNotEmpty && hidersLeft == 0)) {
        await GameService.endGame(widget.code);
        return;
      }
    }

    if (sending) return;
    var pos = loc.last;
    if (pos == null || DateTime.now().difference(pos.timestamp).inSeconds > 40) {
      sending = true;
      try {
        pos = await loc.current();
      } catch (_) {}
      sending = false;
    }
    if (pos == null) return;
    final active = !m.caught || m.isHunter;
    if (!active) return;

    final slot = g.slotAt(t);
    final radarNow = !m.isHunter && g.radarAt > lastRadarHandled && t >= g.firstPingAt;
    if ((slot >= 0 && slot > lastSlotSent) || radarNow) {
      sending = true;
      try {
        await GameService.sendPing(widget.code, m, pos.latitude, pos.longitude);
        lastSlotSent = slot;
        lastRadarHandled = g.radarAt;
      } catch (_) {}
      sending = false;
    }
  }

  Future<void> finish() async {
    if (finished) return;
    finished = true;
    await loc.stop();
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ResultScreen(code: widget.code)));
  }

  Future<void> exitGame() async {
    final ok = await confirm(context, 'Exit the game?',
        'Your location will stop being shared. In an emergency, call 112 right away.');
    if (!ok) return;
    await playersRef(widget.code).doc(myUid).update({'caught': true, 'left': true});
    await userRef().set({'currentGame': FieldValue.delete()}, SetOptions(merge: true));
    await loc.stop();
    finished = true;
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _gSub?.cancel();
    _pSub?.cancel();
    _tick?.cancel();
    _shake?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = game, m = me;
    if (g == null || m == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final view = (m.isHunter || m.caught)
        ? HunterView(game: g, players: players, me: m, onExit: exitGame, spectator: !m.isHunter)
        : HiderView(game: g, players: players, me: m, onExit: exitGame);
    final cdLeft = countdownEnd - nowMs();
    return PopScope(
      canPop: false,
      child: Stack(children: [
        view,
        if (cdLeft > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                color: Colors.black.withOpacity(0.6),
                alignment: Alignment.center,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(cdLeft ~/ 1000),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.elasticOut,
                  builder: (_, v, __) => Transform.scale(
                    scale: 0.4 + 0.6 * v,
                    child: Text(cdLeft > 1000 ? '${cdLeft ~/ 1000}' : 'HUNT!',
                        style: TextStyle(
                          fontSize: cdLeft > 1000 ? 160 : 90,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 4,
                          color: m.isHunter ? const Color(0xFF4ADE9B) : const Color(0xFF7FA6FF),
                          shadows: const [Shadow(color: Colors.white38, blurRadius: 30)],
                        )),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 16,
          top: MediaQuery.of(context).padding.top + 124,
          child: FloatingActionButton.small(
            heroTag: 'emote',
            tooltip: 'Emotes',
            backgroundColor: HuntColors.surface,
            onPressed: openEmotes,
            child: const Icon(Icons.chat_bubble_outline, color: HuntColors.text),
          ),
        ),
      ]),
    );
  }
}

String agoText(int pingAt) {
  if (pingAt == 0) return 'not yet';
  final s = (nowMs() - pingAt) ~/ 1000;
  if (s < 60) return '${s}s ago';
  return '${s ~/ 60}m ago';
}

class _TopBar extends StatelessWidget {
  final Game game;
  final Color color;
  final VoidCallback onExit;
  const _TopBar({required this.game, required this.color, required this.onExit});

  @override
  Widget build(BuildContext context) {
    final t = nowMs();
    final headStart = t < game.firstPingAt;
    return Row(children: [
      Material(
        color: HuntColors.bg.withOpacity(0.92),
        borderRadius: BorderRadius.circular(14),
        child: IconButton(
          tooltip: 'Exit / SOS',
          onPressed: onExit,
          icon: const Icon(Icons.logout, color: HuntColors.danger),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: HuntColors.bg.withOpacity(0.92),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: HuntColors.line),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(headStart ? 'Head start ends in' : 'Next location ping',
                      style: const TextStyle(fontSize: 11, color: HuntColors.muted)),
                  Text(mmss(game.nextPingAt(t) - t),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
                ],
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text('Game ends in', style: TextStyle(fontSize: 11, color: HuntColors.muted)),
                Text(mmss(game.endsAt - t),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ],
            ),
          ]),
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- HUNTER

class HunterView extends StatefulWidget {
  final Game game;
  final List<Player> players;
  final Player me;
  final VoidCallback onExit;
  final bool spectator;
  const HunterView({
    super.key,
    required this.game,
    required this.players,
    required this.me,
    required this.onExit,
    this.spectator = false,
  });
  @override
  State<HunterView> createState() => _HunterViewState();
}

class _HunterViewState extends State<HunterView> {
  final map = MapController();
  final seenPing = <String, int>{};

  void fitAll(List<Player> hiders) {
    final pts = <LatLng>[
      for (final h in hiders)
        if (h.lat != null) LatLng(h.lat!, h.lng!),
    ];
    final me = LocationService.instance.last;
    if (me != null) pts.add(LatLng(me.latitude, me.longitude));
    if (pts.isEmpty) {
      toast(context, 'No hider has pinged yet');
      return;
    }
    if (pts.length == 1) {
      map.move(pts.first, 16);
      return;
    }
    map.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(60, 160, 60, 340)));
  }

  @override
  void didUpdateWidget(covariant HunterView old) {
    super.didUpdateWidget(old);
    // When a hider sends a new ping, bring everyone into view.
    var fresh = false;
    for (final h in widget.players.where((p) => p.role == 'hider' && !p.caught && p.lat != null)) {
      final prev = seenPing[h.uid];
      if (prev == null || h.pingAt > prev) fresh = true;
      seenPing[h.uid] = h.pingAt;
    }
    if (fresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fitAll(widget.players.where((p) => p.role == 'hider' && !p.caught).toList());
      });
    }
  }

  LatLng get startCenter {
    final g = widget.game;
    if (g.centerLat != null) return LatLng(g.centerLat!, g.centerLng!);
    final p = LocationService.instance.last;
    if (p != null) return LatLng(p.latitude, p.longitude);
    return const LatLng(28.6139, 77.2090);
  }

  Future<void> catchFlow(List<Player> hiders) async {
    if (hiders.isEmpty) return;
    final h = await showModalBottomSheet<Player>(
      context: context,
      backgroundColor: HuntColors.bg,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          const Text('Who did you catch?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final p in hiders)
            ListTile(
              leading: Avatar(p.initials, color: HuntColors.hider, bg: HuntColors.hiderSoft, photo: p.photo),
              title: Text(p.name),
              onTap: () => Navigator.pop(ctx, p),
            ),
        ]),
      ),
    );
    if (h == null || !mounted) return;
    final code = await askText(context, '${h.name}\'s catch code',
        'Ask ${h.name} for the 4-digit code on their screen', keyboard: TextInputType.number);
    if (code == null || !mounted) return;
    final err = await GameService.catchHider(widget.game.code, widget.game, h, code);
    if (!mounted) return;
    if (err != null) {
      toast(context, err);
    } else {
      HapticFeedback.heavyImpact();
      showFx(context, 'CAUGHT!', icon: Icons.gps_fixed, color: HuntColors.hunter, sub: '${h.name} · +120 XP');
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    final t = nowMs();
    final hiders = widget.players.where((p) => p.role == 'hider' && !p.caught).toList();
    final hunters = widget.players.where((p) => p.isHunter).toList();
    final frozen = !widget.spectator && g.freezeUntil > t;
    final myPos = LocationService.instance.last;
    final caughtCount = widget.players.where((p) => p.caught && !(p.d['left'] == true)).length;

    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(initialCenter: startCenter, initialZoom: 15),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.learnandearn.hunt',
              tileBuilder: darkModeTileBuilder,
            ),
            CircleLayer(circles: [
              if (g.centerLat != null)
                CircleMarker(
                  point: LatLng(g.centerLat!, g.centerLng!),
                  radius: g.zoneRadiusM(t),
                  useRadiusInMeter: true,
                  color: const Color(0xFF4FD6FF).withOpacity(0.06),
                  borderColor: const Color(0xFF4FD6FF).withOpacity(0.8),
                  borderStrokeWidth: 2,
                ),
              if (!frozen)
                for (final h in hiders)
                  if (h.lat != null)
                    CircleMarker(
                      point: LatLng(h.lat!, h.lng!),
                      radius: 60,
                      useRadiusInMeter: true,
                      color: const Color(0xFFFF4D6D).withOpacity(0.18),
                      borderColor: const Color(0xFFFF4D6D).withOpacity(0.8),
                      borderStrokeWidth: 1,
                    ),
            ]),
            MarkerLayer(markers: [
              if (!frozen)
                for (final h in hiders)
                  if (h.lat != null)
                    Marker(
                      point: LatLng(h.lat!, h.lng!),
                      width: 140,
                      height: 60,
                      child: _Pin(
                          label: '${h.name} · ${agoText(h.pingAt)}',
                          color: h.color != 0 ? Color(h.color) : const Color(0xFFFF4D6D)),
                    ),
              for (final p in hunters)
                if (p.lat != null && p.uid != myUid)
                  Marker(
                    point: LatLng(p.lat!, p.lng!),
                    width: 120,
                    height: 60,
                    child: _Pin(label: p.name, color: p.color != 0 ? Color(p.color) : const Color(0xFF4ADE9B)),
                  ),
              if (myPos != null)
                Marker(
                  point: LatLng(myPos.latitude, myPos.longitude),
                  width: 64,
                  height: 64,
                  child: Center(
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: const Color(0xFF4FD6FF),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [BoxShadow(color: const Color(0xFF4FD6FF).withOpacity(0.7), blurRadius: 18, spreadRadius: 6)],
                      ),
                    ),
                  ),
                ),
            ]),
            RichAttributionWidget(
              attributions: [TextSourceAttribution('OpenStreetMap contributors')],
            ),
          ],
        ),
        if (frozen)
          Positioned.fill(
            child: Container(
              color: HuntColors.bg.withOpacity(0.75),
              alignment: Alignment.center,
              child: Text('Map FROZEN!\nA hider used Freeze · ${mmss(g.freezeUntil - t)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800, color: HuntColors.hider)),
            ),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _TopBar(game: g, color: HuntColors.hider, onExit: widget.onExit),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: widget.spectator ? HuntColors.raised : HuntColors.hunter,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(widget.spectator ? 'YOU WERE CAUGHT · SPECTATOR' : 'YOU ARE A HUNTER',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: widget.spectator ? HuntColors.text : const Color(0xFF070915))),
              ),
            ]),
          ),
        ),
        Positioned(
          right: 16,
          bottom: widget.spectator ? 176 : 306,
          child: FloatingActionButton.small(
            heroTag: 'fit',
            tooltip: 'Show everyone',
            backgroundColor: HuntColors.surface,
            onPressed: () => fitAll(hiders),
            child: const Icon(Icons.zoom_out_map, color: HuntColors.text),
          ),
        ),
        Positioned(
          right: 16,
          bottom: widget.spectator ? 120 : 250,
          child: FloatingActionButton.small(
            heroTag: 'me',
            backgroundColor: HuntColors.surface,
            onPressed: () {
              final p = LocationService.instance.last;
              if (p != null) map.move(LatLng(p.latitude, p.longitude), 16);
            },
            child: const Icon(Icons.my_location, color: HuntColors.text),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            decoration: const BoxDecoration(
              color: HuntColors.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              border: Border(top: BorderSide(color: HuntColors.line)),
            ),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: Text('Hiders left: ${hiders.length}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  Text('$caughtCount caught',
                      style: const TextStyle(color: HuntColors.muted, fontSize: 13)),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 34,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final h in hiders)
                      GestureDetector(
                        onTap: h.lat == null ? null : () => map.move(LatLng(h.lat!, h.lng!), 17),
                        child: Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF4D6D).withOpacity(h.lat == null ? 0.06 : 0.16),
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(color: const Color(0xFFFF4D6D).withOpacity(h.lat == null ? 0.3 : 0.8)),
                          ),
                          child: Text(h.lat == null ? '${h.name} · waiting for GPS' : '${h.name} · ${agoText(h.pingAt)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ]),
                ),
                if (!widget.spectator) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                      child: PowerButton(
                        icon: Icons.radar,
                        label: 'Radar',
                        sub: 'reveal everyone now',
                        count: widget.me.power('radar'),
                        color: HuntColors.hunter,
                        onTap: () async {
                          final ok =
                              await GameService.usePower(g.code, widget.me, 'radar');
                          if (context.mounted) {
                            if (ok) {
                              showFx(context, 'RADAR', icon: Icons.radar, color: HuntColors.hunter, sub: 'Hider locations incoming');
                            } else {
                              toast(context, 'No Radar left');
                            }
                          }
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: hiders.isEmpty ? null : () => catchFlow(hiders),
                    child: const Text('I caught someone!'),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Pin extends StatelessWidget {
  final String label;
  final Color color;
  const _Pin({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: HuntColors.bg, width: 3),
        ),
      ),
      const SizedBox(height: 3),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: HuntColors.bg, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ),
    ]);
  }
}

// ---------------------------------------------------------------- HIDER

class HiderView extends StatelessWidget {
  final Game game;
  final List<Player> players;
  final Player me;
  final VoidCallback onExit;
  const HiderView({
    super.key,
    required this.game,
    required this.players,
    required this.me,
    required this.onExit,
  });

  /// Distance in metres to the closest hunter's last ping, or null.
  double? nearestHunter() {
    final p = LocationService.instance.last;
    if (p == null) return null;
    double? best;
    for (final h in players.where((x) => x.isHunter && x.lat != null)) {
      final d = Geolocator.distanceBetween(p.latitude, p.longitude, h.lat!, h.lng!);
      if (best == null || d < best) best = d;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final t = nowMs();
    final headStart = t < game.firstPingAt;
    final left = game.nextPingAt(t) - t;
    final progress = 1 - (left / (headStart ? game.headStartMin * 60000 : game.pingMs)).clamp(0.0, 1.0).toDouble();
    final near = nearestHunter();
    final alertM = me.title.contains('Rookie') || me.title.contains('Shadow') ? 300 : 400;
    final team = players.where((p) => p.team == me.team && p.uid != myUid).toList();

    Future<void> use(String key, String msg) async {
      final ok = await GameService.usePower(game.code, me, key);
      if (!context.mounted) return;
      if (ok) {
        final icon = key == 'ghost' ? Icons.blur_on : (key == 'decoy' ? Icons.scatter_plot : Icons.ac_unit);
        showFx(context, key.toUpperCase(), icon: icon, color: HuntColors.hider, sub: msg);
      } else {
        toast(context, 'This power-up is used up');
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFF070915),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _TopBar(game: game, color: HuntColors.hider, onExit: onExit),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                  color: HuntColors.hider, borderRadius: BorderRadius.circular(8)),
              child: const Text('YOU ARE A HIDER',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF070915))),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox(
                  width: 180,
                  height: 180,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 10,
                    color: HuntColors.hider,
                    backgroundColor: const Color(0xFF1A2440),
                  ),
                ),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(mmss(left),
                      style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
                  Text(headStart ? 'head start left' : 'until hunters see you',
                      style: const TextStyle(color: HuntColors.muted, fontSize: 12)),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              me.ghostNext
                  ? 'Ghost ON: next ping will be skipped'
                  : (me.decoyNext ? 'Decoy ON: next ping goes to a fake spot' : 'Keep moving, stay hidden'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 12),
          Builder(builder: (_) {
            final gps = LocationService.instance.last;
            final ok = gps != null;
            final c = ok ? const Color(0xFF4ADE9B) : HuntColors.danger;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: card(color: c.withOpacity(0.08), border: c.withOpacity(0.6)),
              child: Row(children: [
                Icon(ok ? Icons.gps_fixed : Icons.gps_off, color: c, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      ok
                          ? 'GPS OK · your last ping: ${agoText(me.pingAt)}'
                          : 'Waiting for GPS... keep Location ON and HUNT open',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
            );
          }),
          const SizedBox(height: 16),
          if (near != null && near < alertM)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: card(color: const Color(0xFF2A141C), border: const Color(0xFF6A3040)),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: HuntColors.danger),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('A hunter is within ${near.round()} m. Move now!',
                      style: const TextStyle(fontSize: 14)),
                ),
              ]),
            ),
          const SizedBox(height: 16),
          const Text('POWER-UPS',
              style: TextStyle(
                  color: HuntColors.muted, fontWeight: FontWeight.w600, letterSpacing: 1)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: PowerButton(
                icon: Icons.blur_on,
                label: 'Ghost',
                sub: '1 ping skip',
                count: me.power('ghost'),
                color: HuntColors.hider,
                onTap: me.ghostNext ? null : () => use('ghost', 'Ghost ON — your next ping won\'t be sent'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PowerButton(
                icon: Icons.scatter_plot,
                label: 'Decoy',
                sub: 'fake location',
                count: me.power('decoy'),
                color: HuntColors.hider,
                onTap: me.decoyNext ? null : () => use('decoy', 'Decoy ON — hunters will go the wrong way'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PowerButton(
                icon: Icons.ac_unit,
                label: 'Freeze',
                sub: '1 min map freeze',
                count: me.power('freeze'),
                color: HuntColors.hider,
                onTap: () => use('freeze', 'Hunters\' map frozen for 1 min!'),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: card(),
            child: Row(children: [
              const Expanded(
                child: Text('If you get caught, give the hunter this code:',
                    style: TextStyle(color: HuntColors.muted)),
              ),
              Text(me.catchCode,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 4)),
            ]),
          ),
          const SizedBox(height: 12),
          Text(
            team.isEmpty
                ? 'No one else on your team'
                : 'Team: ${team.map((p) => p.caught ? '${p.name} (caught)' : p.name).join(', ')}',
            style: const TextStyle(color: HuntColors.muted, fontSize: 13),
          ),
        ]),
      ),
    );
  }
}
