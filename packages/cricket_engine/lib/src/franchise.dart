/// A T20 franchise league: eight original city sides, a player auction, then a league with
/// semi-finals and a final. Team names, short codes and kit colours are this game's own.
library;

import 'dart:math' as math;

import 'coaching.dart';
import 'competition.dart';
import 'data.dart';

class Franchise {
  final String name, short;

  /// Kit colours as ARGB integers: shirt, trim.
  final int primary, secondary;
  const Franchise(this.name, this.short, this.primary, this.secondary);
}

const List<Franchise> franchises = [
  Franchise('Harbour Hawks', 'HHK', 0xFF0B4F8A, 0xFFF2C14E),
  Franchise('Desert Falcons', 'DFC', 0xFFC8742B, 0xFF2B2B2B),
  Franchise('Hill Tigers', 'HTG', 0xFF2E7D32, 0xFFFF8F00),
  Franchise('River Kings', 'RVK', 0xFF5E35B1, 0xFFE0E0E0),
  Franchise('Coastal Chargers', 'CCH', 0xFF00838F, 0xFFFFEB3B),
  Franchise('Plains Panthers', 'PPN', 0xFF37474F, 0xFF4DD0E1),
  Franchise('Lakeside Lions', 'LLN', 0xFFB71C1C, 0xFFFFD54F),
  Franchise('Monsoon Mavericks', 'MMV', 0xFF1A237E, 0xFF80CBC4),
];

Franchise? franchiseByName(String name) {
  for (final f in franchises) {
    if (f.name == name) return f;
  }
  return null;
}

const CompetitionDef franchiseLeagueDef = CompetitionDef(
  'franchise',
  'Franchise League',
  'Build a squad at the auction, then play every side once, semi-finals and a final.',
  ['T20I'],
  [
    'Harbour Hawks',
    'Desert Falcons',
    'Hill Tigers',
    'River Kings',
    'Coastal Chargers',
    'Plains Panthers',
    'Lakeside Lions',
    'Monsoon Mavericks',
  ],
  8,
  8,
  knockout: 'semis',
);

/// One player's worth at auction: the better of their batting and bowling, plus a share of the other.
double auctionValue(Player p) =>
    math.max(p.batRating, p.bowlRating) + 0.35 * math.min(p.batRating, p.bowlRating).toDouble();

/// Opening price in credits.
int basePrice(Player p) {
  final v = auctionValue(p);
  if (v >= 85) return 100;
  if (v >= 75) return 75;
  if (v >= 65) return 50;
  if (v >= 55) return 30;
  return 20;
}

/// The step from one bid to the next.
int bidStep(int price) => price < 100 ? 5 : (price < 500 ? 10 : 25);

class Auction {
  static const budgetStart = 1000, minSquad = 12, maxSquad = 16, minPrice = 20;

  final List<String> teams;
  final String you;
  final int seed;

  /// Player ids in the order they come up.
  final List<String> lots;
  final Map<String, Player> pool;
  final Map<String, List<String>> squads = {};
  final Map<String, int> budget = {};
  final Map<String, int> paid = {};
  final List<String> log = [];
  final List<String> unsold = [];
  int lot = 0;
  bool youAuto = false;

  /// The side leading on the current lot ('' when nobody has bid) and the price.
  String leader = '';
  int price = 0;
  final Map<String, int> _max = {};

  Auction._(this.teams, this.you, this.seed, this.lots, this.pool) {
    for (final t in teams) {
      squads[t] = [];
      budget[t] = budgetStart;
    }
  }

  /// A new auction with the best [poolSize] real players from [players].
  factory Auction.start(List<Player> players, String you, int seed, {int poolSize = 136}) {
    final real = players.where((p) => !p.fictional).toList()
      ..sort((a, b) => auctionValue(b).compareTo(auctionValue(a)));
    final picked = real.take(poolSize).toList();
    // sets of eight by worth, shuffled inside each set
    final lots = <String>[];
    for (var i = 0; i < picked.length; i += 8) {
      final set = picked.sublist(i, math.min(i + 8, picked.length))
        ..sort((a, b) => hashRand(seed + a.id.hashCode, i).compareTo(hashRand(seed + b.id.hashCode, i)));
      lots.addAll(set.map((p) => p.id));
    }
    final a = Auction._(franchiseLeagueDef.defaultTeams, you, seed, lots, {for (final p in picked) p.id: p});
    a._open();
    return a;
  }

