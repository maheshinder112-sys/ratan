import 'package:flutter/material.dart';

import 'levels.dart';

class HuntBadge {
  final String id;
  final String name;
  final String how;
  final IconData icon;
  final Color color;
  final bool Function(Map<String, dynamic> u) earned;
  const HuntBadge(this.id, this.name, this.how, this.icon, this.color, this.earned);
}

int _n(Map<String, dynamic> u, String k) => ((u[k] ?? 0) as num).toInt();

final badges = <HuntBadge>[
  HuntBadge('first_hunt', 'First Hunt', 'Play your first game', Icons.flag, const Color(0xFFF2F2F2), (u) => _n(u, 'games') >= 1),
  HuntBadge('first_catch', 'Sharpshooter', 'Catch your first hider', Icons.gps_fixed, const Color(0xFFF2F2F2), (u) => _n(u, 'catches') >= 1),
  HuntBadge('escape', 'Escape Artist', 'Survive a game as a hider', Icons.directions_run, const Color(0xFFF2F2F2), (u) => _n(u, 'survived') >= 1),
  HuntBadge('regular', 'Regular', 'Play 10 games', Icons.sports_esports, const Color(0xFFF2F2F2), (u) => _n(u, 'games') >= 10),
  HuntBadge('pack', 'Pack Leader', 'Catch 10 hiders', Icons.groups, const Color(0xFFF2F2F2), (u) => _n(u, 'catches') >= 10),
  HuntBadge('ghost', 'Phantom', 'Survive 10 games', Icons.blur_on, const Color(0xFFF2F2F2), (u) => _n(u, 'survived') >= 10),
  HuntBadge('streak', 'On Fire', 'Claim the daily bonus 7 days in a row', Icons.local_fire_department, const Color(0xFFF2F2F2), (u) => _n(u, 'bestStreak') >= 7),
  HuntBadge('veteran', 'Veteran', 'Play 50 games', Icons.military_tech, const Color(0xFFF2F2F2), (u) => _n(u, 'games') >= 50),
  HuntBadge('super', 'Super Hunter', 'Reach hunter level 15', Icons.workspace_premium, const Color(0xFFF2F2F2), (u) => levelForXp(_n(u, 'hunterXp')) >= 15),
  HuntBadge('superh', 'Super Hider', 'Reach hider level 15', Icons.visibility_off, const Color(0xFFF2F2F2), (u) => levelForXp(_n(u, 'hiderXp')) >= 15),
  HuntBadge('legend', 'Legend', 'Reach level 25 on any path', Icons.auto_awesome, const Color(0xFFF2F2F2),
      (u) => levelForXp(_n(u, 'hunterXp')) >= 25 || levelForXp(_n(u, 'hiderXp')) >= 25),
];

/// Daily bonus: 20 XP, +10 for each day of streak (max 90).
int dailyReward(int streak) => (20 + 10 * (streak - 1)).clamp(20, 90).toInt();

int dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

/// A badge counts if it was earned, or the admin unlocked it.
bool hasBadge(HuntBadge b, Map<String, dynamic> u) =>
    ((u['forceBadges'] ?? const []) as List).contains(b.id) || b.earned(u);

/// Badge groups shown as sections on the profile.
const badgeGroups = <(String, String, List<String>)>[
  ('Getting started', 'Show up and play', ['first_hunt', 'regular', 'streak', 'veteran']),
  ('Hunter', 'Track them down', ['first_catch', 'pack', 'super']),
  ('Hider', 'Never get caught', ['escape', 'ghost', 'superh']),
  ('Legend', 'The top of the pack', ['legend']),
];
