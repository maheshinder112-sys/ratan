import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../levels.dart';
import '../plans.dart';
import '../seasons.dart';
import '../live_ops.dart';

final _db = FirebaseFirestore.instance;

/// Set only by screenshot tests, which run without Firebase.
String? debugMyUid;

String get myUid => debugMyUid ?? FirebaseAuth.instance.currentUser!.uid;

/// My uid, or '' when signed out.
String get myUidOrEmpty {
  if (debugMyUid != null) return debugMyUid!;
  try {
    return FirebaseAuth.instance.currentUser?.uid ?? '';
  } catch (_) {
    return '';
  }
}

DocumentReference<Map<String, dynamic>> userRef([String? uid]) =>
    _db.collection('users').doc(uid ?? myUid);
DocumentReference<Map<String, dynamic>> gameRef(String code) =>
    _db.collection('games').doc(code);
CollectionReference<Map<String, dynamic>> playersRef(String code) =>
    gameRef(code).collection('players');

int nowMs() => DateTime.now().millisecondsSinceEpoch;

CollectionReference<Map<String, dynamic>> chatRef(String code) =>
    gameRef(code).collection('chat');
CollectionReference<Map<String, dynamic>> get invitesRef => _db.collection('invites');
CollectionReference<Map<String, dynamic>> friendsRef([String? uid]) =>
    userRef(uid).collection('friends');

/// Week id like 2026w50 (resets every Monday).
String weekKey([DateTime? d]) {
  final n = d ?? DateTime.now();
  final monday = DateTime(n.year, n.month, n.day).subtract(Duration(days: n.weekday - 1));
  final jan1 = DateTime(monday.year, 1, 1);
  final w = monday.difference(jan1).inDays ~/ 7 + 1;
  return '${monday.year}w$w';
}

/// Leaderboard season = the current festival season (see seasons.dart).
String seasonKey([DateTime? d]) => seasonPassId(d);

/// Fields that add XP to this month's season score.
/// City War: the city is cut into ~1 km squares.
String cellId(double lat, double lng) => 'c_${(lat * 100).floor()}_${(lng * 100).floor()}';

Map<String, dynamic> seasonXp(int xp) => {'s_${seasonKey()}': FieldValue.increment(xp)};

String friendCodeFor(String uid) => uid.substring(0, 6).toUpperCase();

class GameMode {
  final String id;
  final String name;
  final String info;
  final int pingSec;
  const GameMode(this.id, this.name, this.info, this.pingSec);
}

const gameModes = [
  GameMode('classic', 'Classic', 'Location ping every 3 min. The standard game.', 180),
  GameMode('zone', 'Shrinking Zone', 'The play area shrinks over time.', 180),
  GameMode('night', 'Night Hunt', 'Ping every 5 min. Made for night games.', 300),
  GameMode('infection', 'Infection', 'Caught hiders join the hunters.', 180),
  GameMode('imposter', 'Imposter', 'One of you is secretly tagging the rest. Find them.', 180),
];

/// Distance, speed and hiding time for the round on this phone.
class RoundStats {
  static String code = '';
  static double distM = 0, topKmh = 0;
  static double? _la, _lo;
  static int _t = 0;

  /// My route this round: [seconds since start, lat, lng, ...], one point
  /// every 15 m or 20 s. Saved with my result so the round history can
  /// show where everyone went.
  static final path = <num>[];
  static int startMs = 0;
  static int _pt = 0;
  static double? _pla, _plo;

  static void _sample(double la, double lo, int t) {
    final moved = _pla == null ? 999.0 : metres(_pla!, _plo!, la, lo);
    if (moved < 15 && t - _pt < 20000) return;
    if (moved < 4 && _pla != null) return;
    path.addAll([((t - startMs) / 1000).round(), double.parse(la.toStringAsFixed(5)), double.parse(lo.toStringAsFixed(5))]);
    _pt = t;
    _pla = la;
    _plo = lo;
  }

