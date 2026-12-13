import 'package:material_ui/material_ui.dart';

/// A small caps heading over a group of rows, with an optional hint under it.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.hint, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 6)});
  final String title;
  final String? hint;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: t.textTheme.labelMedium!.copyWith(
              color: t.colorScheme.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, style: t.textTheme.bodySmall!.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}
