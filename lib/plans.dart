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

String planLabel(Plan p) => p == Plan.vip ? 'PASS' : (p == Plan.pro ? 'PRO' : 'FREE');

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
  'pass': 79,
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
  'Priority support on WhatsApp',
  'Early access to new game modes',
];

const freePerks = [
  'Classic and Night Hunt modes',
  '2 teams, 8 players, games up to 60 min',
  'All power-ups — same for everyone, no pay-to-win',
];

/// Game modes and limits by plan.
const proModes = {'zone', 'infection', 'imposter'};
int maxTeams(Plan p) => p == Plan.free ? 2 : 6;
int maxMinutes(Plan p) => p == Plan.free ? 60 : 90;
int maxPlayers(Plan p) => p == Plan.vip ? 30 : (p == Plan.pro ? 15 : 8);
List<int> pingChoices(Plan p) => p == Plan.free ? [3, 5] : [1, 2, 3, 5];
List<double> areaChoices(Plan p) => p == Plan.free ? [0.5, 1.0, 1.5, 3.0] : [0.5, 1.0, 1.5, 3.0, 5.0];

/// Map pin and name colours. Free: White. PRO: first 4. VIP: all.
const markerColors = <String, int>{
  'White': 0xFFF2F2F2,
  'Ice': 0xFF8FD3FF,
  'Mint': 0xFF7EE0B5,
  'Rose': 0xFFFF9EB5,
  'Gold': 0xFFE8C872,
  'Violet': 0xFFB9A2FF,
  'Coral': 0xFFFF9A76,
};

int colorsAllowed(Plan p) => p == Plan.free ? 1 : (p == Plan.pro ? 4 : markerColors.length);

/// Suggested avatars. VIP-only ones are last.
const freeAvatars = ['fox', 'wolf', 'owl', 'cat', 'bear', 'panda', 'eagle', 'ninja', 'ghost', 'robot', 'frog', 'penguin', 'monkey', 'koala', 'alien', 'rabbit'];
const vipAvatars = ['tiger', 'dragon', 'phantom', 'king', 'lion', 'unicorn', 'trex', 'shark'];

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