  static double metres(double la1, double lo1, double la2, double lo2) {
    const r = 6371000.0;
    final p1 = la1 * pi / 180, p2 = la2 * pi / 180;
    final dp = (la2 - la1) * pi / 180, dl = (lo2 - lo1) * pi / 180;
    final a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2);
    return 2 * r * atan2(sqrt(a), sqrt(1 - a));
  }

  static void track(String c, double la, double lo, int t, [int start = 0]) {
    if (c != code) {
      code = c;
      distM = 0;
      topKmh = 0;
      _la = null;
      path.clear();
      _pla = null;
      _pt = 0;
      startMs = start;
    }
    if (path.length < 3 * 600) _sample(la, lo, t);
    if (_la != null) {
      final d = metres(_la!, _lo!, la, lo);
      final dt = (t - _t) / 1000;
      if (d < 4 || dt <= 0) return; // GPS noise: keep the last point
      final kmh = d / dt * 3.6;
      if (kmh < 45) {
        distM += d;
        if (dt >= 3 && kmh > topKmh) topKmh = kmh;
      }
    }
    _la = la;
    _lo = lo;
    _t = t;
  }
}

GameMode modeById(String? id) =>
    gameModes.firstWhere((m) => m.id == id, orElse: () => gameModes.first);

class Game {
  final String code;
  final Map<String, dynamic> d;
  Game(this.code, this.d);

  String get hostId => d['hostId'] ?? '';
  String get status => d['status'] ?? 'lobby';
  String get modeId => d['mode'] ?? 'classic';
  GameMode get mode => modeById(modeId);
  int get pingMs => ((d['pingSec'] ?? 180) as num).toInt() * 1000;
  bool get pingsOff => pingMs <= 0;
  bool get hasZone => zoneKm > 0;
  /// How much of the zone is gone by the last shrink (0.4 = ends at 60 %).
  double get shrink => modeId == 'zone' ? max(0.65, ((d['shrink'] ?? 0.65) as num).toDouble()) : 0.4;
  int get durationMin => ((d['durationMin'] ?? 60) as num).toInt();
  int get headStartMin => ((d['headStartMin'] ?? 5) as num).toInt();
  double get zoneKm => ((d['zoneKm'] ?? 1.5) as num).toDouble();
  int get startedAt => ((d['startedAt'] ?? 0) as num).toInt();
  int get endsAt => ((d['endsAt'] ?? 0) as num).toInt();
  int get radarAt => ((d['radarAt'] ?? 0) as num).toInt();
  int get freezeUntil => ((d['freezeUntil'] ?? 0) as num).toInt();
  double? get centerLat => (d['centerLat'] as num?)?.toDouble();
  double? get centerLng => (d['centerLng'] as num?)?.toDouble();
  List<Map<String, dynamic>> get teams =>
      List<Map<String, dynamic>>.from((d['teams'] ?? []) as List);
  bool get isHost => hostId == myUid;
  String get roomName => (d['roomName'] ?? '') as String;
  String get hostPlan => (d['hostPlan'] ?? 'free') as String;

  /// First location ping happens after the head start.
  int get firstPingAt => startedAt + headStartMin * 60000;

  /// Index of the latest ping slot that has started, or -1 during head start.
  int slotAt(int t) => (t < firstPingAt || pingsOff) ? -1 : (t - firstPingAt) ~/ pingMs;

  int nextPingAt(int t) {
    if (t < firstPingAt) return firstPingAt;
    if (pingsOff) return endsAt;
    return firstPingAt + (slotAt(t) + 1) * pingMs;
  }

  // ---- Zone shrink: in steps after the head start; each step closes in over 1 minute.
  static const shrinkMoveMs = 60000;
  int get shrinkSteps => modeId == 'zone' ? 6 : 4;
  int get shrinkEveryMs {
    final playMs = endsAt - firstPingAt;
    return max(120000, playMs ~/ (shrinkSteps + 1));
  }

  /// When shrink step k (1-based) starts closing in.
  int shrinkStartAt(int k) => firstPingAt + k * shrinkEveryMs;

  /// Steps that have fully finished, plus how far the current one has closed (0..1).
  double shrinkProgress(int t) {
    if (startedAt == 0 || !hasZone) return 0;
    var done = 0.0;
    for (var k = 1; k <= shrinkSteps; k++) {
      final s = shrinkStartAt(k);
      if (t <= s) break;
      done += ((t - s) / shrinkMoveMs).clamp(0.0, 1.0);
    }
    return done;
  }

