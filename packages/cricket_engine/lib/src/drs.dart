/// The Decision Review System.
///
/// Umpires are not perfect: some true lbws and edges are given not out, and a few appeals on
/// harmless balls are given out. Each side has a fixed number of unsuccessful reviews per innings
/// (2 in T20I and ODI, 3 in Tests). A review shows the truth, except on "umpire's call" (a marginal
/// lbw), where the on-field decision stands and the review is kept.
class Review {
  /// 'lbw' or 'caught behind'.
  final String kind;

  /// What really happened.
  final bool trulyOut;

  /// The on-field decision.
  final bool umpireOut;

  /// Marginal lbw: a review keeps the on-field decision and the review.
  final bool umpiresCall;

  /// Whether a computer coach would review (drawn with the ball so replays match).
  final bool aiWouldReview;

  /// Picks which check fails on a not-out lbw.
  final double variety;

  final String batting, fielding;

  /// The team that reviewed, or null.
  String? reviewedBy;

  /// False while the human coach is still deciding whether to review.
  bool resolved = false;

  Review(
    this.kind,
    this.trulyOut,
    this.umpireOut,
    this.umpiresCall,
    this.aiWouldReview,
    this.variety,
    this.batting,
    this.fielding,
  );

  /// The side that can review: the batters when given out, the fielders when an appeal is turned down.
  String get challenger => umpireOut ? batting : fielding;

  bool get reviewed => reviewedBy != null;
  bool get finalOut => !reviewed || umpiresCall ? umpireOut : trulyOut;
  bool get overturned => reviewed && finalOut != umpireOut;

  /// A review is used up only when it fails and was not umpire's call.
  bool get reviewLost => reviewed && !overturned && !umpiresCall;

  String get umpireText => umpireOut ? 'OUT' : 'NOT OUT';

  /// The ball-tracking or edge checks, in the order the third umpire shows them.
  List<(String, String)> get checks {
    if (kind == 'caught behind') {
      return trulyOut
          ? const [('UltraEdge', 'EDGE'), ('Catch', 'CLEAN')]
          : [('UltraEdge', 'NO EDGE'), if (variety < 0.5) ('Ball hit', 'PAD ONLY')];
    }
    if (umpiresCall) return const [('Pitching', 'IN LINE'), ('Impact', 'IN LINE'), ('Wickets', "UMPIRE'S CALL")];
    if (trulyOut) return const [('Pitching', 'IN LINE'), ('Impact', 'IN LINE'), ('Wickets', 'HITTING')];
    if (variety < 0.35) return const [('Pitching', 'OUTSIDE LEG')];
    if (variety < 0.7) return const [('Pitching', 'IN LINE'), ('Impact', 'OUTSIDE OFF')];
    return const [('Pitching', 'IN LINE'), ('Impact', 'IN LINE'), ('Wickets', 'MISSING')];
  }

  /// The third umpire's final word, as shown on the big screen.
  String get verdict {
    final base = finalOut ? 'OUT' : 'NOT OUT';
    if (umpiresCall) return "$base · UMPIRE'S CALL";
    if (overturned) return '$base · OVERTURNED';
    return '$base · REVIEW LOST';
  }
}
