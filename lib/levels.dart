import 'dart:math';

class Rank {
  final int minLevel;
  final String name;
  final String perk;
  const Rank(this.minLevel, this.name, this.perk);
}

const hunterRanks = [
  Rank(1, 'Rookie', 'Start here'),
  Rank(4, 'Scout', '+1 Radar har game mein'),
  Rank(7, 'Tracker', 'Hiders ka "last seen" time dikhta hai'),
  Rank(10, 'Hawk', '+1 aur Radar'),
  Rank(15, 'Super Hunter', 'Gold marker + 3 Radar'),
  Rank(25, 'Legend Hunter', 'Legend title'),
];

const hiderRanks = [
  Rank(1, 'Rookie', 'Start here'),
  Rank(4, 'Shadow', '+1 Ghost (ping skip)'),
  Rank(7, 'Ghost', 'Hunter-nearby alert 400 m tak'),
  Rank(10, 'Phantom', '+1 Decoy (nakli location)'),
  Rank(15, 'Super Hider', '+1 Freeze'),
  Rank(25, 'Invisible Legend', 'Legend title'),
];

/// Level 1 at 0 XP; level n needs 50 * (n-1)^2 XP.
int levelForXp(int xp) => 1 + sqrt(max(0, xp) / 50).floor();
int xpForLevel(int level) => 50 * (level - 1) * (level - 1);

Rank rankFor(List<Rank> ranks, int level) {
  var r = ranks.first;
  for (final x in ranks) {
    if (level >= x.minLevel) r = x;
  }
  return r;
}

String hunterTitle(int xp) => rankFor(hunterRanks, levelForXp(xp)).name;
String hiderTitle(int xp) => rankFor(hiderRanks, levelForXp(xp)).name;

/// Power-up counts at the start of a game, by level.
Map<String, int> hunterPowerUps(int xp) {
  final l = levelForXp(xp);
  return {'radar': l >= 15 ? 3 : (l >= 10 ? 2 : (l >= 4 ? 2 : 1))};
}

Map<String, int> hiderPowerUps(int xp) {
  final l = levelForXp(xp);
  return {
    'ghost': l >= 4 ? 2 : 1,
    'decoy': l >= 10 ? 2 : 1,
    'freeze': l >= 15 ? 2 : 1,
  };
}

/// XP rewards
const xpCatch = 120;
const xpHunterGame = 80;
const xpHiderSurvive = 200;
const xpHiderCaught = 40;
