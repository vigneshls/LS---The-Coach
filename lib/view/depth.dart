import 'package:material_ui/material_ui.dart';

/// 3D buttons without new colours: every button keeps its own colour, and only light and shade are
/// laid over it. Light falls from above, so the top shines, the foot has a darker lip and the button
/// casts a shadow. Pressed, the shading turns over and the shadow goes, so the button sinks in.
class Bevel extends StatelessWidget {
  const Bevel({super.key, required this.pressed, required this.radius, this.enabled = true, this.child});
  final bool pressed, enabled;
  final BorderRadius radius;
  final Widget? child;

  static const _up = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x4DFFFFFF), Color(0x14FFFFFF), Color(0x00000000), Color(0x00000000), Color(0x47000000)],
    stops: [0, 0.42, 0.55, 0.88, 0.9],
  );
  static const _down = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x38000000), Color(0x0A000000), Color(0x00000000), Color(0x14FFFFFF)],
    stops: [0, 0.3, 0.6, 1],
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(borderRadius: radius, gradient: enabled ? (pressed ? _down : _up) : null),
    child: child,
  );
}

/// Adds the 3D look to every button, chip and icon button through the app's theme.
ThemeData withDepth(ThemeData t) {
  ButtonStyle depth(double radius, {double lift = 5}) => ButtonStyle(
    elevation: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.disabled) ? 0 : (s.contains(WidgetState.pressed) ? 0.5 : lift),
    ),
    shadowColor: const WidgetStatePropertyAll(Color(0xFF000000)),
    backgroundBuilder: (context, states, child) => Bevel(
      pressed: states.contains(WidgetState.pressed),
      enabled: !states.contains(WidgetState.disabled),
      radius: BorderRadius.circular(radius),
      child: child,
    ),
  );
  // An outlined button keeps its outline; it now sits on the page's own surface colour so it can
  // stand up off the page like the others.
  final outlined = depth(999).copyWith(backgroundColor: WidgetStatePropertyAll(t.colorScheme.surface));
  final surface = WidgetStatePropertyAll(t.colorScheme.surface);
  final segmented = ButtonStyle(
    backgroundBuilder: (context, states, child) => Bevel(
      pressed: states.contains(WidgetState.pressed),
      enabled: !states.contains(WidgetState.disabled),
      radius: BorderRadius.zero,
      child: child,
    ),
  );
  return t.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: depth(999)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined),
    textButtonTheme: TextButtonThemeData(
      style: (t.textButtonTheme.style ?? const ButtonStyle()).merge(
        depth(999, lift: 3).copyWith(backgroundColor: surface),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: depth(999, lift: 2).copyWith(backgroundColor: surface)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: (t.segmentedButtonTheme.style ?? const ButtonStyle()).merge(segmented),
    ),
    chipTheme: t.chipTheme.copyWith(elevation: 3, pressElevation: 0, shadowColor: const Color(0xFF000000)),
  );
}

