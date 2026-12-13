import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../match_controller.dart';
import '../view/depth.dart';

const _panel = Color(0xFF13233F);
const _card = Color(0xFF1B2F55);
const _gold = Color(0xFFF2C230);
const _soft = Color(0xB3FFFFFF);
const _bad = Color(0xFFFF8A80);

/// Opens the spell planner for the rest of this innings.
void showSpellPlanner(BuildContext context, MatchController c) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: _panel,
    isScrollControlled: true,
    builder: (context) => DarkSafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.86,
        child: SpellPlanner(c: c),
      ),
    ),
  );
}

/// Plan the bowling in pairs: each spell is two bowlers, one from each end, for a number of overs.
class SpellPlanner extends StatefulWidget {
  const SpellPlanner({super.key, required this.c});
  final MatchController c;

  @override
  State<SpellPlanner> createState() => _SpellPlannerState();
}

class _SpellPlannerState extends State<SpellPlanner> {
  MatchController get c => widget.c;
  late int from;
  late List<Spell> spells;

  @override
  void initState() {
    super.initState();
    _load(c.editablePlan);
  }

  void _load(SpellPlan p) {
    from = p.from;
    spells = List.of(p.spells);
  }

  SpellPlan get _plan => SpellPlan(from, spells);
  int get _cap => c.match.rules.bowlerCap;
  bool get _test => c.isTest;

  String _short(String id) {
    final parts = c.nameOf(id).split(' ');
    return parts.length > 1 ? parts.sublist(1).join(' ') : parts.first;
  }

  int get _defaultLength => _test ? 6 : (c.match.rules.overs <= 20 ? 4 : 10);

  void _add() {
    final last = spells.isEmpty ? null : spells.last;
    final busy = {
      if (last != null) ...[last.a, last.b],
    };
    final pick = c.spellCandidates.where((p) => !busy.contains(p.id)).take(2).toList();
    if (pick.length < 2) return;
    final left = _test ? _defaultLength : c.match.rules.overs - from - _plan.overs;
    setState(
      () => spells.add(Spell(pick[0].id, pick[1].id, left > 0 ? left.clamp(1, _defaultLength) : _defaultLength)),
    );
  }

  void _setLength(int i, int n) {
    if (n < 1) return;
    setState(() => spells[i] = Spell(spells[i].a, spells[i].b, n));
  }

