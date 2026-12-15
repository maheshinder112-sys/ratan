import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'plans.dart';
import 'seasons.dart';
import 'theme.dart';

/// Live events and sales. Nothing here goes live on its own: the "HUNT brain"
/// only writes ideas to `proposals`, and an idea runs only after the admin
/// taps Approve in Command Center → Approvals.

/// All proposals live in one doc (config/proposals → items.{id}), because
/// the Firestore rules already let the admin write to `config`.
DocumentReference<Map<String, dynamic>> get proposalsDoc =>
    FirebaseFirestore.instance.collection('config').doc('proposals');

typedef Proposal = ({String id, Map<String, dynamic> data});

List<Proposal> proposalsFrom(DocumentSnapshot<Map<String, dynamic>>? snap) {
  final items = snap?.data()?['items'];
  if (items is! Map) return [];
  final out = <Proposal>[
    for (final e in items.entries)
      if (e.value is Map) (id: '${e.key}', data: Map<String, dynamic>.from(e.value as Map)),
  ];
  out.sort((a, b) => _n(b.data['createdMs']).compareTo(_n(a.data['createdMs'])));
  return out;
}

Future<void> saveProposal(String id, Map<String, dynamic> data) =>
    proposalsDoc.set({'items': {id: data}}, SetOptions(merge: true));

Future<void> updateProposal(String id, Map<String, dynamic> fields) =>
    proposalsDoc.set({'items': {id: fields}}, SetOptions(merge: true));

/// This app's build number (set by CI). 0 on local builds.
const appBuild = int.fromEnvironment('BUILD');
const _repo = 'maheshinder112-sys/ratan';

int _now() => DateTime.now().millisecondsSinceEpoch;
int _n(dynamic v) => v is num ? v.toInt() : 0;

bool _running(dynamic m) {
  if (m is! Map) return false;
  final now = _now();
  return now >= _n(m['startMs']) && now < _n(m['endMs']);
}

/// The XP event running right now, if any.
Map<String, dynamic>? activeEvent(Map<String, dynamic> cfg) =>
    _running(cfg['event']) ? Map<String, dynamic>.from(cfg['event'] as Map) : null;

/// The Pass sale running right now, if any.
Map<String, dynamic>? activeSale(Map<String, dynamic> cfg) =>
    _running(cfg['sale']) ? Map<String, dynamic>.from(cfg['sale'] as Map) : null;

double xpMultiplier(Map<String, dynamic> cfg) {
  final e = activeEvent(cfg);
  final m = e == null ? 1.0 : ((e['mult'] ?? 1) as num).toDouble();
  return m.clamp(1.0, 5.0);
}

int basePassPrice(Map<String, dynamic> cfg) => ((cfg['pass'] ?? defaultPrices['pass'] ?? 79) as num).toInt();

/// What a player pays right now (sale price while a sale runs).
int passPrice(Map<String, dynamic> cfg) {
  final s = activeSale(cfg);
  final base = basePassPrice(cfg);
  if (s == null) return base;
  final p = _n(s['price']);
  return p > 0 && p < base ? p : base;
}

/// XP with the live event applied (reads the config once).
Future<int> boostedXp(int xp) async {
  try {
    final cfg = (await appConfigRef.get()).data() ?? {};
    return (xp * xpMultiplier(cfg)).round();
  } catch (_) {
    return xp;
  }
}

String leftText(int ms) {
  final d = Duration(milliseconds: ms.clamp(0, 1 << 40));
  if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h left';
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m left';
  return '${d.inMinutes}m ${d.inSeconds % 60}s left';
}

// ---------------------------------------------------------------- ACTIONS

/// Runs every action of an approved proposal. Each action is a map with `t`:
///  event    → XP boost  {title, emoji, mult, startMs, endMs}
///  sale     → Pass price drop {title, price, startMs, endMs}
///  price    → new normal Pass price {price}
///  announce → Home announcement {text, kind}
///  set      → any config switch {key, value}
///  note     → just a to-do for the admin (nothing to run)
Future<void> applyActions(List actions) async {
  final upd = <String, dynamic>{};
  for (final raw in actions) {
    if (raw is! Map) continue;
    final a = Map<String, dynamic>.from(raw);
    switch (a['t']) {
      case 'event':
        upd['event'] = {
          'title': a['title'] ?? 'XP Boost',
          'emoji': a['emoji'] ?? '⚡',
          'mult': a['mult'] ?? 2,
          'startMs': a['startMs'] ?? _now(),
          'endMs': a['endMs'] ?? _now() + 86400000,
        };
      case 'sale':
        upd['sale'] = {
          'title': a['title'] ?? 'Pass sale',
          'price': a['price'],
          'startMs': a['startMs'] ?? _now(),
          'endMs': a['endMs'] ?? _now() + 86400000,
        };
      case 'price':
        upd['pass'] = a['price'];
      case 'announce':
        upd['announce'] = {'text': a['text'] ?? '', 'kind': a['kind'] ?? 'event', 'ms': _now()};
      case 'set':
        if ((a['key'] ?? '').toString().isNotEmpty) upd[a['key'] as String] = a['value'];
    }
  }
  if (upd.isNotEmpty) await appConfigRef.set(upd, SetOptions(merge: true));
}

