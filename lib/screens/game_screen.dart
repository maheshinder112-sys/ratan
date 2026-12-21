import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../prefs.dart';
import '../fx.dart';
import '../ui/fx.dart' show display;
import '../levels.dart';
import '../plans.dart';
import '../seasons.dart';
import '../services/game_service.dart';
import '../services/location_service.dart';
import '../services/notify.dart';
import '../services/route_service.dart';
import '../services/radio_service.dart';
import 'start_countdown.dart';
import 'game_hud.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_sheet.dart';
import 'qr_scan_screen.dart';
import 'result_screen.dart';
import 'safety.dart';
import 'subscription_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:vibration/vibration.dart';
import 'package:torch_light/torch_light.dart';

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
  int lastLive = 0;
  int lastDanger = 0;
  int sosSeen = 0;
  bool outside = false;
  bool headStartAlerted = false;
  int shrinkStep = 0;
  int shrinkWarned = 0;
  int flashSlot = -2; // last ping slot we flashed for
  bool torchOn = false;

  Future<void> toggleTorch() async {
    try {
      if (torchOn) {
        await TorchLight.disableTorch();
      } else {
        await TorchLight.enableTorch();
      }
      HapticFeedback.selectionClick();
      if (mounted) setState(() => torchOn = !torchOn);
    } catch (_) {
      if (mounted) toast(context, 'This phone has no torch we can use');
    }
  }
  int flashAt = 0;
  final seenPings = <String, int>{};
  final seenCaught = <String>{};
  String radioTried = '';

  Player? get me {
    for (final p in players) {
      if (p.uid == myUid) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    Notify.init();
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
        countdownEnd = g.startedAt + 3000;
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
      final sos = d['sos'];
      if (sos is Map && sos['uid'] != myUid) {
        final ms = ((sos['ms'] ?? 0) as num).toInt();
        if (ms > sosSeen && nowMs() - ms < 600000) {
          sosSeen = ms;
          HapticFeedback.heavyImpact();
          showSosAlert(context, sos);
        }
      }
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
    _tick = Timer.periodic(Duration(seconds: 1), (_) => onTick());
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
      for (final p in players) {
        // New ping from a hider: tell the hunters.
        if (p.role == 'hider' && !p.caught && p.lat != null) {
          final prev = seenPings[p.uid];
          seenPings[p.uid] = p.pingAt;
          if (!firstPlayers && m.isHunter && prev != null && p.pingAt > prev) {
            Notify.show('New ping', '${p.name} just showed up on the map');
          }
        }
        // Someone was tagged.
        if (p.caught && p.d['left'] != true && !seenCaught.contains(p.uid)) {
          seenCaught.add(p.uid);
          if (!firstPlayers && p.uid != myUid) Notify.show('Tagged!', '${p.name} was tagged');
        }
        // A hider said "I got tagged" by me: collect the XP.
        if (p.d['selfTag'] == true && p.d['caughtBy'] == myUid && p.d['tagCredited'] != true) {
          GameService.creditSelfTag(widget.code, p).then((_) {
            if (mounted) {
              HapticFeedback.heavyImpact();
              showFx(context, 'TAGGED!', icon: Icons.gps_fixed, color: HuntColors.hunter, sub: '${p.name} · +$xpCatch XP');
            }
          }).catchError((_) {});
        }
      }
      if (!firstPlayers && m.caught && !wasCaught && m.d['left'] != true) {
        Notify.show('You were tagged', m.isHunter ? 'You joined the hunters' : 'You are now a spectator');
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
    final pick = await showGlassSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Send an emote', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Tip: shake your phone to open this', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
            SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in freeEmotes)
                ActionChip(label: Text(e), onPressed: () => Navigator.pop(ctx, e)),
              for (final e in [...currentSeason.emotes, ...vipEmotes])
                ActionChip(
                  avatar: Icon(vip ? Icons.star : Icons.lock, size: 16, color: HuntColors.gold),
                  label: Text(e, style: TextStyle(color: vip ? HuntColors.gold : HuntColors.muted)),
                  onPressed: vip ? () => Navigator.pop(ctx, e) : () => toast(ctx, 'HUNT Pass emote'),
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
    joinRadio(g, m);

    if (!headStartAlerted && g.startedAt > 0 && t >= g.firstPingAt && t - g.firstPingAt < 60000) {
      headStartAlerted = true;
      HapticFeedback.heavyImpact();
      Notify.show('Head start is over', m.isHunter ? 'The hunt is on. Go!' : 'Hunters are coming. Stay hidden.');
    } else if (t >= g.firstPingAt) {
      headStartAlerted = true;
    }
    if (g.hasZone && g.startedAt > 0) {
      final next = g.nextShrinkAt(t);
      if (next > 0 && next - t < 60000 && shrinkWarned != next) {
        shrinkWarned = next;
        final r = g.radiusAfter(g.shrinkProgress(t).floorToDouble() + 1);
        Notify.show('Zone shrinks in 1 min', 'New size ${distText(r * 2)} across. Get inside.');
        HapticFeedback.mediumImpact();
        if (mounted) toast(context, 'Zone shrinks to ${distText(r * 2)} in 1 min');
      }
      final step = g.shrinkingStep(t);
      if (step > shrinkStep) {
        shrinkStep = step;
        HapticFeedback.heavyImpact();
        Notify.show('Zone is shrinking', 'Check the map and stay inside');
        if (mounted) {
          showFx(context, 'ZONE SHRINKING', icon: Icons.radar, color: HuntColors.danger, sub: 'Get inside the new circle');
        }
      }
    }

    // Imposter mode: host closes meetings and checks who has won.
    if (g.isHost && g.modeId == 'imposter') {
      final mt = g.d['meeting'];
      if (mt is Map && t >= ((mt['endsAt'] ?? 0) as num).toInt()) {
        await GameService.closeMeeting(widget.code, g, players);
        return;
      }
      final imp = g.d['imposterUid'];
      final crewLeft = players.where((p) => !p.caught && p.uid != imp).length;
      if (players.isNotEmpty && (t >= g.endsAt || crewLeft <= 1)) {
        await gameRef(widget.code).update({
          'status': 'finished',
          'endedAt': t,
          'winner': 'imposter',
          'endReason': crewLeft <= 1 ? 'The imposter tagged the crew' : 'Time ran out. The imposter got away',
        });
        return;
      }
    } else if (g.isHost) {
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
    if (g.startedAt > 0 && t >= g.startedAt) RoundStats.track(widget.code, pos.latitude, pos.longitude, t, g.startedAt);

    // Live position for teammates (and for hunters if I leave the zone).
    if (t - lastLive > 10000) {
      lastLive = t;
      GameService.sendLive(widget.code, pos.latitude, pos.longitude).catchError((_) {});
    }

    // Play-area check.
    if (g.hasZone && g.centerLat != null && g.startedAt > 0) {
      final dist = Geolocator.distanceBetween(pos.latitude, pos.longitude, g.centerLat!, g.centerLng!);
      final out = dist > g.zoneRadiusM(t);
      if (out && !outside) {
        outside = true;
        HapticFeedback.heavyImpact();
        GameService.setOutside(widget.code, t).catchError((_) {});
        Notify.show('Out of zone', m.isHunter ? 'Go back inside the play area' : 'Go back! In 30 s hunters can see you live');
        if (mounted) {
          showFx(context, 'OUT OF ZONE',
              icon: Icons.wrong_location_outlined,
              color: HuntColors.danger,
              sub: m.isHunter ? 'Go back inside the play area' : 'Go back! In 30 s hunters can see you live');
        }
      } else if (!out && outside) {
        outside = false;
        GameService.setOutside(widget.code, 0).catchError((_) {});
        if (mounted) toast(context, 'Back inside the zone');
      }
    }

    // Danger alert: a hunter is very close to me.
    if (!m.isHunter && !m.caught && t - lastDanger > 20000) {
      for (final h in players.where((x) => x.isHunter && x.liveLat != null && t - x.liveAt < 60000)) {
        final dd = Geolocator.distanceBetween(pos.latitude, pos.longitude, h.liveLat!, h.liveLng!);
        if (dd < 50) {
          lastDanger = t;
          HapticFeedback.heavyImpact();
          Future.delayed(Duration(milliseconds: 300), HapticFeedback.heavyImpact);
          Notify.show('Danger', 'A hunter is within 50 m');
          if (mounted) {
            showFx(context, 'DANGER',
                icon: Icons.warning_amber_rounded, color: HuntColors.danger, sub: 'A hunter is within 50 m');
          }
          break;
        }
      }
    }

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

  /// Team radio: hunters share one channel, each hider team has its own.
  void joinRadio(Game g, Player m) {
    if (g.modeId == 'imposter' || g.status != 'running' || finished || m.plan != 'vip') return;
    final ch = 'hunt_${widget.code}_${m.isHunter ? 'h' : 't${m.team}'}';
    if (ch == radioTried) return;
    radioTried = ch;
    TeamRadio.instance.join(ch, myUid).then((_) {
      if (mounted) setState(() {});
    });
  }

  String radioNames(Set<int> ids) {
    final names = [
      for (final p in players)
        if (ids.contains(TeamRadio.agoraUid(p.uid))) p.name
    ];
    return names.isEmpty ? 'Someone' : names.join(', ');
  }

  Future<void> finish() async {
    if (finished) return;
    finished = true;
    TeamRadio.instance.leave();
    await loc.stop();
    if (!mounted) return;
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ResultScreen(code: widget.code)));
  }

  Future<void> exitGame() async {
    final running = game?.status == 'running';
    final ok = running
        ? await confirmDanger(context,
            title: 'Leave this game?',
            body: 'You get 0 XP for this round and it won\'t count in your stats. '
                'You will count as out and your team plays on without you.\n\n'
                'In an emergency, use SOS or call 112.',
            yes: 'Leave anyway, 0 XP',
            no: 'Keep playing')
        : await confirm(context, 'Exit the game?', 'Your location will stop being shared.');
    if (!ok) return;
    await playersRef(widget.code).doc(myUid).update({'caught': true, 'left': true, 'awarded': true});
    if (running) {
      await userRef().set({'leftGames': FieldValue.increment(1)}, SetOptions(merge: true));
    }
    await userRef().set({'currentGame': FieldValue.delete()}, SetOptions(merge: true));
    await loc.stop();
    finished = true;
    TeamRadio.instance.leave();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _gSub?.cancel();
    _pSub?.cancel();
    _tick?.cancel();
    _shake?.cancel();
    TeamRadio.instance.leave();
    if (torchOn) TorchLight.disableTorch().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = game, m = me;
    if (g == null || m == null) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final Widget view = g.modeId == 'imposter'
        ? ImposterView(game: g, players: players, me: m, onExit: exitGame)
        : ((m.isHunter || m.caught)
            ? HunterView(game: g, players: players, me: m, onExit: exitGame, spectator: !m.isHunter)
            : HiderView(game: g, players: players, me: m, onExit: exitGame));
    final cdLeft = countdownEnd - nowMs();
    final slotNow = g.slotAt(nowMs());
    if (flashSlot == -2) {
      flashSlot = slotNow; // joined mid-game: no flash for the ping already out
    } else if (slotNow > flashSlot && g.modeId != 'imposter') {
      flashSlot = slotNow;
      flashAt = nowMs();
      HapticFeedback.heavyImpact();
    }
    final flashT = (nowMs() - flashAt) / 1000.0;
    return PopScope(
      canPop: false,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(children: [
        view,
        Positioned(
          right: 14,
          top: MediaQuery.of(context).padding.top + 184,
          child: Column(children: [
            GestureDetector(
              onTap: () => openSafetySheet(context, g, m),
              child: Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: HuntColors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withOpacity(0.85), width: 2),
                  boxShadow: [BoxShadow(color: HuntColors.danger.withOpacity(0.55), blurRadius: 16)],
                ),
                child: Text('SOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
              ),
            ),
            SizedBox(height: 10),
            Glass(
              radius: BorderRadius.circular(28),
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _RailButton(icon: Icons.forum_rounded, tip: 'Team chat', onTap: () => openTeamChat(context, widget.code, m)),
                _RailButton(icon: Icons.emoji_emotions_rounded, tip: 'Emotes', onTap: openEmotes),
                _RailButton(
                  icon: torchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                  tip: torchOn ? 'Torch off' : 'Torch on',
                  on: torchOn,
                  onTap: toggleTorch,
                ),
              ]),
            ),
            if (g.modeId != 'imposter') ...[
              SizedBox(height: 10),
              _RadioButton(pass: m.plan == 'vip', hunterSide: m.isHunter),
            ],
          ]),
        ),
        if (g.modeId != 'imposter')
          Positioned(
            right: 76,
            top: MediaQuery.of(context).padding.top + 184 + 50 + 10 + 3 * 48 + 8 + 14,
            child: ValueListenableBuilder<Set<int>>(
              valueListenable: TeamRadio.instance.talking,
              builder: (_, ids, __) => AnimatedSwitcher(
                duration: Duration(milliseconds: 200),
                child: ids.isEmpty
                    ? SizedBox.shrink()
                    : Glass(
                        key: ValueKey(ids.length),
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        radius: BorderRadius.circular(20),
                        border: Border.all(color: HuntColors.hunter),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.graphic_eq, size: 16, color: HuntColors.hunter),
                          SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: 160),
                            child: Text(radioNames(ids),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                        ]),
                      ),
              ),
            ),
          ),
        if (outside && !m.isHunter && !m.caught)
          Positioned(
            left: 16,
            right: 76,
            top: MediaQuery.of(context).padding.top + 184,
            child: Glass(
              padding: EdgeInsets.all(12),
              radius: BorderRadius.circular(16),
              tint: HuntColors.danger,
              opacity: 0.25,
              border: Border.all(color: HuntColors.danger),
              child: Text(
                  m.exposed ? 'Out of zone: hunters can see you LIVE. Go back!' : 'Out of zone! Go back before hunters see you',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        if (flashAt > 0 && flashT < 2)
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(flashAt),
              tween: Tween(begin: 0, end: 1.8),
              duration: Duration(milliseconds: 1800),
              builder: (_, v, __) => v >= 1.8 ? SizedBox.shrink() : PingFlash(t: v, hunter: m.isHunter || m.caught),
            ),
          ),
        if (cdLeft > -1700)
          Positioned.fill(child: StartCountdown(endMs: countdownEnd, hunter: m.isHunter)),
      ]),
      ),
    );
  }
}

