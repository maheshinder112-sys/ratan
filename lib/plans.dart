import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Emails that can open the Admin panel.
const adminEmails = <String>['priyyanshuuuu@gmail.com'];

bool get isAdmin {
  final e = FirebaseAuth.instance.currentUser?.email?.toLowerCase();
  return e != null && adminEmails.map((x) => x.toLowerCase()).contains(e);
}

DocumentReference<Map<String, dynamic>> get appConfigRef =>
    FirebaseFirestore.instance.collection('config').doc('app');
CollectionReference<Map<String, dynamic>> get paymentsRef =>
    FirebaseFirestore.instance.collection('payments');

enum Plan { free, pro, vip }

Plan planFromString(String? s) =>
    s == 'vip' ? Plan.vip : (s == 'pro' ? Plan.pro : Plan.free);

String planLabel(Plan p) => p == Plan.vip ? 'VIP' : (p == Plan.pro ? 'PRO' : 'FREE');

/// The plan a user has right now (expired plans count as Free).
Plan activePlan(Map<String, dynamic> user) {
  final p = planFromString(user['plan'] as String?);
  if (p == Plan.free) return Plan.free;
  final until = ((user['planUntil'] ?? 0) as num).toInt();
  if (until != 0 && until < DateTime.now().millisecondsSinceEpoch) return Plan.free;
  return p;
}

bool atLeast(Plan have, Plan need) => have.index >= need.index;

/// Default UPI ID for payments (the admin can change it in the app).
const defaultUpiId = '7717465541@fam';

/// Default prices (rupees). The admin can change them in the app.
const defaultPrices = {
  'pro_month': 49,
  'pro_year': 399,
  'vip_month': 99,
  'vip_year': 799,
};

const proPerks = [
  'All 4 game modes (Shrinking Zone, Infection)',
  'Up to 6 teams and 15 players per game',
  '90-minute games and 5 km play areas',
  'Faster pings: every 1 or 2 minutes',
  'Name your game room',
  'One-tap Rematch with the same settings',
  'Match history of your last 20 games',
  'Advanced stats: catch rate, survival rate',
  'PRO badge next to your name',
  'No ads, ever',
];

const vipPerks = [
  'Everything in PRO',
  'Up to 30 players per game',
  '4 exclusive gold VIP avatars',
  'Gold VIP badge and gold name in every game',
  'Choose your own map marker colour',
  'Priority support on WhatsApp',
  'Early access to new game modes',
];

const freePerks = [
  'Classic and Night Hunt modes',
  '2 teams, 8 players, games up to 60 min',
  'All power-ups — same for everyone, no pay-to-win',
];

/// Game modes and limits by plan.
const proModes = {'zone', 'infection'};
int maxTeams(Plan p) => p == Plan.free ? 2 : 6;
int maxMinutes(Plan p) => p == Plan.free ? 60 : 90;
int maxPlayers(Plan p) => p == Plan.vip ? 30 : (p == Plan.pro ? 15 : 8);
List<int> pingChoices(Plan p) => p == Plan.free ? [3, 5] : [1, 2, 3, 5];
List<double> areaChoices(Plan p) => p == Plan.free ? [0.5, 1.0, 1.5, 3.0] : [0.5, 1.0, 1.5, 3.0, 5.0];

/// VIP map marker colours.
const markerColors = <String, int>{
  'Silver': 0xFFE6E9F0,
  'Gold': 0xFFF2C45A,
  'Crimson': 0xFFFF5A6E,
  'Emerald': 0xFF4ADE9B,
  'Violet': 0xFFB18CFF,
  'Cyan': 0xFF4FD6FF,
};

/// Suggested avatars. VIP-only ones are last.
const freeAvatars = ['fox', 'owl', 'cat', 'bear', 'eagle', 'ninja', 'ghost', 'robot'];
const vipAvatars = ['tiger', 'dragon', 'phantom', 'king'];

/// Quick emotes players can send during a game.
const freeEmotes = [
  'Catch me if you can!',
  'Too slow!',
  'I see you...',
  'Over here!',
  'Help me!',
  'Split up!',
  'Good game!',
  'Run!',
];
const vipEmotes = [
  'The wolf is coming',
  'You will never find me',
  'Bow to the King',
  'Legends never get caught',
];