  bool get finished => lot >= lots.length;
  Player? get current => finished ? null : pool[lots[lot]];

  /// Credits a side can spend on one player now, keeping the minimum price for each place still needed.
  int spendable(String t) {
    final have = squads[t]!.length;
    if (have >= maxSquad) return 0;
    final need = minSquad - have - 1;
    final reserve = minPrice * (need > 0 ? need : 0);
    final left = budget[t]! - reserve;
    return left > 0 ? left : 0;
  }

  int _bowlers(String t) => squads[t]!.where((id) => pool[id]!.bowls).length;
  int _batters(String t) => squads[t]!.where((id) => pool[id]!.batRating >= 55).length;

  /// The most a computer side will pay for [p].
  int _valuation(String t, Player p) {
    final v = (auctionValue(p) - 40).clamp(0, 60) / 60;
    var worth = 20 + v * v * 180;
    if (p.bowls && _bowlers(t) < 6) worth *= 1.2;
    if (p.batRating >= 55 && _batters(t) < 6) worth *= 1.2;
    if (squads[t]!.length >= 14) worth *= 0.6;
    worth *= 0.8 + 0.4 * hashRand(seed + teams.indexOf(t) * 101, lot);
    // keep money for the places still to fill: each side has its own limit per place, 1.8 to 3.2 times its purse left per place
    final places = math.max(1, minSquad - squads[t]!.length);
    worth = math.min(worth, budget[t]! / places * (1.8 + 1.4 * hashRand(seed * 7 + teams.indexOf(t), 3)));
    // no side spends more than a quarter of its purse on one player
    return math.min(math.min(worth.round(), budgetStart ~/ 4), spendable(t));
  }

  bool _computer(String t) => t != you || youAuto;

  void _open() {
    _max.clear();
    leader = '';
    if (finished) return;
    final p = current!;
    price = basePrice(p);
    for (final t in teams) {
      if (_computer(t)) _max[t] = _valuation(t, p);
    }
    _proxy(price, null);
  }

  /// Computer sides bid against each other (and against [standing], your bid) until one is left.
  void _proxy(int floor, int? standing) {
    final bidders = _max.entries.where((e) => e.value >= (standing == null ? floor : floor + bidStep(floor))).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (bidders.isEmpty) {
      if (standing != null) {
        leader = you;
        price = standing;
      }
      return;
    }
    final top = bidders.first;
    final rival = [?standing, if (bidders.length > 1) bidders[1].value];
    final against = rival.isEmpty ? null : rival.reduce(math.max);
    leader = top.key;
    price = against == null ? floor : math.min(top.value, math.max(floor, against + bidStep(against)));
  }

  /// What your next bid would be, or null when you cannot bid.
  int? get yourNextBid {
    if (finished || youAuto || leader == you) return null;
    final next = leader.isEmpty ? price : price + bidStep(price);
    return spendable(you) >= next ? next : null;
  }

  /// You bid the next step; computer sides may answer.
  void bid() {
    final b = yourNextBid;
    if (b == null) return;
    _proxy(b, b);
  }

  /// Closes the current lot: the leader buys, or the player goes unsold. Opens the next lot.
  void settle() {
    if (finished) return;
    final p = current!;
    if (leader.isEmpty) {
      unsold.add(p.id);
      log.add('${p.name} unsold');
    } else {
      squads[leader]!.add(p.id);
      budget[leader] = budget[leader]! - price;
      paid[p.id] = price;
      log.add('${p.name} to $leader for $price');
    }
    lot++;
    _open();
  }

  /// The computer bids for your side for the rest of the auction.
  void autoFinish() {
    youAuto = true;
    _open();
    while (!finished) {
      settle();
    }
    fillSquads();
  }