String agoText(int pingAt) {
  if (pingAt == 0) return 'not yet';
  final s = (nowMs() - pingAt) ~/ 1000;
  if (s < 60) return '${s}s ago';
  return '${s ~/ 60}m ago';
}

class _RailButton extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool on;
  const _RailButton({required this.icon, required this.tip, required this.onTap, this.on = false});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: InkWell(
          customBorder: CircleBorder(),
          onTap: onTap,
          child: AnimatedContainer(
            duration: Duration(milliseconds: 200),
            width: 48,
            height: 48,
            margin: EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? HuntColors.hunter : Colors.transparent,
              boxShadow: on ? [BoxShadow(color: HuntColors.hunter.withOpacity(0.6), blurRadius: 14)] : null,
            ),
            child: Icon(icon, color: on ? HuntColors.onHunter : HuntColors.text, size: 23),
          ),
        ),
      );
}

/// "HUNTER" / "RUNNER" badge under the HUD.
class _RoleBadge extends StatelessWidget {
  final String label, sub;
  final IconData icon;
  final Color color;
  const _RoleBadge({required this.label, required this.sub, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Glass(
        radius: BorderRadius.circular(99),
        padding: EdgeInsets.fromLTRB(10, 7, 14, 7),
        border: Border.all(color: color.withOpacity(0.7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, boxShadow: [
              BoxShadow(color: color.withOpacity(0.6), blurRadius: 10),
            ]),
            child: Icon(icon, size: 14, color: HuntColors.bg),
          ),
          SizedBox(width: 8),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12.5, letterSpacing: 1.5)),
          if (sub.isNotEmpty) ...[
            SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 180),
              child: Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ],
        ]),
      );
}

