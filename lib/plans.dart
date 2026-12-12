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

/// Default prices (rupees). The admin can change them in the app.
const defaultPrices = {
  'pro_month': 49,
  'pro_year': 399,
  'vip_month': 99,
  'vip_year': 799,
};

const proPerks = [
  'All 4 game modes (Shrinking Zone, Infection)',
  'Up to 6 teams in your games',
  '90-minute games',
  'Advanced stats on your profile',
  'PRO badge next to your name',
];

const vipPerks = [
  'Everything in PRO',
  '4 exclusive gold VIP avatars',
  'Gold VIP badge and name',
  'Early access to new modes',
];

const freePerks = [
  'Classic and Night Hunt modes',
  '2 teams, games up to 60 min',
  'All power-ups — no pay-to-win',
];

/// Game modes and limits by plan.
const proModes = {'zone', 'infection'};
int maxTeams(Plan p) => p == Plan.free ? 2 : 6;
int maxMinutes(Plan p) => p == Plan.free ? 60 : 90;

/// Suggested avatars. VIP-only ones are last.
const freeAvatars = ['fox', 'owl', 'cat', 'bear', 'eagle', 'ninja', 'ghost', 'robot'];
const vipAvatars = ['tiger', 'dragon', 'phantom', 'king'];