String describeAction(Map a) {
  String when() {
    final s = DateTime.fromMillisecondsSinceEpoch(_n(a['startMs']));
    final e = DateTime.fromMillisecondsSinceEpoch(_n(a['endMs']));
    String f(DateTime d) =>
        '${d.day}/${d.month} ${d.hour % 12 == 0 ? 12 : d.hour % 12}${d.minute == 0 ? '' : ':${d.minute.toString().padLeft(2, '0')}'}${d.hour < 12 ? 'am' : 'pm'}';
    return '${f(s)} → ${f(e)}';
  }

  switch (a['t']) {
    case 'event':
      return '${a['emoji'] ?? '⚡'} ${a['mult']}x XP · ${when()}';
    case 'sale':
      return '🏷️ Pass at ₹${a['price']} · ${when()}';
    case 'price':
      return '💰 Pass price becomes ₹${a['price']} (for good)';
    case 'announce':
      return '📣 "${a['text']}"';
    case 'set':
      return '⚙️ ${a['key']} = ${a['value']}';
    default:
      return '📝 ${a['text'] ?? 'To-do'}';
  }
}

// ---------------------------------------------------------------- HUNT BRAIN

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
String _id(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

/// Looks at the calendar, seasons, prices and the queue, and files new ideas
/// as pending proposals. Same idea is never filed twice (fixed doc ids).
Future<int> runBrain() async {
  final now = DateTime.now();
  final today = _day(now);
  final cfg = (await appConfigRef.get()).data() ?? {};
  final base = basePassPrice(cfg);
  final ideas = <String, Map<String, dynamic>>{};

  int ms(DateTime d) => d.millisecondsSinceEpoch;
  int salePrice(double off) => (base * (1 - off)).round().clamp(9, base);

  // 1. Weekend Double XP (filed Wed–Fri for the coming weekend).
  if (now.weekday >= DateTime.wednesday && now.weekday <= DateTime.friday) {
    final sat = today.add(Duration(days: DateTime.saturday - now.weekday));
    ideas['wknd_${_id(sat)}'] = {
      'title': 'Weekend Double XP',
      'why': 'Weekends are when friends play together. 2x XP gives them a reason to start a game.',
      'actions': [
        {'t': 'event', 'title': 'Weekend Double XP', 'emoji': '⚡', 'mult': 2, 'startMs': ms(sat), 'endMs': ms(sat.add(Duration(days: 2)))},
        {'t': 'announce', 'kind': 'event', 'text': 'Weekend Double XP! Every game this Sat–Sun gives 2x XP ⚡'},
      ],
    };
  }

  // 2. Mid-week Hunt Night (filed Mon–Wed for Wednesday 6–11 pm).
  if (now.weekday <= DateTime.wednesday) {
    final wed = today.add(Duration(days: DateTime.wednesday - now.weekday));
    ideas['night_${_id(wed)}'] = {
      'title': 'Wednesday Hunt Night',
      'why': 'Mid-week is quiet. A short evening boost fills the gap between weekends.',
      'actions': [
        {'t': 'event', 'title': 'Hunt Night', 'emoji': '🌙', 'mult': 1.5, 'startMs': ms(wed.add(Duration(hours: 18))), 'endMs': ms(wed.add(Duration(hours: 23)))},
      ],
    };
  }

  // 3. Season ending soon → last-chance Pass sale.
  final end = seasonEnd(now);
  final daysLeft = end.difference(now).inHours / 24;
  if (daysLeft <= 5) {
    ideas['lastcall_${seasonPassId(now)}'] = {
      'title': 'Last-chance ${currentSeason.name} Pass sale',
      'why': '${currentSeason.name} ends in ${daysLeft.ceil()} days. A small drop brings in people who were waiting.',
      'actions': [
        {'t': 'sale', 'title': 'Last chance', 'price': salePrice(0.3), 'startMs': ms(now), 'endMs': ms(end)},
        {'t': 'announce', 'kind': 'event', 'text': '${currentSeason.name} Pass at ₹${salePrice(0.3)} till the season ends! 🏷️'},
      ],
    };
  }

  // 4. A new season just started → launch boost.
  final cur = currentSeason;
  final start = DateTime(now.month == 1 && cur.fromMonth == 12 ? now.year - 1 : now.year, cur.fromMonth, cur.fromDay);
  if (now.difference(start).inDays <= 3 && !now.isBefore(start)) {
    ideas['launch_${seasonPassId(now)}'] = {
      'title': '${cur.name} launch week',
      'why': 'New season, new icons. Tell everyone and give 1.5x XP for 3 days.',
      'actions': [
        {'t': 'event', 'title': '${cur.name} launch', 'emoji': '🎉', 'mult': 1.5, 'startMs': ms(now), 'endMs': ms(start.add(Duration(days: 3)))},
        {'t': 'announce', 'kind': 'event', 'text': '${cur.name} is live! ${cur.tagline}. 1.5x XP for 3 days 🎉'},
      ],
    };
  }

  // 5. Festival days with fixed dates (filed up to 6 days before).
  const fests = [
    (1, 13, 'Lohri', '🔥'),
    (1, 26, 'Republic Day', '🇮🇳'),
    (8, 15, 'Independence Day', '🇮🇳'),
    (12, 25, 'Christmas', '🎄'),
    (12, 31, 'New Year\'s Eve', '🎆'),
  ];
  for (final f in fests) {
    var d = DateTime(now.year, f.$1, f.$2);
    if (d.isBefore(today)) d = DateTime(now.year + 1, f.$1, f.$2);
    final away = d.difference(today).inDays;
    if (away > 6) continue;
    ideas['fest_${_id(d)}'] = {
      'title': '${f.$3} Special',
      'why': '${f.$3} is ${away == 0 ? 'today' : 'in $away days'}. Holidays mean free time and friends together.',
      'actions': [
        {'t': 'event', 'title': '${f.$3} Special', 'emoji': f.$4, 'mult': 2, 'startMs': ms(d), 'endMs': ms(d.add(Duration(days: 1)))},
        {'t': 'sale', 'title': '${f.$3} sale', 'price': salePrice(0.25), 'startMs': ms(d), 'endMs': ms(d.add(Duration(days: 1)))},
        {'t': 'announce', 'kind': 'event', 'text': '${f.$3} Special ${f.$4} 2x XP all day and Pass at ₹${salePrice(0.25)}!'},
      ],
    };
  }

  // 6. A new app version is built → release it to everyone?
  try {
    final r = await http
        .get(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'))
        .timeout(Duration(seconds: 8));
    if (r.statusCode == 200) {
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final n = int.tryParse('${j['tag_name']}'.replaceAll('build-', '')) ?? 0;
      final live = _n(cfg['latestBuild']);
      if (n > live) {
        final apk = 'https://github.com/$_repo/releases/download/build-$n/Hunt.apk';
        ideas['update_$n'] = {
          'title': 'Release version $n to everyone',
          'why': 'A new version is built. Approve and every player gets an "Update available" card with the download.',
          'actions': [
            {'t': 'set', 'key': 'latestBuild', 'value': n},
            {'t': 'set', 'key': 'latestApk', 'value': apk},
          ],
        };
      }
    }
  } catch (_) {}

  final have = proposalsFrom(await proposalsDoc.get()).map((p) => p.id).toSet();
  final fresh = <String, dynamic>{
    for (final e in ideas.entries)
      if (!have.contains(e.key)) e.key: {...e.value, 'status': 'pending', 'by': 'brain', 'createdMs': _now()},
  };
  if (fresh.isNotEmpty) await proposalsDoc.set({'items': fresh}, SetOptions(merge: true));
  return fresh.length;
}

// ---------------------------------------------------------------- PLAYER UI

/// Shown on Home while an XP event or a Pass sale is live.
class LiveEventBanner extends StatefulWidget {
  final VoidCallback? onSale;
  const LiveEventBanner({super.key, this.onSale});
  @override
  State<LiveEventBanner> createState() => _LiveEventBannerState();
}

class _LiveEventBannerState extends State<LiveEventBanner> {
  Timer? t;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Widget strip(String emoji, String title, String sub, int endMs, List<Color> colors, {VoidCallback? onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(top: 12),
        padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: colors.first.withOpacity(0.35), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Row(children: [
          Text(emoji, style: TextStyle(fontSize: 26)),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
              Text(sub, style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(color: Colors.black.withOpacity(0.22), borderRadius: BorderRadius.circular(99)),
            child: Text(leftText(endMs - _now()),
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: appConfigRef.snapshots(),
      builder: (context, snap) {
        final cfg = snap.data?.data() ?? {};
        final e = activeEvent(cfg), s = activeSale(cfg);
        if (e == null && s == null) return SizedBox.shrink();
        return Column(children: [
          if (e != null)
            strip('${e['emoji'] ?? '⚡'}', '${e['title'] ?? 'XP Boost'} · ${e['mult']}x XP', 'Every game gives more XP right now',
                _n(e['endMs']), [Color(0xFF7B5CFF), Color(0xFFFF4FA3)]),
          if (s != null)
            strip('🏷️', '${s['title'] ?? 'Sale'} · Pass ₹${passPrice(cfg)}', 'Normally ₹${basePassPrice(cfg)}. Tap to get it',
                _n(s['endMs']), [Color(0xFFFF8A3D), HuntColors.danger], onTap: widget.onSale),
        ]);
      },
    );
  }
}

/// When the admin releases a newer version, a notification-style banner
/// slides down from the top of the screen (once per app open).
class UpdatePopup extends StatefulWidget {
  const UpdatePopup({super.key});
  @override
  State<UpdatePopup> createState() => _UpdatePopupState();
}

class _UpdatePopupState extends State<UpdatePopup> {
  static int _shownFor = 0;
  StreamSubscription? sub;

  @override
  void initState() {
    super.initState();
    if (appBuild == 0) return;
    sub = appConfigRef.snapshots().listen((snap) {
      final cfg = snap.data() ?? {};
      final n = _n(cfg['latestBuild']);
      final url = (cfg['latestApk'] ?? '').toString();
      if (n <= appBuild || url.isEmpty || _shownFor >= n || !mounted) return;
      _shownFor = n;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showUpdateBanner(context, n, url);
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.shrink();
}

void showUpdateBanner(BuildContext context, int build, String url) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry e;
  e = OverlayEntry(builder: (_) => _UpdateBanner(build: build, url: url, onGone: () => e.remove()));
  overlay.insert(e);
}

class _UpdateBanner extends StatefulWidget {
  final int build;
  final String url;
  final VoidCallback onGone;
  const _UpdateBanner({required this.build, required this.url, required this.onGone});
  @override
  State<_UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<_UpdateBanner> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: Duration(milliseconds: 420))..forward();
  Timer? auto;
  bool closing = false;

  @override
  void initState() {
    super.initState();
    auto = Timer(Duration(seconds: 12), close);
  }

  Future<void> close() async {
    if (closing) return;
    closing = true;
    auto?.cancel();
    await a.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    auto?.cancel();
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 8;
    return Positioned(
      left: 10,
      right: 10,
      top: top,
      child: SlideTransition(
        position: Tween(begin: Offset(0, -1.6), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn)),
        child: GestureDetector(
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < 0) close();
          },
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(
                color: Color(0xF21E2128),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: HuntColors.hunter.withOpacity(0.6)),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.45), blurRadius: 24, offset: Offset(0, 8))],
              ),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: HuntColors.hunter, borderRadius: BorderRadius.circular(12)),
                  child: Icon(Icons.system_update_rounded, color: HuntColors.onHunter),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('HUNT · now', style: TextStyle(color: Color(0xFF9AA0AA), fontSize: 11, fontWeight: FontWeight.w700)),
                    Text('Update available', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                    Text('Version ${widget.build} is ready', style: TextStyle(color: Color(0xFFC8CCD4), fontSize: 12.5)),
                  ]),
                ),
                TextButton(
                  onPressed: () {
                    launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication);
                    close();
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: HuntColors.hunter,
                    foregroundColor: HuntColors.onHunter,
                    minimumSize: Size(0, 38),
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    shape: StadiumBorder(),
                  ),
                  child: Text('Update', style: TextStyle(fontWeight: FontWeight.w900)),
                ),
                IconButton(
                  onPressed: close,
                  icon: Icon(Icons.close, color: Color(0xFF9AA0AA), size: 20),
                  visualDensity: VisualDensity.compact,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