class _TopBar extends StatelessWidget {
  final Game game;
  final Color color;
  final VoidCallback onExit;
  final List<Player> players;
  const _TopBar({required this.game, required this.color, required this.onExit, this.players = const []});

  @override
  Widget build(BuildContext context) => GameHud.of(game, players, accent: color, onExit: onExit);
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

class _HunterViewState extends State<HunterView> with SingleTickerProviderStateMixin {
  final map = MapController();
  final seenPing = <String, int>{};

  // Ping sonar: a wave leaves the hunters and reveals hiders as it reaches them.
  late final AnimationController wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  List<LatLng> waveFrom = [];
  Set<String> waveHiders = {};
  double waveMax = 400;
  static final _dist = Distance();

  @override
  void initState() {
    super.initState();
    for (final h in widget.players.where((p) => p.role == 'hider' && p.lat != null)) {
      seenPing[h.uid] = h.pingAt;
    }
  }

  @override
  void dispose() {
    wave.dispose();
    super.dispose();
  }

  void startWave(List<Player> fresh) {
    final from = <LatLng>[];
    final myPos = LocationService.instance.last;
    if (myPos != null && widget.me.isHunter) from.add(LatLng(myPos.latitude, myPos.longitude));
    for (final p in widget.players) {
      if (!p.isHunter || p.uid == myUid) continue;
      final la = p.liveLat ?? p.lat, ln = p.liveLng ?? p.lng;
      if (la != null && ln != null) from.add(LatLng(la, ln));
    }
    if (from.isEmpty) from.add(startCenter);
    var far = 0.0;
    for (final h in fresh) {
      final hp = LatLng(h.lat!, h.lng!);
      final d = from.map((c) => _dist.distance(c, hp)).reduce(min);
      far = max(far, d);
    }
    waveFrom = from;
    waveHiders = fresh.map((h) => h.uid).toSet();
    waveMax = max(300.0, far + 80);
    HapticFeedback.heavyImpact();
    wave.forward(from: 0);
  }

  /// How far the wave front has travelled, in metres.
  double get waveFront => waveMax * Curves.easeOutCubic.transform((wave.value * 1.15).clamp(0.0, 1.0));

  /// 0 = not reached yet, 1 = fully shown (with a small pop in between).
  double revealOf(Player h) {
    if (!wave.isAnimating || !waveHiders.contains(h.uid) || h.lat == null) return 1;
    final hp = LatLng(h.lat!, h.lng!);
    final d = waveFrom.map((c) => _dist.distance(c, hp)).reduce(min);
    return ((waveFront - d) / (waveMax * 0.12)).clamp(0.0, 1.0);
  }

  List<CircleMarker> waveCircles() {
    if (!wave.isAnimating) return const [];
    final a = HuntColors.hunter;
    return [
      for (final c in waveFrom)
        for (var k = 0; k < 3; k++)
          if (wave.value * 1.15 - k * 0.1 > 0 && wave.value * 1.15 - k * 0.1 < 1)
            CircleMarker(
              point: c,
              radius: waveMax * Curves.easeOutCubic.transform(wave.value * 1.15 - k * 0.1),
              useRadiusInMeter: true,
              color: k == 0 ? a.withOpacity(0.10 * (1 - wave.value)) : Colors.transparent,
              borderColor: a.withOpacity(0.9 * (1 - (wave.value * 1.15 - k * 0.1))),
              borderStrokeWidth: 3.0 - k,
            ),
    ];
  }
  WalkRoute? route;
  String? routeTo;
  bool routing = false;

  /// Tap a hider: draw the shortest walking route from me to their spot.
  Future<void> routeToHider(Player h, LatLng spot) async {
    final me = LocationService.instance.last;
    if (me == null) {
      toast(context, 'Waiting for your GPS');
      return;
    }
    if (routeTo == h.uid) {
      setState(() {
        route = null;
        routeTo = null;
      });
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => routing = true);
    final r = await WalkRoute.find(LatLng(me.latitude, me.longitude), spot);
    if (!mounted) return;
    setState(() {
      routing = false;
      route = r;
      routeTo = h.uid;
    });
    try {
      map.fitCamera(CameraFit.coordinates(coordinates: r.points, padding: const EdgeInsets.fromLTRB(60, 200, 60, 280)));
    } catch (_) {}
  }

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
    map.fitCamera(CameraFit.coordinates(coordinates: pts, padding: EdgeInsets.fromLTRB(60, 160, 60, 340)));
  }

