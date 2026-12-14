import 'package:flutter/material.dart';

/// Tiered achievements. Each has 3 to 5 levels; colours go bronze, silver,
/// gold, ice, violet.
class Ach {
  final String id;
  final String name;
  final String about;
  final IconData icon;
  final List<int> tiers;
  final String unit; // shown after numbers, e.g. 'km'
  final double Function(Map<String, dynamic> u) value;
  const Ach(this.id, this.name, this.about, this.icon, this.tiers, this.value, {this.unit = ''});

  int tier(Map<String, dynamic> u) => tiers.where((t) => value(u) >= t).length;
}

double _n(Map<String, dynamic> u, String k) => ((u[k] ?? 0) as num).toDouble();

final achievements = <Ach>[
  Ach('distance', 'Marathon', 'Total distance moved in rounds', Icons.route_outlined, [1, 10, 50, 100, 500],
      (u) => _n(u, 'totalM') / 1000, unit: 'km'),
  Ach('tags', 'Predator', 'Hiders you tagged as a hunter', Icons.back_hand_outlined, [1, 5, 25, 100, 250],
      (u) => _n(u, 'catches')),
  Ach('escapes', 'Ghost', 'Rounds you finished without getting caught', Icons.visibility_off_outlined, [1, 5, 25, 100],
      (u) => _n(u, 'survived')),
  Ach('wins', 'Champion', 'Rounds won, on any side', Icons.emoji_events_outlined, [1, 10, 50, 100],
      (u) => _n(u, 'wins')),
  Ach('rounds', 'Regular', 'Rounds played', Icons.sports_esports_outlined, [1, 10, 25, 100, 250],
      (u) => _n(u, 'games')),
  Ach('streak', 'On Fire', 'Longest daily streak', Icons.local_fire_department_outlined, [3, 7, 30, 100],
      (u) => _n(u, 'bestStreak'), unit: 'days'),
  Ach('speed', 'Speed Demon', 'Top running speed in a round', Icons.bolt_outlined, [10, 15, 20, 25],
      (u) => _n(u, 'topKmh'), unit: 'km/h'),
  Ach('survivor', 'Survivor', 'Longest escape in one round', Icons.hourglass_bottom, [5, 15, 30, 60],
      (u) => _n(u, 'bestEscapeMs') / 60000, unit: 'min'),
  Ach('explorer', 'Explorer', 'Farthest moved in one round', Icons.explore_outlined, [1, 2, 5, 10],
      (u) => _n(u, 'farthestM') / 1000, unit: 'km'),
  Ach('night', 'Night Owl', 'Night Hunt rounds played', Icons.nightlight_outlined, [1, 5, 25],
      (u) => _n(u, 'nightGames')),
  Ach('mastermind', 'Mastermind', 'Wins as the Imposter', Icons.theater_comedy_outlined, [1, 5, 20],
      (u) => _n(u, 'impWins')),
  Ach('detective', 'Detective', 'Times your crew caught the Imposter', Icons.search, [1, 5, 20],
      (u) => _n(u, 'crewWins')),
  Ach('festival', 'Festival Hunter', 'Festival seasons you played in', Icons.celebration_outlined, [1, 3, 6, 10],
      (u) => ((u['seasons'] ?? const []) as List).length.toDouble()),
  Ach('squad', 'Squad Up', 'Friends added in HUNT', Icons.group_outlined, [1, 5, 15],
      (u) => _n(u, 'friendCount')),
];

const tierColors = [Color(0xFFC08A4F), Color(0xFFC9CED6), Color(0xFFF0C95A), Color(0xFF8FD3FF), Color(0xFFB9A2FF)];
const tierNames = ['Bronze', 'Silver', 'Gold', 'Ice', 'Legend'];

int achLevels() => achievements.fold(0, (a, x) => a + x.tiers.length);
int achDone(Map<String, dynamic> u) => achievements.fold(0, (a, x) => a + x.tier(u));