  /// After the last lot: every side short of [minSquad], or of six bowlers, takes unsold players
  /// at the minimum price. Returns the sides that were filled this way.
  List<String> fillSquads() {
    final filled = <String>[];
    final spare = [...unsold.map((id) => pool[id]!)]..sort((a, b) => auctionValue(b).compareTo(auctionValue(a)));
    for (final t in teams) {
      var took = false;
      while ((squads[t]!.length < minSquad || _bowlers(t) < 6) && squads[t]!.length < maxSquad) {
        final needBowler = _bowlers(t) < 6;
        final i = spare.indexWhere((p) => !needBowler || p.bowls);
        if (i < 0) break;
        final p = spare.removeAt(i);
        squads[t]!.add(p.id);
        budget[t] = math.max(0, budget[t]! - minPrice);
        paid[p.id] = minPrice;
        unsold.remove(p.id);
        took = true;
      }
      if (took) filled.add(t);
    }
    return filled;
  }

  List<Player> squad(String t) => [for (final id in squads[t]!) pool[id]!];

  Map<String, dynamic> toJson() => {
    'you': you,
    'seed': seed,
    'lots': lots,
    'lot': lot,
    'auto': youAuto,
    'sq': squads,
    'b': budget,
    'paid': paid,
    'log': log.length > 200 ? log.sublist(log.length - 200) : log,
    'un': unsold,
    'leader': leader,
    'price': price,
    'max': _max,
  };

  /// Restores an auction; [players] must hold every player in the pool.
  factory Auction.fromJson(Map<String, dynamic> j, Map<String, Player> players) {
    final lots = List<String>.from(j['lots'] as List);
    final a = Auction._(franchiseLeagueDef.defaultTeams, j['you'] as String, j['seed'] as int, lots, {
      for (final id in lots) id: players[id]!,
    });
    a
      ..lot = j['lot'] as int
      ..youAuto = j['auto'] as bool? ?? false
      ..leader = j['leader'] as String? ?? ''
      ..price = j['price'] as int? ?? 0;
    (j['sq'] as Map).forEach((k, v) => a.squads[k as String] = List<String>.from(v as List));
    (j['b'] as Map).forEach((k, v) => a.budget[k as String] = v as int);
    (j['paid'] as Map? ?? const {}).forEach((k, v) => a.paid[k as String] = v as int);
    (j['max'] as Map? ?? const {}).forEach((k, v) => a._max[k as String] = v as int);
    a.log.addAll(List<String>.from(j['log'] as List? ?? const []));
    a.unsold.addAll(List<String>.from(j['un'] as List? ?? const []));
    return a;
  }
}

/// The whole franchise season: the auction, then the league.
class FranchiseSeason {
  final String you;
  final int seed;
  final Auction auction;
  Competition? league;
  FranchiseSeason._(this.you, this.seed, this.auction, this.league);

  factory FranchiseSeason.start(List<Player> players, String you, int seed) {
    if (franchiseByName(you) == null) throw ArgumentError('not a franchise: $you');
    return FranchiseSeason._(you, seed, Auction.start(players, you, seed), null);
  }

  bool get auctionDone => auction.finished;

  /// Starts the league once the auction is over. Squads are filled first.
  Competition startLeague() {
    if (!auction.finished) throw StateError('the auction is still going');
    auction.fillSquads();
    return league ??= Competition.tournament(franchiseLeagueDef, 'T20I', you, franchiseLeagueDef.defaultTeams, seed);
  }

  List<Player> squad(String team) => auction.squad(team);

  Map<String, dynamic> toJson() => {'you': you, 'seed': seed, 'a': auction.toJson(), 'l': league?.toJson()};

  factory FranchiseSeason.fromJson(Map<String, dynamic> j, Map<String, Player> players) => FranchiseSeason._(
    j['you'] as String,
    j['seed'] as int,
    Auction.fromJson(j['a'] as Map<String, dynamic>, players),
    j['l'] == null ? null : Competition.fromJson(j['l'] as Map<String, dynamic>),
  );
}