  @override
  void didUpdateWidget(covariant HunterView old) {
    super.didUpdateWidget(old);
    // When a hider sends a new ping, bring everyone into view.
    var fresh = false;
    final freshOnes = <Player>[];
    for (final h in widget.players.where((p) => p.role == 'hider' && !p.caught && p.lat != null)) {
      final prev = seenPing[h.uid];
      if (prev == null || h.pingAt > prev) {
        fresh = true;
        freshOnes.add(h);
      }
      seenPing[h.uid] = h.pingAt;
    }
    if (freshOnes.isNotEmpty && !widget.spectator) startWave(freshOnes);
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
    return LatLng(28.6139, 77.2090);
  }

  Future<void> catchFlow(List<Player> hiders) async {
    if (hiders.isEmpty) return;
    final h = await showGlassSheet<Player>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: EdgeInsets.all(16), children: [
          Text('Who did you catch?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          SizedBox(height: 8),
          ListTile(
            leading: Icon(Icons.qr_code_scanner),
            title: Text('Scan their QR'),
            subtitle: Text('Fastest way'),
            onTap: () => Navigator.pop(ctx, Player({'uid': '__scan__'})),
          ),
          Divider(),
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
    if (h.uid == '__scan__') {
      final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => QrScanScreen()));
      if (raw == null || !mounted) return;
      final parts = raw.split('|');
      final target = parts.length == 4 && parts[1] == widget.game.code
          ? hiders.where((p) => p.uid == parts[2]).toList()
          : <Player>[];
      if (target.isEmpty) {
        toast(context, 'This QR is not from a hider in this game');
        return;
      }
      final err = await GameService.catchHider(widget.game.code, widget.game, target.first, parts[3]);
      if (!mounted) return;
      if (err != null) {
        toast(context, err);
      } else {
        HapticFeedback.heavyImpact();
        showFx(context, 'CAUGHT!', icon: Icons.gps_fixed, color: HuntColors.hunter, sub: '${target.first.name} · +120 XP');
      }
      return;
    }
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
        AnimatedBuilder(
          animation: wave,
          builder: (context, _) => FlutterMap(
          mapController: map,
          options: MapOptions(initialCenter: startCenter, initialZoom: 15),
          children: [
            mapTiles(),
            CircleLayer(circles: waveCircles()),
            CircleLayer(circles: [
              if (g.centerLat != null && g.hasZone)
                CircleMarker(
                  point: LatLng(g.centerLat!, g.centerLng!),
                  radius: g.zoneRadiusM(t),
                  useRadiusInMeter: true,
                  color: HuntColors.text.withOpacity(0.06),
                  borderColor: HuntColors.text.withOpacity(0.8),
                  borderStrokeWidth: 2,
                ),
              if (!frozen)
                for (final h in hiders)
                  if (h.lat != null && revealOf(h) > 0)
                    CircleMarker(
                      point: LatLng(h.lat!, h.lng!),
                      radius: 60,
                      useRadiusInMeter: true,
                      color: HuntColors.text.withOpacity(0.18),
                      borderColor: HuntColors.text.withOpacity(0.8),
                      borderStrokeWidth: 1,
                    ),
            ]),
            if (route != null)
              PolylineLayer(polylines: [
                Polyline(points: route!.points, strokeWidth: 9, color: Colors.black.withOpacity(0.35)),
                Polyline(
                  points: route!.points,
                  strokeWidth: 5,
                  color: HuntColors.hunter,
                  pattern: route!.straight ? StrokePattern.dashed(segments: const [12, 8]) : const StrokePattern.solid(),
                ),
              ]),
            MarkerLayer(markers: [
              if (!frozen)
                for (final h in hiders)
                  if (h.lat != null && revealOf(h) > 0)
                    Marker(
                      point: LatLng(h.lat!, h.lng!),
                      width: MapPin.width,
                      height: MapPin.h(40),
                      alignment: Alignment.topCenter,
                      child: GestureDetector(
                        onTap: () => routeToHider(h, LatLng(h.lat!, h.lng!)),
                        child: Transform.scale(
                          scale: Curves.easeOutBack.transform(revealOf(h)),
                          alignment: Alignment.bottomCenter,
                          child: MapPin(
                          name: h.name,
                          photo: h.photo,
                          sub: agoText(h.pingAt),
                          faded: nowMs() - h.pingAt > 90000,
                          ring: routeTo == h.uid ? HuntColors.hunter : (h.color != 0 ? Color(h.color) : HuntColors.text),
                          glow: routeTo == h.uid,
                        ),
                        ),
                      ),
                    ),
              for (final h in hiders)
                if (h.exposed && h.liveLat != null)
                  Marker(
                    point: LatLng(h.liveLat!, h.liveLng!),
                    width: MapPin.width,
                    height: MapPin.h(40),
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => routeToHider(h, LatLng(h.liveLat!, h.liveLng!)),
                      child: MapPin(name: h.name, photo: h.photo, sub: 'LIVE · out of zone', ring: HuntColors.danger, glow: true),
                    ),
                  ),
              for (final p in hunters)
                if ((p.liveLat ?? p.lat) != null && p.uid != myUid)
                  Marker(
                    point: LatLng(p.liveLat ?? p.lat!, p.liveLng ?? p.lng!),
                    width: MapPin.width,
                    height: MapPin.h(40),
                    alignment: Alignment.topCenter,
                    child: MapPin(
                        name: p.name,
                        photo: p.photo,
                        sub: 'hunter',
                        ring: p.color != 0 ? Color(p.color) : HuntColors.hunter),
                  ),
              if (myPos != null)
                Marker(
                  point: LatLng(myPos.latitude, myPos.longitude),
                  width: MapPin.width,
                  height: MapPin.h(48),
                  alignment: Alignment.topCenter,
                  child: MapPin(name: 'You', photo: widget.me.photo, ring: HuntColors.hunter, glow: true, size: 48),
                ),
            ]),
            RichAttributionWidget(
              attributions: [TextSourceAttribution('OpenStreetMap contributors')],
            ),
          ],
        ),
        ),
        if (routing || route != null)
          Positioned(
            left: 16,
            right: 76,
            top: MediaQuery.of(context).padding.top + 184,
            child: Glass(
              padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
              radius: BorderRadius.circular(14),
              border: Border.all(color: HuntColors.hunter),
              child: Row(children: [
                Icon(Icons.directions_walk, color: HuntColors.hunter, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    routing
                        ? 'Finding the shortest way...'
                        : '${widget.players.any((p) => p.uid == routeTo) ? widget.players.firstWhere((p) => p.uid == routeTo).name : 'Hider'} · '
                            '${distText(route!.metres)} · ~${max(1, (route!.seconds / 60).round())} min'
                            '${route!.straight ? ' (straight line)' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    route = null;
                    routeTo = null;
                  }),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ]),
            ),
          ),
        if (frozen)
          Positioned.fill(
            child: Container(
              color: HuntColors.bg.withOpacity(0.75),
              alignment: Alignment.center,
              child: Text('Map FROZEN!\nA hider used Freeze · ${mmss(g.freezeUntil - t)}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800, color: HuntColors.hider)),
            ),
          ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _TopBar(game: g, color: HuntColors.hunter, onExit: widget.onExit, players: widget.players),
              SizedBox(height: 10),
              widget.spectator
                  ? _RoleBadge(label: 'SPECTATOR', sub: 'You were tagged', icon: Icons.visibility_rounded, color: HuntColors.muted)
                  : _RoleBadge(label: 'HUNTER', sub: 'Find the runners', icon: Icons.gps_fixed_rounded, color: HuntColors.hunter),
            ]),
          ),
        ),
        Positioned(
          right: 16,
          bottom: widget.spectator ? 216 : 290,
          child: GlassFab(
            heroTag: 'fit',
            tooltip: 'Show everyone',
            backgroundColor: HuntColors.surface,
            onPressed: () => fitAll(hiders),
            child: Icon(Icons.zoom_out_map, color: HuntColors.text),
          ),
        ),
        Positioned(
          right: 16,
          bottom: widget.spectator ? 160 : 234,
          child: GlassFab(
            heroTag: 'me',
            backgroundColor: HuntColors.surface,
            onPressed: () {
              final p = LocationService.instance.last;
              if (p != null) map.move(LatLng(p.latitude, p.longitude), 16);
            },
            child: Icon(Icons.my_location, color: HuntColors.text),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Glass(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
            radius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: HuntColors.line)),
            tint: HuntColors.bg,
            opacity: 0.72,
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Builder(builder: (_) {
                  Player? best;
                  double bestD = double.infinity;
                  if (myPos != null) {
                    for (final h in hiders) {
                      final la = h.exposed ? h.liveLat : h.lat;
                      final lo = h.exposed ? h.liveLng : h.lng;
                      if (la == null || lo == null) continue;
                      final d = Geolocator.distanceBetween(myPos.latitude, myPos.longitude, la, lo);
                      if (d < bestD) {
                        bestD = d;
                        best = h;
                      }
                    }
                  }
                  final nb = best;
                  return Row(children: [
                    Text('RUNNERS', style: TextStyle(color: HuntColors.muted, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.6)),
                    SizedBox(width: 8),
                    Text('${hiders.length} left · $caughtCount tagged',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    Spacer(),
                    if (nb != null)
                      GestureDetector(
                        onTap: () => routeToHider(nb, LatLng(nb.exposed ? nb.liveLat! : nb.lat!, nb.exposed ? nb.liveLng! : nb.lng!)),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                              color: HuntColors.hunter.withOpacity(0.15), borderRadius: BorderRadius.circular(99)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.near_me_rounded, size: 14, color: HuntColors.hunter),
                            SizedBox(width: 4),
                            Text('${nb.name} ${distText(bestD)}',
                                style: TextStyle(color: HuntColors.hunter, fontWeight: FontWeight.w800, fontSize: 12.5)),
                          ]),
                        ),
                      ),
                  ]);
                }),
                SizedBox(height: 10),
                SizedBox(
                  height: 84,
                  child: hiders.isEmpty
                      ? Center(child: Text('Everyone is tagged!', style: TextStyle(fontWeight: FontWeight.w800)))
                      : ListView(scrollDirection: Axis.horizontal, children: [
                          for (final h in hiders)
                            GestureDetector(
                              onTap: h.lat == null ? null : () => map.move(LatLng(h.lat!, h.lng!), 17),
                              child: Container(
                                width: 66,
                                margin: EdgeInsets.only(right: 6),
                                child: Column(children: [
                                  Container(
                                    padding: EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: h.exposed
                                              ? HuntColors.danger
                                              : (h.lat == null ? HuntColors.line : HuntColors.text.withOpacity(0.8)),
                                          width: 2),
                                    ),
                                    child: Opacity(
                                      opacity: h.lat == null ? 0.5 : 1,
                                      child: Avatar(h.initials,
                                          photo: h.photo, color: HuntColors.text, bg: HuntColors.raised, size: 36),
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(h.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                  Text(h.exposed ? 'LIVE' : (h.lat == null ? 'no GPS' : agoText(h.pingAt)),
                                      maxLines: 1,
                                      style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: h.exposed ? HuntColors.danger : HuntColors.muted)),
                                ]),
                              ),
                            ),
                        ]),
                ),
                if (!widget.spectator) ...[
                  SizedBox(height: 12),
                  Row(children: [
                    SizedBox(
                      height: 56,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(0, 56),
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          side: BorderSide(color: HuntColors.hunter.withOpacity(widget.me.power('radar') > 0 ? 0.9 : 0.3)),
                        ),
                        onPressed: widget.me.power('radar') <= 0
                            ? null
                            : () async {
                                final ok = await GameService.usePower(g.code, widget.me, 'radar');
                                if (context.mounted) {
                                  if (ok) {
                                    showFx(context, 'RADAR', icon: Icons.radar, color: HuntColors.hunter, sub: 'Runner spots incoming');
                                  } else {
                                    toast(context, 'No Radar left');
                                  }
                                }
                              },
                        icon: Icon(Icons.radar, color: HuntColors.hunter),
                        label: Text('×${widget.me.power('radar')}',
                            style: TextStyle(fontWeight: FontWeight.w900, color: HuntColors.text)),
                      ),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton.icon(
                          onPressed: hiders.isEmpty ? null : () => catchFlow(hiders),
                          icon: Icon(Icons.back_hand_rounded),
                          label: FittedBox(child: Text('I caught someone')),
                        ),
                      ),
                    ),
                  ]),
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
      SizedBox(height: 3),
      Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: HuntColors.bg, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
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
    for (final h in players.where((x) => x.isHunter && (x.liveLat ?? x.lat) != null)) {
      final d = Geolocator.distanceBetween(p.latitude, p.longitude, h.liveLat ?? h.lat!, h.liveLng ?? h.lng!);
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

    Future<void> iGotTagged() async {
      final hunters = players.where((p) => p.isHunter).toList();
      final h = await showGlassSheet<Player>(
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(shrinkWrap: true, padding: EdgeInsets.all(16), children: [
            Text('Who tagged you?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 8),
            for (final p in hunters)
              ListTile(
                leading: Avatar(p.initials, photo: p.photo, color: HuntColors.hunter, bg: HuntColors.hunterSoft),
                title: Text(p.name),
                onTap: () => Navigator.pop(ctx, p),
              ),
          ]),
        ),
      );
      if (h == null || !context.mounted) return;
      if (!await confirm(context, 'Tagged by ${h.name}?', 'You will be out of this round.')) return;
      await GameService.selfTag(game.code, game, h.uid);
    }

    void showCode() => showGlassSheet<void>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Got tagged?', style: display(24, weight: FontWeight.w900)),
                SizedBox(height: 6),
                Text('Show this QR to the hunter, or tell them the code.',
                    textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted)),
                SizedBox(height: 16),
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: QrImageView(data: 'HUNT|${game.code}|${me.uid}|${me.catchCode}', size: 190, padding: EdgeInsets.zero),
                ),
                SizedBox(height: 14),
                Text(me.catchCode, style: display(34, weight: FontWeight.w900, letterSpacing: 8)),
              ]),
            ),
          ),
        );

    final gps = LocationService.instance.last;
    final danger = near != null && near < alertM;
    final status = me.ghostNext
        ? 'Ghost ON: your next ping is skipped'
        : (me.decoyNext ? 'Decoy ON: next ping goes to a fake spot' : (headStart ? 'Run and hide before time runs out' : 'Keep moving, stay hidden'));
    return Scaffold(
      backgroundColor: HuntColors.bg,
      body: Stack(children: [
        Positioned.fill(child: _HiderMap(game: game, players: players, me: me, full: true)),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _TopBar(game: game, color: HuntColors.hider, onExit: onExit, players: players),
              SizedBox(height: 10),
              _RoleBadge(
                label: 'RUNNER',
                sub: team.where((p) => !p.isHunter).isEmpty
                    ? 'Stay hidden'
                    : 'Team: ${team.where((p) => !p.isHunter).map((p) => p.name).join(', ')}',
                icon: Icons.directions_run_rounded,
                color: HuntColors.hider,
              ),
            ]),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Glass(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
            radius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: danger ? HuntColors.danger : HuntColors.line)),
            tint: HuntColors.bg,
            opacity: 0.74,
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (danger)
                  Container(
                    margin: EdgeInsets.only(bottom: 10),
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: HuntColors.danger.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: HuntColors.danger),
                    ),
                    child: Row(children: [
                      Icon(Icons.warning_amber_rounded, color: HuntColors.danger),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('A hunter is within ${distText(near ?? 0)}. Move now!',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(status, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                      SizedBox(height: 3),
                      Row(children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: gps != null ? const Color(0xFF3DD68C) : HuntColors.danger,
                            shape: BoxShape.circle,
                          ),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            gps != null ? 'GPS on · last ping ${agoText(me.pingAt)}' : 'Waiting for GPS. Keep Location on',
                            style: TextStyle(color: HuntColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                  SizedBox(width: 8),
                  SizedBox(
                    width: 54,
                    height: 54,
                    child: Stack(alignment: Alignment.center, children: [
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 5,
                        backgroundColor: HuntColors.line,
                        valueColor: AlwaysStoppedAnimation(HuntColors.hunter),
                      ),
                      Icon(Icons.radar, size: 22, color: HuntColors.hunter),
                    ]),
                  ),
                ]),
                SizedBox(height: 12),
                Row(children: [
                  for (final (key, icon, label, msg) in [
                    ('ghost', Icons.blur_on, 'Ghost', 'Ghost ON: your next ping won\'t be sent'),
                    ('decoy', Icons.scatter_plot, 'Decoy', 'Decoy ON: hunters will go the wrong way'),
                    ('freeze', Icons.ac_unit, 'Freeze', 'Hunters\' map frozen for 1 min!'),
                  ]) ...[
                    Expanded(
                      child: _PowerChip(
                        icon: icon,
                        label: label,
                        count: me.power(key),
                        armed: (key == 'ghost' && me.ghostNext) || (key == 'decoy' && me.decoyNext),
                        onTap: () => use(key, msg),
                      ),
                    ),
                    if (key != 'freeze') SizedBox(width: 8),
                  ],
                ]),
                SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: OutlinedButton.icon(
                        onPressed: iGotTagged,
                        style: OutlinedButton.styleFrom(minimumSize: Size(0, 54), padding: EdgeInsets.symmetric(horizontal: 12)),
                        icon: Icon(Icons.back_hand_outlined),
                        label: FittedBox(child: Text('I got tagged')),
                      ),
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: showCode,
                        style: ElevatedButton.styleFrom(minimumSize: Size(0, 54), padding: EdgeInsets.symmetric(horizontal: 12)),
                        icon: Icon(Icons.qr_code_2_rounded),
                        label: FittedBox(child: Text('My code ${me.catchCode}')),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Small power-up button for the runner panel.
class _PowerChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool armed;
  final VoidCallback onTap;
  const _PowerChip({required this.icon, required this.label, required this.count, required this.armed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final on = count > 0 && !armed;
    return Opacity(
      opacity: on || armed ? 1 : 0.4,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: on ? onTap : null,
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: armed ? HuntColors.hunter.withOpacity(0.18) : HuntColors.raised,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: armed ? HuntColors.hunter : HuntColors.line),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 19, color: armed ? HuntColors.hunter : HuntColors.text),
            SizedBox(width: 6),
            Text(armed ? 'ON' : '$label ×$count', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

/// Hider's own map: the zone, me, and my teammates live. Hunters never show.
class _HiderMap extends StatelessWidget {
  final Game game;
  final List<Player> players;
  final Player me;
  final bool full;
  const _HiderMap({required this.game, required this.players, required this.me, this.full = false});

  @override
  Widget build(BuildContext context) {
    final t = nowMs();
    final myPos = LocationService.instance.last;
    final center = myPos != null
        ? LatLng(myPos.latitude, myPos.longitude)
        : (game.centerLat != null ? LatLng(game.centerLat!, game.centerLng!) : LatLng(28.6139, 77.2090));
    final mates = players
        .where((p) => p.uid != myUid && !p.isHunter && !p.caught && p.team == me.team && p.liveLat != null)
        .toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(full ? 0 : 18),
      child: SizedBox(
        height: full ? double.infinity : 240,
        child: FlutterMap(
          options: MapOptions(initialCenter: center, initialZoom: full ? 16 : 15.5),
          children: [
            mapTiles(),
            if (game.hasZone && game.centerLat != null)
              CircleLayer(circles: [
                CircleMarker(
                  point: LatLng(game.centerLat!, game.centerLng!),
                  radius: game.zoneRadiusM(t),
                  useRadiusInMeter: true,
                  color: HuntColors.text.withOpacity(0.05),
                  borderColor: HuntColors.text.withOpacity(0.7),
                  borderStrokeWidth: 2,
                ),
              ]),
            MarkerLayer(markers: [
              for (final p in mates)
                Marker(
                  point: LatLng(p.liveLat!, p.liveLng!),
                  width: MapPin.width,
                  height: MapPin.h(40),
                  alignment: Alignment.topCenter,
                  child: MapPin(
                      name: p.name, photo: p.photo, sub: 'teammate', ring: p.color != 0 ? Color(p.color) : HuntColors.hider),
                ),
              if (myPos != null)
                Marker(
                  point: LatLng(myPos.latitude, myPos.longitude),
                  width: MapPin.width,
                  height: MapPin.h(48),
                  alignment: Alignment.topCenter,
                  child: MapPin(name: 'You', photo: me.photo, ring: HuntColors.hunter, glow: true, size: 48),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- IMPOSTER

/// Imposter mode: one secret tagger among the crew. Meetings to talk and vote.
class ImposterView extends StatefulWidget {
  final Game game;
  final List<Player> players;
  final Player me;
  final VoidCallback onExit;
  const ImposterView({super.key, required this.game, required this.players, required this.me, required this.onExit});
  @override
  State<ImposterView> createState() => _ImposterViewState();
}

class _ImposterViewState extends State<ImposterView> {
  final chat = TextEditingController();

  Game get g => widget.game;
  bool get iAmImp => g.d['imposterUid'] == myUid;
  Map? get meeting => g.d['meeting'] as Map?;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    if (m != null) return _meeting(m);
    final t = nowMs();
    final alive = widget.players.where((p) => !p.caught).toList();
    final out = widget.players.where((p) => p.caught).toList();
    final me = widget.me;
    final myPos = LocationService.instance.last;
    final centre = myPos != null
        ? LatLng(myPos.latitude, myPos.longitude)
        : (g.centerLat != null ? LatLng(g.centerLat!, g.centerLng!) : LatLng(30.9010, 75.8573));
    final last = g.d['lastMeeting'] as Map?;
    return Stack(children: [
      FlutterMap(
        options: MapOptions(initialCenter: centre, initialZoom: 15.6),
        children: [
          mapTiles(),
          if (g.hasZone && g.centerLat != null)
            CircleLayer(circles: [
              CircleMarker(
                point: LatLng(g.centerLat!, g.centerLng!),
                radius: g.zoneRadiusM(t),
                useRadiusInMeter: true,
                color: HuntColors.hunter.withOpacity(0.05),
                borderColor: HuntColors.hunter,
                borderStrokeWidth: 2,
              ),
            ]),
          MarkerLayer(markers: [
            for (final p in alive)
              if (p.uid != myUid && p.lat != null)
                Marker(
                  point: LatLng(p.lat!, p.lng!),
                  width: MapPin.width,
                  height: MapPin.h(40),
                  alignment: Alignment.topCenter,
                  child: MapPin(name: p.name, photo: p.photo, sub: agoText(p.pingAt), faded: t - p.pingAt > 90000),
                ),
            if (myPos != null)
              Marker(
                point: LatLng(myPos.latitude, myPos.longitude),
                width: MapPin.width,
                height: MapPin.h(48),
                alignment: Alignment.topCenter,
                child: MapPin(
                    name: 'You', photo: me.photo, ring: iAmImp ? HuntColors.danger : HuntColors.hunter, glow: true, size: 48),
              ),
          ]),
        ],
      ),
      SafeArea(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: Column(children: [
            _TopBar(game: g, color: iAmImp ? HuntColors.danger : HuntColors.hunter, onExit: widget.onExit, players: widget.players),
            if (last != null && last['out'] != null) ...[
              SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(10),
                decoration: card(),
                child: Text('${last['outName']} was voted out.', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        ),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(
          child: Glass(
            margin: EdgeInsets.all(12),
            padding: EdgeInsets.all(16),
            radius: BorderRadius.circular(22),
            border: iAmImp ? Border.all(color: HuntColors.danger.withOpacity(0.6)) : null,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(me.caught ? 'YOU ARE OUT' : (iAmImp ? 'YOU ARE THE IMPOSTER' : 'YOU ARE CREW'),
                  style: TextStyle(
                      color: iAmImp ? HuntColors.danger : HuntColors.hunter,
                      letterSpacing: 2,
                      fontSize: 12,
                      fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text(
                  me.caught
                      ? 'Watch the rest play out.'
                      : (iAmImp
                          ? 'Tag the crew in person. Don\'t get voted out.'
                          : 'Someone here is tagging people. Find them.'),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              SizedBox(height: 4),
              Text('${alive.length} still in · ${out.length} out',
                  style: TextStyle(color: HuntColors.muted)),
              if (!me.caught) ...[
                SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        if (!await confirm(context, 'Call a meeting?', 'Everyone stops, talks and votes for 75 seconds.')) return;
                        HapticFeedback.heavyImpact();
                        await GameService.callMeeting(g.code, g, me.name);
                      },
                      icon: Icon(Icons.campaign_outlined),
                      label: Text('Meeting'),
                    ),
                  ),
                  if (!iAmImp) ...[
                    SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          if (!await confirm(context, 'You got tagged?', 'You will be out. Your crew will know.')) return;
                          await GameService.selfTag(g.code, g, (g.d['imposterUid'] ?? '') as String);
                        },
                        icon: Icon(Icons.back_hand_outlined),
                        label: Text('I got tagged'),
                      ),
                    ),
                  ],
                ]),
              ],
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _meeting(Map m) {
    final t = nowMs();
    final n = (m['n'] as num).toInt();
    final left = max(0, ((m['endsAt'] as num).toInt() - t) ~/ 1000);
    final alive = widget.players.where((p) => !p.caught).toList();
    final outNow = widget.players.where((p) => p.caught && p.d['votedOut'] != true).toList();
    final myVote = (widget.me.d['vote'] is Map && (widget.me.d['vote']['n'] as num?)?.toInt() == n)
        ? widget.me.d['vote']['t'] as String
        : null;
    final votes = <String, List<String>>{};
    for (final p in alive) {
      final v = p.d['vote'];
      if (v is Map && (v['n'] as num?)?.toInt() == n) (votes[v['t'] as String] ??= []).add(p.name);
    }
    final voted = votes.values.fold<int>(0, (a, b) => a + b.length);

    Widget choice(String id, String label) {
      final mine = myVote == id;
      final who = votes[id] ?? [];
      return GestureDetector(
        onTap: widget.me.caught
            ? null
            : () {
                HapticFeedback.selectionClick();
                GameService.vote(g.code, n, id);
              },
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: mine ? HuntColors.text : HuntColors.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, color: mine ? HuntColors.bg : HuntColors.text)),
                if (who.isNotEmpty)
                  Text(who.join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: mine ? HuntColors.bg : HuntColors.muted)),
              ]),
            ),
            Text('${who.length}', style: TextStyle(fontWeight: FontWeight.w800, color: mine ? HuntColors.bg : HuntColors.muted)),
          ]),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: HuntColors.text, borderRadius: BorderRadius.circular(20)),
              child: Text('MEETING', style: TextStyle(color: HuntColors.bg, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
            Spacer(),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: HuntColors.danger, borderRadius: BorderRadius.circular(20)),
              child: Text('0:${left.toString().padLeft(2, '0')}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
          SizedBox(height: 10),
          Text('${m['byName']} called a meeting', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          Text('Stay where you are. Talk it out, then vote.', style: TextStyle(color: HuntColors.muted)),
          if (outNow.isNotEmpty) ...[
            SizedBox(height: 10),
            Container(
              padding: EdgeInsets.all(10),
              decoration: card(color: HuntColors.danger.withOpacity(0.1), border: HuntColors.danger.withOpacity(0.5)),
              child: Text('Tagged so far: ${outNow.map((p) => p.name).join(', ')}',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
          SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: chatRef(g.code).orderBy('ms', descending: true).limit(60).snapshots(),
              builder: (context, snap) {
                final msgs = (snap.data?.docs ?? []).map((d) => d.data()).where((x) => x['meeting'] == n).toList();
                if (msgs.isEmpty) {
                  return Center(child: Text('Say where you were.', style: TextStyle(color: HuntColors.muted)));
                }
                return ListView.builder(
                  reverse: true,
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final x = msgs[i];
                    final mine = x['uid'] == myUid;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: EdgeInsets.symmetric(vertical: 3),
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        constraints: BoxConstraints(maxWidth: 270),
                        decoration: BoxDecoration(
                          color: mine ? HuntColors.text : HuntColors.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (!mine) Text('${x['name']}', style: TextStyle(fontSize: 11, color: HuntColors.muted)),
                          Text('${x['text']}', style: TextStyle(color: mine ? HuntColors.bg : HuntColors.text)),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (!widget.me.caught)
            Row(children: [
              Expanded(
                child: TextField(
                  controller: chat,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(hintText: 'Message everyone', isDense: true),
                  onSubmitted: (v) => _send(v, n),
                ),
              ),
              IconButton(onPressed: () => _send(chat.text, n), icon: Icon(Icons.send)),
            ]),
          SizedBox(height: 8),
          Row(children: [
            Text('Who is the imposter?', style: TextStyle(fontWeight: FontWeight.w700)),
            Spacer(),
            Text('$voted of ${alive.length} voted', style: TextStyle(color: HuntColors.muted, fontSize: 12)),
          ]),
          SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 3.2,
            children: [
              for (final p in alive) choice(p.uid, p.uid == myUid ? '${p.name} (you)' : p.name),
              choice('skip', 'Skip vote'),
            ],
          ),
          SizedBox(height: 6),
          Text('Most votes is out. A tie puts nobody out.',
              textAlign: TextAlign.center, style: TextStyle(color: HuntColors.muted, fontSize: 11)),
        ]),
      ),
    );
  }

  Future<void> _send(String text, int n) async {
    if (text.trim().isEmpty) return;
    chat.clear();
    try {
      await chatRef(g.code).add({
        'uid': myUid,
        'name': widget.me.name,
        'team': 0,
        'role': 'all',
        'meeting': n,
        'text': text.trim(),
        'ms': nowMs(),
      });
    } catch (_) {}
  }
}


/// Hold to talk to your team. The small button under it mutes incoming voice
/// (handy when you are hiding close to a hunter).
class _RadioButton extends StatelessWidget {
  final bool pass;
  final bool hunterSide;
  const _RadioButton({required this.pass, this.hunterSide = true});

  @override
  Widget build(BuildContext context) {
    final r = TeamRadio.instance;
    if (!pass) {
      return Column(children: [
        GestureDetector(
          onTap: () async {
            final go = await confirm(context, 'Team radio is a Pass feature',
                'Get the HUNT Pass to talk to your team with the walkie-talkie.');
            if (go && context.mounted) {
              Navigator.push(context, MaterialPageRoute(builder: (_) => SubscriptionScreen()));
            }
          },
          child: Glass(
            width: 48,
            height: 48,
            shape: BoxShape.circle,
            alignment: Alignment.center,
            child: Stack(clipBehavior: Clip.none, children: [
              Icon(Icons.settings_voice_outlined, color: HuntColors.muted),
              Positioned(right: -8, bottom: -6, child: Icon(Icons.lock, size: 14, color: HuntColors.text)),
            ]),
          ),
        ),
        SizedBox(height: 2),
        Text('PASS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: HuntColors.muted)),
      ]);
    }
    return Column(children: [
      ValueListenableBuilder<bool>(
        valueListenable: r.ready,
        builder: (_, ready, __) => ValueListenableBuilder<bool>(
          valueListenable: r.talkingMe,
          builder: (_, on, __) => Listener(
            onPointerDown: (_) {
              if (!ready) {
                toast(context, r.error ?? 'Radio is connecting...');
                return;
              }
              HapticFeedback.mediumImpact();
              r.talk(true);
            },
            onPointerUp: (_) {
              if (on || r.talkingMe.value) HapticFeedback.lightImpact();
              r.talk(false);
            },
            onPointerCancel: (_) => r.talk(false),
            child: AnimatedContainer(
              duration: Duration(milliseconds: 150),
              width: on ? 58 : 48,
              height: on ? 58 : 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? HuntColors.hunter : HuntColors.surface.withOpacity(Prefs.glass ? 0.6 : 1),
                border: Border.all(color: ready ? HuntColors.hunter : HuntColors.line, width: 2),
                boxShadow: on
                    ? [BoxShadow(color: HuntColors.hunter.withOpacity(0.6), blurRadius: 18, spreadRadius: 2)]
                    : [BoxShadow(color: Colors.black26, blurRadius: 6)],
              ),
              child: Icon(on ? Icons.mic : Icons.settings_voice_outlined,
                  color: on ? HuntColors.onHunter : (ready ? HuntColors.text : HuntColors.muted)),
            ),
          ),
        ),
      ),
      SizedBox(height: 2),
      Text(hunterSide ? 'HUNTERS' : 'HIDERS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: HuntColors.muted)),
      SizedBox(height: 4),
      ValueListenableBuilder<bool>(
        valueListenable: r.speakerOn,
        builder: (_, sp, __) => GestureDetector(
          onTap: () {
            r.toggleSpeaker();
            toast(context, sp ? 'Radio muted. You will not hear your team.' : 'Radio sound on');
          },
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: HuntColors.surface,
              border: Border.all(color: HuntColors.line),
            ),
            child: Icon(sp ? Icons.volume_up : Icons.volume_off, size: 16,
                color: sp ? HuntColors.text : HuntColors.danger),
          ),
        ),
      ),
    ]);
  }
}


/// Hider's phone buzzes while a hunter is close: slow at the edge of the
/// alert range, fast when the hunter is right next to you.
class ProximityBuzz extends StatefulWidget {
  final double? near;
  final double alertM;
  const ProximityBuzz({super.key, required this.near, required this.alertM});
  @override
  State<ProximityBuzz> createState() => _ProximityBuzzState();
}

class _ProximityBuzzState extends State<ProximityBuzz> {
  Timer? t;
  bool? canVibrate;

  @override
  void initState() {
    super.initState();
    Vibration.hasVibrator().then((v) => canVibrate = v == true).catchError((_) => canVibrate = false);
    loop();
  }

  void loop() {
    final n = widget.near;
    var next = 1000;
    if (n != null && n < widget.alertM) {
      final k = ((n - 25) / (widget.alertM - 25)).clamp(0.0, 1.0); // 0 = very close
      final strong = k < 0.35;
      try {
        if (canVibrate == true) {
          Vibration.vibrate(pattern: strong ? [0, 110, 90, 70] : [0, 60]);
        } else {
          HapticFeedback.heavyImpact();
        }
      } catch (_) {
        HapticFeedback.heavyImpact();
      }
      next = (350 + 1850 * k).round();
    }
    t = Timer(Duration(milliseconds: next), () {
      if (mounted) loop();
    });
  }

  @override
  void dispose() {
    t?.cancel();
    try {
      Vibration.cancel();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.shrink();
}