  /// Zone radius (metres) after [steps] shrinks.
  double radiusAfter(double steps) => zoneKm * 1000 * (1 - shrink * steps / shrinkSteps);

  /// Current zone radius in metres.
  double zoneRadiusM(int t) => radiusAfter(shrinkProgress(t));

  /// Next shrink start after [t], or 0 when there are no more.
  int nextShrinkAt(int t) {
    for (var k = 1; k <= shrinkSteps; k++) {
      final s = shrinkStartAt(k);
      if (s > t && s < endsAt) return s;
    }
    return 0;
  }

  /// The shrink step happening right now (1-based), or 0.
  int shrinkingStep(int t) {
    for (var k = 1; k <= shrinkSteps; k++) {
      final s = shrinkStartAt(k);
      if (t > s && t < s + shrinkMoveMs) return k;
    }
    return 0;
  }
}

class Player {
  final Map<String, dynamic> d;
  Player(this.d);
  String get uid => d['uid'] ?? '';
  String get name => d['name'] ?? 'Player';
  int get team => ((d['team'] ?? 0) as num).toInt();
  String get role => d['role'] ?? 'hider';
  bool get isHunter => role == 'hunter';
  bool get caught => d['caught'] == true;
  double? get lat => (d['lat'] as num?)?.toDouble();
  double? get lng => (d['lng'] as num?)?.toDouble();
  int get pingAt => ((d['pingAt'] ?? 0) as num).toInt();
  String get title => d['title'] ?? '';
  String get catchCode => d['catchCode'] ?? '';
  String get photo => d['photo'] ?? '';
  String get plan => d['plan'] ?? 'free';
  int get color => ((d['color'] ?? 0) as num).toInt();
  String get emote => (d['emote'] ?? '') as String;
  int get emoteMs => ((d['emoteMs'] ?? 0) as num).toInt();
  bool get ghostNext => d['ghostNext'] == true;
  bool get decoyNext => d['decoyNext'] == true;
  double? get liveLat => (d['liveLat'] as num?)?.toDouble();
  double? get liveLng => (d['liveLng'] as num?)?.toDouble();
  int get liveAt => ((d['liveAt'] ?? 0) as num).toInt();
  int get outSince => ((d['outSince'] ?? 0) as num).toInt();
  /// Outside the zone for more than 30 s: hunters can see this hider live.
  bool get exposed => outSince > 0 && nowMs() - outSince > 30000;
  int power(String k) => ((d['p_$k'] ?? 0) as num).toInt();
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, min(2, parts.first.length)).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

class GameService {
  static final _rnd = Random();

  static Future<void> ensureUser(String name) async {
    final ref = userRef();
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) {
        tx.set(ref, {
          'name': name,
          'hunterXp': 0,
          'hiderXp': 0,
          'games': 0,
          'catches': 0,
          'survived': 0,
          'friendCode': friendCodeFor(myUid),
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else if (snap.data()?['friendCode'] == null) {
        tx.update(ref, {'friendCode': friendCodeFor(myUid)});
      }
    });
  }

  static Future<void> setName(String name) =>
      userRef().set({'name': name}, SetOptions(merge: true));

