import 'package:flutter/material.dart';

/// Six achievements, three levels each: bronze, silver, gold.
class Ach {
  final String id;
  final String name;
  final String about;
  final IconData icon;
  final List<int> tiers;
  final String unit; // shown after numbers, e.g. 'km'
  final Color color;
  final double Function(Map<String, dynamic> u) value;
  const Ach(this.id, this.name, this.about, this.icon, this.tiers, this.value,
      {this.unit = '', this.color = const Color(0xFFE8913A)});

  int tier(Map<String, dynamic> u) =>
      u['forceAch'] == true ? tiers.length : tiers.where((t) => value(u) >= t).length;
}

double _n(Map<String, dynamic> u, String k) => ((u[k] ?? 0) as num).toDouble();

final achievements = <Ach>[
  Ach('distance', 'Marathon', 'Distance moved across all rounds', Icons.route_outlined, [5, 50, 250],
      (u) => _n(u, 'totalM') / 1000, unit: 'km', color: const Color(0xFFE8913A)),
  Ach('tags', 'Predator', 'Hiders you tagged as a hunter', Icons.back_hand_outlined, [5, 25, 100],
      (u) => _n(u, 'catches'),
      color: const Color(0xFFE5484D)),
  Ach('escapes', 'Ghost', 'Rounds you finished without getting caught', Icons.visibility_off_outlined, [5, 25, 100],
      (u) => _n(u, 'survived'),
      color: const Color(0xFF8E6CF0)),
  Ach('wins', 'Champion', 'Rounds won, on any side', Icons.emoji_events_outlined, [5, 25, 100],
      (u) => _n(u, 'wins'),
      color: const Color(0xFFF0B429)),
  Ach('streak', 'On Fire', 'Longest daily streak', Icons.local_fire_department_outlined, [7, 30, 100],
      (u) => _n(u, 'bestStreak'), unit: 'days', color: const Color(0xFFFF6A3D)),
  Ach('festival', 'Festival Hunter', 'Festival seasons you played in', Icons.celebration_outlined, [1, 3, 6],
      (u) => ((u['seasons'] ?? const []) as List).length.toDouble(),
      color: const Color(0xFFE8509A)),
];

const tierColors = [Color(0xFFC08A4F), Color(0xFFC9CED6), Color(0xFFF0C95A), Color(0xFF8FD3FF), Color(0xFFB9A2FF)];
const tierNames = ['Bronze', 'Silver', 'Gold', 'Ice', 'Legend'];

int achLevels() => achievements.fold(0, (a, x) => a + x.tiers.length);
int achDone(Map<String, dynamic> u) => achievements.fold(0, (a, x) => a + x.tier(u));
