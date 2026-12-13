import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../match_controller.dart';
import '../view/depth.dart';

const _ink = Color(0xFF0E1A33);
const _gold = Color(0xFFF2C230);
const _soft = Color(0xB3FFFFFF);

/// Opens the field editor: tap spots on the ground to place your nine fielders.
Future<void> showFieldEditor(BuildContext context, MatchController c) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: const Color(0xFF13233F),
  isScrollControlled: true,
  builder: (context) => DarkSafeArea(child: FieldEditor(c: c)),
);

class FieldEditor extends StatefulWidget {
  const FieldEditor({super.key, required this.c});
  final MatchController c;

  @override
  State<FieldEditor> createState() => _FieldEditorState();
}

class _FieldEditorState extends State<FieldEditor> {
  late List<String> spots = List.of(
    (widget.c.customField ?? presetSetup(widget.c.field, widget.c.isTest ? 9 : widget.c.maxDeep)).spots,
  );

  MatchController get c => widget.c;

  void _toggle(String id) => setState(() {
    if (spots.contains(id)) {
      spots.remove(id);
    } else if (spots.length < 9) {
      spots.add(id);
    }
  });

  @override
  Widget build(BuildContext context) {
    final f = FieldSetup(spots);
    final why = checkField(f, c.match.rules, c.inn.oversDone, inningsOvers: c.inn.oversLimit);
    final (w, r) = customFieldEffect(f);
    final size = MediaQuery.sizeOf(context);
    final side = (size.width - 24).clamp(220.0, size.height * 0.5);
    String pct(double x) => '${x >= 1 ? '+' : ''}${((x - 1) * 100).round()}%';
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'PLACE YOUR FIELD',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
            const SizedBox(height: 4),
            Text(
              '${spots.length} of 9 placed · ${f.deepCount} deep (most ${c.isTest ? 9 : c.maxDeep} now) · '
              '${f.legCount} on the leg side',
              key: const Key('field_count'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _soft, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Center(
              child: SizedBox(
                width: side,
                height: side,
                child: _Ground(spots: spots, onTap: _toggle),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              why ?? 'Wicket chance ${pct(w)}, runs ${pct(r)} against a balanced field.',
              key: const Key('field_message'),
              textAlign: TextAlign.center,
              style: TextStyle(color: why == null ? _gold : const Color(0xFFFF8A80), fontSize: 12),
            ),
            const SizedBox(height: 8),
            const Text(
              'START FROM A READY FIELD',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final p in FieldPreset.values) ...[
                  if (p != FieldPreset.attacking) const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton(
                      key: Key('field_start_${p.name}'),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                      onPressed: () => setState(() => spots = List.of(presetSetup(p, c.isTest ? 9 : c.maxDeep).spots)),
                      child: FittedBox(child: Text('${p.name[0].toUpperCase()}${p.name.substring(1)}')),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const Key('field_use'),
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _ink),
              onPressed: why != null
                  ? null
                  : () {
                      c.setCustomField(f);
                      Navigator.pop(context);
                    },
              child: const Text('USE THIS FIELD', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The ground from above with every fielding position: filled when a fielder stands there.
class _Ground extends StatelessWidget {
  const _Ground({required this.spots, required this.onTap});
  final List<String> spots;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final k = box.maxWidth / 360;
      return Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _GroundPainter())),
          for (final p in fieldPositions)
            Positioned(
              left: (_shown[p.id]?.$1 ?? p.x) * k - _size(p) / 2,
              top: (_shown[p.id]?.$2 ?? p.y) * k - _size(p) / 2,
              child: GestureDetector(
                key: Key('fp_${p.id}'),
                onTap: () => onTap(p.id),
                child: Tooltip(
                  message: p.name,
                  child: Container(
                    width: _size(p),
                    height: _size(p),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: spots.contains(p.id) ? _gold : const Color(0x55FFFFFF),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      _short(p.id, p.name),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: spots.contains(p.id) ? _ink : Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// The close catchers stand within a few metres of each other; the editor spreads them out a
  /// little so each one can be tapped.
  static const _shown = {
    'slip1': (190.0, 258.0),
    'slip2': (216.0, 253.0),
    'slip3': (240.0, 243.0),
    'gully': (259.0, 224.0),
    'legslip': (162.0, 258.0),
    'silly': (215.0, 200.0),
    'shortleg': (147.0, 203.0),
    'shortfine': (128.0, 280.0),
    'point': (290.0, 198.0),
  };

  static double _size(FieldPos p) => p.zone == Zone.slip || p.zone == Zone.close ? 26 : 30;

  static const _labels = {
    'slip1': '1st',
    'slip2': '2nd',
    'slip3': '3rd',
    'gully': 'Gul',
    'legslip': 'LgS',
    'silly': 'SPt',
    'shortleg': 'ShL',
    'point': 'Pt',
    'cover': 'Cov',
    'midoff': 'MOf',
    'midon': 'MOn',
    'midwicket': 'MW',
    'squareleg': 'Sq',
    'shortfine': 'SFL',
    'thirdman': '3M',
    'deeppoint': 'DPt',
    'deepcover': 'DCv',
    'longoff': 'LOf',
    'longon': 'LOn',
    'deepmid': 'DMW',
    'deepsq': 'DSq',
    'fineleg': 'FL',
  };

  static String _short(String id, String name) => _labels[id] ?? name.substring(0, 3);
}

class _GroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 360;
    final centre = Offset(180 * k, 180 * k);
    canvas.drawCircle(centre, 171 * k, Paint()..color = const Color(0xFF2E7D32));
    canvas.drawCircle(
      centre,
      100 * k,
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawRect(
      Rect.fromCenter(center: Offset(180 * k, 183 * k), width: 10 * k, height: 62 * k),
      Paint()..color = const Color(0xFFD7C48A),
    );
    final text = TextPainter(
      text: const TextSpan(
        text: 'OFF SIDE →',
        style: TextStyle(color: Color(0x99FFFFFF), fontSize: 10, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(size.width - text.width - 4, 4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