  static String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(6, (_) => chars[_rnd.nextInt(chars.length)]).join();
  }

  static Future<String> createGame({
    required String modeId,
    required int durationMin,
    required int headStartMin,
    required double zoneKm,
    int? pingSec,
    double shrink = 0,
    String roomName = '',
    String hostPlan = 'free',
  }) async {
    final mode = modeById(modeId);
    String code = _newCode();
    for (var i = 0; i < 5; i++) {
      if (!(await gameRef(code).get()).exists) break;
      code = _newCode();
    }
    await gameRef(code).set({
      'code': code,
      'hostId': myUid,
      'status': 'lobby',
      'mode': mode.id,
      'pingSec': pingSec ?? mode.pingSec,
      'shrink': shrink,
      'roomName': roomName,
      'hostPlan': hostPlan,
      'durationMin': durationMin,
      'headStartMin': headStartMin,
      'zoneKm': zoneKm,
      'teams': mode.id == 'imposter'
          ? [
              {'name': 'Crew', 'role': 'hider'},
            ]
          : [
              {'name': 'Hunters', 'role': 'hunter'},
              {'name': 'Hiders', 'role': 'hider'},
            ],
      'createdAt': FieldValue.serverTimestamp(),
      // Firestore TTL policy on this field deletes the game after 7 days.
      'expireAt': Timestamp.fromMillisecondsSinceEpoch(nowMs() + 7 * 86400000),
    });
    await joinGame(code, team: 0);
    return code;
  }

  // ------------------------------------------------------------ IMPOSTER

  /// Any player still in can call a meeting. 75 seconds to talk and vote.
  static Future<void> callMeeting(String code, Game g, String byName, {String? reported}) =>
      gameRef(code).update({
        'meeting': {
          'n': ((g.d['meetingN'] ?? 0) as num).toInt() + 1,
          'by': myUid,
          'byName': byName,
          'reported': reported,
          'at': nowMs(),
          'endsAt': nowMs() + 75000,
        },
        'meetingN': FieldValue.increment(1),
      });

  static Future<void> vote(String code, int n, String target) =>
      playersRef(code).doc(myUid).update({'vote': {'n': n, 't': target}});

  /// Host closes the meeting: most votes is out, a tie or skip puts nobody out.
  static Future<void> closeMeeting(String code, Game g, List<Player> players) async {
    final m = Map<String, dynamic>.from(g.d['meeting'] as Map);
    final n = (m['n'] as num).toInt();
    final alive = players.where((p) => !p.caught).toList();
    final count = <String, int>{};
    for (final p in alive) {
      final v = p.d['vote'];
      if (v is Map && (v['n'] as num?)?.toInt() == n) {
        final t = v['t'] as String;
        count[t] = (count[t] ?? 0) + 1;
      }
    }
    String? out;
    if (count.isNotEmpty) {
      final best = count.values.reduce(max);
      final top = count.entries.where((e) => e.value == best).toList();
      if (top.length == 1 && top.first.key != 'skip') out = top.first.key;
    }
    final imp = g.d['imposterUid'] as String?;
    final upd = <String, dynamic>{
      'meeting': FieldValue.delete(),
      'lastMeeting': {'n': n, 'out': out, 'outName': out == null ? null : alive.firstWhere((p) => p.uid == out).name},
    };
    if (out != null) {
      await playersRef(code).doc(out).update({'caught': true, 'caughtAt': nowMs(), 'votedOut': true});
      if (out == imp) {
        upd['status'] = 'finished';
        upd['endedAt'] = nowMs();
        upd['winner'] = 'crew';
        upd['endReason'] = 'The crew found the imposter';
      } else {
        final crewLeft = alive.where((p) => p.uid != out && p.uid != imp).length;
        if (crewLeft <= 1) {
          upd['status'] = 'finished';
          upd['endedAt'] = nowMs();
          upd['winner'] = 'imposter';
          upd['endReason'] = 'The imposter outlasted the crew';
        }
      }
    }
    await gameRef(code).update(upd);
  }

  /// Returns null on success, or an error message.
  static Future<String?> joinGame(String code, {int? team}) async {
    code = code.trim().toUpperCase();
    final g = await gameRef(code).get();
    if (!g.exists) return 'No game found with this code';
    final game = Game(code, g.data()!);
    if (game.status == 'finished') return 'This game has already ended';
    final existing = await playersRef(code).doc(myUid).get();
    if (existing.exists) return null;
    if (game.status == 'running') return 'This game has already started';
    final count = (await playersRef(code).count().get()).count ?? 0;
    final limit = maxPlayers(planFromString(game.d['hostPlan'] as String?));
    if (count >= limit) return 'This game is full ($limit players)';

    final u = (await userRef().get()).data() ?? {};
    final t = team ?? (game.teams.length > 1 ? 1 : 0);
    await _writePlayer(code, game, u, t);
    return null;
  }

  static Future<void> _writePlayer(
      String code, Game game, Map<String, dynamic> u, int team) async {
    final role = game.teams[team]['role'] as String;
    final hunterXp = ((u['hunterXp'] ?? 0) as num).toInt();
    final hiderXp = ((u['hiderXp'] ?? 0) as num).toInt();
    final powers = role == 'hunter' ? hunterPowerUps(hunterXp) : hiderPowerUps(hiderXp);
    final god = isAdmin && u['godMode'] == true;
    if (god) {
      powers
        ..clear()
        ..addAll(role == 'hunter' ? {'radar': 99} : {'ghost': 99, 'decoy': 99, 'freeze': 99});
    }
    await playersRef(code).doc(myUid).set({
      'uid': myUid,
      'name': u['name'] ?? 'Player',
      'team': team,
      'role': role,
      'photo': u['photo'] ?? '',
      'plan': activePlan(u).name,
      'color': ((u['color'] ?? 0) as num).toInt(),
      'title': role == 'hunter'
          ? 'L${levelForXp(hunterXp)} ${hunterTitle(hunterXp)}'
          : 'L${levelForXp(hiderXp)} ${hiderTitle(hiderXp)}',
      'caught': false,
      'catchCode': (1000 + _rnd.nextInt(9000)).toString(),
      'ghostNext': false,
      'decoyNext': false,
      for (final e in powers.entries) 'p_${e.key}': e.value,
      'joinedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Host changes the game mode in the lobby.
  static Future<void> setMode(String code, Game game, String modeId) async {
    final mode = modeById(modeId);
    final wasImp = game.modeId == 'imposter', isImp = mode.id == 'imposter';
    final upd = <String, dynamic>{
      'mode': mode.id,
      'pingSec': mode.id == 'night' ? 300 : (game.modeId == 'night' ? 180 : game.pingMs ~/ 1000),
      'shrink': mode.id == 'zone' ? (game.shrink > 0 ? game.shrink : 0.5) : 0,
    };
    if (isImp) {
      upd['teams'] = [
        {'name': 'Crew', 'role': 'hider'},
      ];
    } else if (wasImp) {
      upd['teams'] = [
        {'name': 'Hunters', 'role': 'hunter'},
        {'name': 'Hiders', 'role': 'hider'},
      ];
    }
    await gameRef(code).update(upd);
  }

  static Future<void> switchTeam(String code, Game game, int team) async {
    final u = (await userRef().get()).data() ?? {};
    await _writePlayer(code, game, u, team);
  }

  static Future<void> addTeam(String code, Game game, String role) async {
    if (game.teams.length >= 6) return;
    final n = game.teams.where((t) => t['role'] == role).length + 1;
    final teams = [...game.teams, {'name': role == 'hunter' ? 'Hunters $n' : 'Hiders $n', 'role': role}];
    await gameRef(code).update({'teams': teams});
  }

  static Future<void> startGame(String code, Game game, {double? lat, double? lng}) async {
    final t = nowMs();
    String? imp;
    if (game.modeId == 'imposter') {
      final ps = (await playersRef(code).get()).docs;
      for (final d in ps) {
        await d.reference.update({'role': 'hider', 'team': 0});
      }
      if (ps.isNotEmpty) imp = ps[_rnd.nextInt(ps.length)].id;
    }
    await gameRef(code).update({
      if (imp != null) 'imposterUid': imp,
      if (imp != null) 'meetingN': 0,
      'status': 'running',
      'startedAt': t,
      'endsAt': t + game.durationMin * 60000,
      if (lat != null && game.d['zoneSet'] != true) 'centerLat': lat,
      if (lng != null && game.d['zoneSet'] != true) 'centerLng': lng,
    });
  }

  static Future<void> leaveGame(String code) async {
    await playersRef(code).doc(myUid).delete();
  }

  static Future<void> endGame(String code) async {
    await gameRef(code).update({'status': 'finished', 'endedAt': nowMs()});
  }

  /// Sends my location for this ping. Applies Ghost / Decoy if armed.
  static Future<void> sendPing(String code, Player me, double lat, double lng) async {
    final step = {'a': lat, 'o': lng, 't': nowMs()};
    if (me.ghostNext) {
      await playersRef(code).doc(myUid).update({'ghostNext': false, 'trail': FieldValue.arrayUnion([step])});
      return;
    }
    var la = lat, ln = lng;
    final upd = <String, dynamic>{'trail': FieldValue.arrayUnion([step])};
    if (me.decoyNext) {
      // Fake point 250-450 m away in a random direction.
      final dist = 250 + _rnd.nextInt(200);
      final ang = _rnd.nextDouble() * 2 * pi;
      la = lat + (dist * cos(ang)) / 111320;
      ln = lng + (dist * sin(ang)) / (111320 * cos(lat * pi / 180));
      upd['decoyNext'] = false;
    }
    upd['lat'] = la;
    upd['lng'] = ln;
    upd['pingAt'] = nowMs();
    await playersRef(code).doc(myUid).update(upd);
  }

  /// Fresh position every few seconds. Teammates see it live; hunters see a
  /// hider's live position only while that hider is outside the zone.
  static Future<void> sendLive(String code, double lat, double lng) =>
      playersRef(code).doc(myUid).update({'liveLat': lat, 'liveLng': lng, 'liveAt': nowMs()});

  /// Marks when I left the zone (0 = inside).
  static Future<void> setOutside(String code, int since) =>
      playersRef(code).doc(myUid).update({'outSince': since});

  static Future<void> sendChat(String code, Player me, String text, {bool all = false}) => chatRef(code).add({
        'uid': myUid,
        if (all) 'to': 'all',
        'plan': me.plan,
        'name': me.name,
        'team': me.team,
        'role': me.role,
        'text': text.trim(),
        'ms': nowMs(),
      });

  /// Emergency: every player sees an alert with this location.
  static Future<void> raiseSos(String code, String name, double? lat, double? lng) =>
      gameRef(code).update({
        'sos': {'uid': myUid, 'name': name, 'lat': lat, 'lng': lng, 'ms': nowMs()},
      });

  static Future<void> clearSos(String code) => gameRef(code).update({'sos': FieldValue.delete()});

  /// Any player can stop the game for everyone in an emergency.
  static Future<void> emergencyStop(String code, String name) => gameRef(code).update({
        'status': 'finished',
        'endedAt': nowMs(),
        'endReason': 'Stopped for safety by $name',
      });

  /// Adds a friend by their 6-letter code. Returns null or an error.
  static Future<String?> addFriend(String code) async {
    code = code.trim().toUpperCase();
    if (code.length != 6) return 'Friend codes have 6 letters';
    if (code == friendCodeFor(myUid)) return 'That is your own code';
    final q = await _db.collection('users').where('friendCode', isEqualTo: code).limit(1).get();
    if (q.docs.isEmpty) return 'No player found with this code';
    final f = q.docs.first;
    final had = (await friendsRef().doc(f.id).get()).exists;
    if (!had) await userRef().set({'friendCount': FieldValue.increment(1)}, SetOptions(merge: true));
    await friendsRef().doc(f.id).set({
      'name': f.data()['name'] ?? 'Player',
      'photo': f.data()['photo'] ?? '',
      'addedAt': nowMs(),
    });
    return null;
  }

  static Future<void> removeFriend(String uid) async {
    await friendsRef().doc(uid).delete();
    await userRef().set({'friendCount': FieldValue.increment(-1)}, SetOptions(merge: true));
  }

  static Future<void> sendInvite(String toUid, String gameCode, String fromName) =>
      invitesRef.doc('${toUid}_$gameCode').set({
        'from': myUid,
        'fromName': fromName,
        'to': toUid,
        'code': gameCode,
        'ms': nowMs(),
      });

  /// Weekly challenge reward.
  static Future<void> claimChallenge(String id, int xp) => userRef().update({
        'hunterXp': FieldValue.increment(xp ~/ 2),
        'hiderXp': FieldValue.increment(xp - xp ~/ 2),
        'wc_${weekKey()}': FieldValue.arrayUnion([id]),
        ...seasonXp(xp),
      });

  static Future<void> sendEmote(String code, String text) =>
      playersRef(code).doc(myUid).update({'emote': text, 'emoteMs': nowMs()});

  static Future<bool> usePower(String code, Player me, String key) async {
    if (me.power(key) <= 0) return false;
    final upd = <String, dynamic>{'p_$key': FieldValue.increment(-1)};
    if (key == 'ghost') upd['ghostNext'] = true;
    if (key == 'decoy') upd['decoyNext'] = true;
    await playersRef(code).doc(myUid).update(upd);
    if (key == 'radar') await gameRef(code).update({'radarAt': nowMs()});
    if (key == 'freeze') await gameRef(code).update({'freezeUntil': nowMs() + 60000});
    return true;
  }

  /// Hunter enters the hider's 4-digit catch code. Returns null on success.
  static Future<String?> catchHider(String code, Game game, Player hider, String entered) async {
    if (entered.trim() != hider.catchCode) return 'Wrong code';
    final upd = <String, dynamic>{'caught': true, 'caughtBy': myUid, 'caughtAt': nowMs()};
    if (game.modeId == 'infection') {
      final hunterTeam = game.teams.indexWhere((t) => t['role'] == 'hunter');
      upd['role'] = 'hunter';
      upd['team'] = hunterTeam < 0 ? 0 : hunterTeam;
      upd['p_radar'] = 1;
    }
    await playersRef(code).doc(hider.uid).update(upd);
    await userRef().update({
      'hunterXp': FieldValue.increment(xpCatch),
      'catches': FieldValue.increment(1),
      'w_${weekKey()}_catches': FieldValue.increment(1),
      ...seasonXp(xpCatch),
    });
    return null;
  }

  /// The hider taps "I got tagged" and names the hunter who tagged them.
  static Future<void> selfTag(String code, Game game, String hunterUid) async {
    final upd = <String, dynamic>{
      'caught': true,
      'caughtBy': hunterUid,
      'caughtAt': nowMs(),
      'selfTag': true,
    };
    if (game.modeId == 'infection') {
      final hunterTeam = game.teams.indexWhere((t) => t['role'] == 'hunter');
      upd['role'] = 'hunter';
      upd['team'] = hunterTeam < 0 ? 0 : hunterTeam;
      upd['p_radar'] = 1;
    }
    await playersRef(code).doc(myUid).update(upd);
  }

  /// Hunter side: collect XP for a tag the hider reported. Runs once per tag.
  static Future<void> creditSelfTag(String code, Player hider) async {
    await playersRef(code).doc(hider.uid).update({'tagCredited': true});
    await userRef().update({
      'hunterXp': FieldValue.increment(xpCatch),
      'catches': FieldValue.increment(1),
      'w_${weekKey()}_catches': FieldValue.increment(1),
      ...seasonXp(xpCatch),
    });
  }

  static Future<void> setZone(String code, double lat, double lng, double km) =>
      gameRef(code).update({'centerLat': lat, 'centerLng': lng, 'zoneKm': km, 'zoneSet': true});

  /// Gives end-of-game XP once per player per game.
  static Future<int> awardEndXp(String code, Player me) async {
    final ref = playersRef(code).doc(myUid);
    final snap = await ref.get();
    if ((snap.data() ?? {})['awarded'] == true) return 0;
    // Left a running game: no XP, no stats.
    if ((snap.data() ?? {})['left'] == true) {
      await ref.update({'awarded': true});
      return 0;
    }
    final g0 = (await gameRef(code).get()).data() ?? {};
    final start = ((g0['startedAt'] ?? 0) as num).toInt();
    final end = ((g0['endedAt'] ?? g0['endsAt'] ?? nowMs()) as num).toInt();
    final caughtAt = ((snap.data()?['caughtAt'] ?? 0) as num).toInt();
    final timeMs = max(0, (caughtAt > 0 ? caughtAt : end) - start);
    final dist = RoundStats.code == code ? RoundStats.distM : 0.0;
    final top = RoundStats.code == code ? RoundStats.topKmh : 0.0;
    final imposter = g0['mode'] == 'imposter';
    final iAmImp = imposter && g0['imposterUid'] == myUid;
    bool win;
    if (imposter) {
      final crewWon = g0['winner'] == 'crew';
      win = iAmImp ? !crewWon : crewWon;
    } else if (me.role == 'hider' && snap.data()?['caughtBy'] == null) {
      win = snap.data()?['caught'] != true;
    } else {
      final ps = await playersRef(code).get();
      win = ps.docs.every((d) => d.data()['role'] != 'hider' || d.data()['caught'] == true);
    }
    await ref.update({
      'awarded': true,
      'distM': dist,
      'topKmh': top,
      if (RoundStats.code == code && RoundStats.path.isNotEmpty) 'path': List<num>.from(RoundStats.path),
    });
    final caughtNow = snap.data()?['caught'] == true;
    final wasHider = me.role == 'hider' || snap.data()?['caughtBy'] != null;
    int xp;
    final upd = <String, dynamic>{
      'games': FieldValue.increment(1),
      'w_${weekKey()}_games': FieldValue.increment(1),
    };
    if (wasHider && !caughtNow) {
      xp = xpHiderSurvive;
      upd['hiderXp'] = FieldValue.increment(xp);
      upd['survived'] = FieldValue.increment(1);
      upd['w_${weekKey()}_survived'] = FieldValue.increment(1);
    } else if (wasHider) {
      xp = xpHiderCaught;
      upd['hiderXp'] = FieldValue.increment(xp);
    } else {
      xp = xpHunterGame;
      upd['hunterXp'] = FieldValue.increment(xp);
    }
    final boosted = await boostedXp(xp);
    if (boosted != xp) {
      final key = upd.containsKey('hiderXp') ? 'hiderXp' : 'hunterXp';
      upd[key] = FieldValue.increment(boosted);
      xp = boosted;
    }
    upd.addAll(seasonXp(xp));
    final u0 = (await userRef().get()).data() ?? {};
    double f(String k) => ((u0[k] ?? 0) as num).toDouble();
    upd['totalM'] = FieldValue.increment(dist.round());
    if (win) upd['wins'] = FieldValue.increment(1);
    if (g0['mode'] == 'night') upd['nightGames'] = FieldValue.increment(1);
    if (imposter && win) upd[iAmImp ? 'impWins' : 'crewWins'] = FieldValue.increment(1);
    upd['seasons'] = FieldValue.arrayUnion([seasonKey()]);
    if (dist > f('farthestM')) upd['farthestM'] = dist.round();
    if (top > f('topKmh')) upd['topKmh'] = double.parse(top.toStringAsFixed(1));
    if (wasHider && !caughtNow && timeMs > f('bestEscapeMs')) upd['bestEscapeMs'] = timeMs;
    await userRef().update(upd);
    if (win) {
      try {
        final la = (g0['centerLat'] as num?)?.toDouble(), ln = (g0['centerLng'] as num?)?.toDouble();
        if (la != null && ln != null) {
          await gameRef(code).update({
            'cell': cellId(la, ln),
            'winners': FieldValue.arrayUnion([
              {'uid': myUid, 'name': u0['name'] ?? 'Player', 'photo': u0['photo'] ?? ''}
            ]),
          });
        }
      } catch (_) {}
    }
    try {
      final g = (await gameRef(code).get()).data() ?? {};
      await userRef().collection('history').add({
        'code': code,
        'mode': g['mode'] ?? 'classic',
        'roomName': g['roomName'] ?? '',
        'role': wasHider ? 'hider' : 'hunter',
        'result': imposter
            ? (win ? 'Won' : 'Lost')
            : (wasHider ? (caughtNow ? 'Caught' : 'Survived') : 'Hunted'),
        'xp': xp,
        'win': win,
        'distM': dist.round(),
        'topKmh': double.parse(top.toStringAsFixed(1)),
        'timeMs': timeMs,
        'trail': snap.data()?['trail'] ?? const [],
        if (RoundStats.code == code && RoundStats.path.isNotEmpty) 'path': List<num>.from(RoundStats.path),
        'startedAt': g['startedAt'] ?? 0,
        'ms': nowMs(),
      });
    } catch (_) {}
    return xp;
  }
}