/// The app's look: today's green colours, a compact professional layout and 3D buttons.
ThemeData appTheme() {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B6B3A)),
    useMaterial3: true,
    visualDensity: VisualDensity.compact,
  );
  final c = base.colorScheme;
  final txt = base.textTheme;
  const pill = StadiumBorder();
  final buttonSize = WidgetStatePropertyAll(const Size(64, 46));
  final buttonText = WidgetStatePropertyAll(txt.labelLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w700));
  final t = base.copyWith(
    textTheme: txt.copyWith(
      headlineSmall: txt.headlineSmall!.copyWith(fontWeight: FontWeight.w800),
      titleLarge: txt.titleLarge!.copyWith(fontWeight: FontWeight.w800, fontSize: 20),
      titleMedium: txt.titleMedium!.copyWith(fontWeight: FontWeight.w700),
      titleSmall: txt.titleSmall!.copyWith(fontWeight: FontWeight.w700),
      labelLarge: txt.labelLarge!.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      toolbarHeight: 52,
      titleSpacing: 4,
      backgroundColor: c.surface,
      surfaceTintColor: c.surface,
      scrolledUnderElevation: 3,
      shadowColor: const Color(0x33000000),
      titleTextStyle: txt.titleLarge!.copyWith(fontWeight: FontWeight.w800, fontSize: 19, color: c.onSurface),
    ),
    listTileTheme: const ListTileThemeData(
      dense: true,
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 6,
      visualDensity: VisualDensity.compact,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: c.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.outlineVariant),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.outlineVariant, thickness: 0.6, space: 1),
    dialogTheme: DialogThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    tabBarTheme: TabBarThemeData(
      labelStyle: txt.titleSmall!.copyWith(fontWeight: FontWeight.w800),
      unselectedLabelStyle: txt.titleSmall,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    chipTheme: ChipThemeData(
      labelStyle: txt.labelLarge!.copyWith(fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        textStyle: WidgetStatePropertyAll(txt.labelLarge!.copyWith(fontWeight: FontWeight.w700)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(minimumSize: buttonSize, textStyle: buttonText, shape: const WidgetStatePropertyAll(pill)),
    ),
  );
  final d = withDepth(t);
  const roomy = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 10));
  ButtonStyle sized(ButtonStyle? s) => s!.copyWith(minimumSize: buttonSize, textStyle: buttonText, padding: roomy);
  return d.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: sized(d.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: sized(d.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: sized(d.textButtonTheme.style)),
  );
}

/// A tappable face for the match screen's own buttons, with the same 3D look: it stands up on a lip
/// and sinks when pressed.
class Raised extends StatefulWidget {
  const Raised({super.key, required this.color, required this.onTap, required this.child, this.radius = 12});
  final Color color;
  final VoidCallback? onTap;
  final Widget child;
  final double radius;

  @override
  State<Raised> createState() => _RaisedState();
}

class _RaisedState extends State<Raised> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(widget.radius);
    final on = widget.onTap != null;
    final pressed = _down && on;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 70),
      padding: EdgeInsets.only(top: pressed ? 3 : 0, bottom: pressed ? 0 : 3),
      child: Material(
        color: widget.color,
        borderRadius: r,
        elevation: on ? (pressed ? 0.5 : 5) : 0,
        shadowColor: const Color(0xFF000000),
        child: Bevel(
          pressed: pressed,
          enabled: on,
          radius: r,
          child: InkWell(
            borderRadius: r,
            onTap: widget.onTap,
            onHighlightChanged: (v) => setState(() => _down = v),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// The raised colour that the match panels already use for their cards and pickers.
const darkRaised = Color(0xFF223A66);

/// Secondary, outline, text and icon buttons on the dark match panels. The light theme puts them on
/// the page's light surface, which hid their white labels. Here they sit on the panels' own raised
/// navy, with white text and icons and a faint edge, and keep the 3D light and shade.
ThemeData darkPanel(ThemeData t) {
  final fill = WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.disabled) ? darkRaised.withValues(alpha: 0.45) : darkRaised,
  );
  final ink = WidgetStateProperty.resolveWith(
    (s) => s.contains(WidgetState.disabled) ? const Color(0x61FFFFFF) : const Color(0xFFFFFFFF),
  );
  const edge = WidgetStatePropertyAll(BorderSide(color: Color(0x3DFFFFFF)));
  final style = ButtonStyle(backgroundColor: fill, foregroundColor: ink, iconColor: ink);
  return t.copyWith(
    outlinedButtonTheme: OutlinedButtonThemeData(style: style.copyWith(side: edge).merge(t.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: style.merge(t.textButtonTheme.style)),
    iconButtonTheme: IconButtonThemeData(style: style.merge(t.iconButtonTheme.style)),
  );
}

/// A dark match panel's [SafeArea] that also gives its buttons the [darkPanel] look.
class DarkSafeArea extends StatelessWidget {
  const DarkSafeArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: darkPanel(Theme.of(context)),
    child: SafeArea(child: child),
  );
}