  Future<void> _pick(int i, bool first) async {
    final s = spells[i];
    final planned = _plan.planned;
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      builder: (context) => DarkSafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'SPELL ${i + 1}: ${first ? 'FIRST' : 'SECOND'} END',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
            ),
            for (final p in c.spellCandidates)
              ListTile(
                key: Key('pick_${p.id}'),
                title: Text(
                  p.name,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _test
                      ? '${planned[p.id] ?? 0} overs planned · ${c.inn.bowlerOvers[p.id] ?? 0} bowled'
                      : '${(c.inn.bowlerOvers[p.id] ?? 0) + (planned[p.id] ?? 0)}/$_cap overs with this plan',
                  style: const TextStyle(color: _soft),
                ),
                trailing: (first ? s.a : s.b) == p.id ? const Icon(Icons.check_circle, color: _gold) : null,
                onTap: () => Navigator.pop(context, p.id),
              ),
          ],
        ),
      ),
    );
    if (id == null || !mounted) return;
    setState(() => spells[i] = first ? Spell(id, s.b, s.overs) : Spell(s.a, id, s.overs));
  }

  @override
  Widget build(BuildContext context) {
    final problems = c.planProblems(_plan);
    final planned = _plan.planned;
    final end = from + _plan.overs;
    final left = _test ? 0 : c.match.rules.overs - end;
    final starts = <int>[];
    var at = from;
    for (final s in spells) {
      starts.add(at);
      at += s.overs;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
          child: Text(
            from == 0 ? 'PLAN YOUR SPELLS' : 'PLAN THE REST FROM OVER ${from + 1}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'Bowlers work in pairs, one from each end. The first name bowls the first over of the spell.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _soft, fontSize: 12),
          ),
        ),
        Expanded(
          child: ListView(
            key: const Key('spell_list'),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final (i, s) in spells.indexed) ...[
                _SpellCard(
                  index: i,
                  first: starts[i],
                  spell: s,
                  name: _short,
                  onPick: (first) => _pick(i, first),
                  onLength: (n) => _setLength(i, n),
                  onRemove: () => setState(() => spells.removeAt(i)),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('plan_add'),
                      onPressed: _add,
                      icon: const Icon(Icons.add, color: _gold),
                      label: const Text(
                        'ADD SPELL',
                        style: TextStyle(color: _gold, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('plan_reset'),
                      onPressed: () => setState(() => _load(c.suggestedPlan)),
                      icon: const Icon(Icons.auto_fix_high, color: Colors.white70),
                      label: const Text(
                        'SUGGEST',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              if (left > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Overs ${end + 1}–${c.match.rules.overs} are not planned: the computer picks those.',
                    style: const TextStyle(color: _soft, fontSize: 12),
                  ),
                ),
              if (_test)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'After over $end the computer picks, until you plan again.',
                    style: const TextStyle(color: _soft, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0x33FFFFFF))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                [
                  for (final e in planned.entries)
                    '${_short(e.key)} ${_test ? e.value : (c.inn.bowlerOvers[e.key] ?? 0) + e.value}${_test ? '' : '/$_cap'}',
                ].join(' · '),
                key: const Key('plan_totals'),
                style: const TextStyle(color: _soft, fontSize: 12),
              ),
              for (final p in problems.take(2))
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    p,
                    style: const TextStyle(color: _bad, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              if (problems.length > 2)
                Text(
                  'and ${problems.length - 2} more to fix',
                  style: const TextStyle(color: _bad, fontSize: 12, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: FilledButton(
                  key: const Key('plan_use'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _gold,
                    foregroundColor: const Color(0xFF0E1A33),
                    disabledBackgroundColor: const Color(0xFF3A4A66),
                    disabledForegroundColor: Colors.white54,
                    minimumSize: const Size.fromHeight(46),
                  ),
                  onPressed: problems.isEmpty && spells.isNotEmpty
                      ? () {
                          c.setPlan(_plan);
                          Navigator.pop(context);
                        }
                      : null,
                  child: const FittedBox(
                    child: Text('USE THIS PLAN', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: OutlinedButton(
                  key: const Key('plan_computer'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  onPressed: () {
                    c.setPlan(SpellPlan(c.inn.oversDone, const []));
                    Navigator.pop(context);
                  },
                  child: const FittedBox(
                    child: Text(
                      'COMPUTER PICKS',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpellCard extends StatelessWidget {
  const _SpellCard({
    required this.index,
    required this.first,
    required this.spell,
    required this.name,
    required this.onPick,
    required this.onLength,
    required this.onRemove,
  });
  final int index, first;
  final Spell spell;
  final String Function(String id) name;
  final void Function(bool first) onPick;
  final void Function(int) onLength;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    Widget who(String id, bool isFirst) => Expanded(
      child: Raised(
        key: Key('spell_${index}_${isFirst ? 'a' : 'b'}'),
        color: const Color(0xFF223A66),
        radius: 10,
        onTap: () => onPick(isFirst),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          child: Column(
            children: [
              Text(
                isFirst ? 'FIRST END' : 'OTHER END',
                style: const TextStyle(color: _soft, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1),
              ),
              const SizedBox(height: 2),
              Text(
                name(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
      ),
    );
    final last = first + spell.overs;
    return Container(
      key: Key('spell_$index'),
      padding: const EdgeInsets.fromLTRB(10, 2, 4, 8),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'SPELL ${index + 1} · OVERS ${first + 1}–$last',
                    maxLines: 1,
                    style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                child: _Step(key: Key('spell_${index}_remove'), icon: Icons.close, size: 30, onTap: onRemove),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6, bottom: 8),
            child: Row(children: [who(spell.a, true), const SizedBox(width: 6), who(spell.b, false)]),
          ),
          Row(
            children: [
              _Step(
                key: Key('spell_${index}_minus'),
                icon: Icons.remove,
                onTap: spell.overs > 1 ? () => onLength(spell.overs - 1) : null,
              ),
              SizedBox(
                width: 72,
                child: Text(
                  '${spell.overs} over${spell.overs == 1 ? '' : 's'}',
                  key: Key('spell_${index}_overs'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
              ),
              _Step(key: Key('spell_${index}_plus'), icon: Icons.add, onTap: () => onLength(spell.overs + 1)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    spell.a == spell.b
                        ? ''
                        : '${name(spell.a)} ${spell.share[spell.a]} · ${name(spell.b)} ${spell.share[spell.b]}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _soft, fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A round 3D step button with room around it, so it never covers the label beside it.
class _Step extends StatelessWidget {
  const _Step({super.key, required this.icon, required this.onTap, this.size = 36});
  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: IconButton(
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tight(Size.square(size)),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      iconSize: size * 0.55,
      onPressed: onTap,
      icon: Icon(icon),
    ),
  );
}
