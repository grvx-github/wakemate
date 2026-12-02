import 'package:flutter/material.dart';

class WM {
  static const sunrise = Color(0xFFFF8A3D);
  static const coral = Color(0xFFFF6B57);
  static const amber = Color(0xFFFFB84D);
  static const navy = Color(0xFF0E1A36);
  static const navySoft = Color(0xFF1B2A4E);
  static const cream = Color(0xFFFFF6E9);

  static const gradient = LinearGradient(
      colors: [amber, sunrise, coral], begin: Alignment.topLeft, end: Alignment.bottomRight);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: sunrise, brightness: b).copyWith(
      primary: sunrise,
      secondary: coral,
      surface: dark ? navySoft : Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? navy : cream,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? navy : cream,
        foregroundColor: dark ? cream : navy,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: dark ? navySoft : Colors.white,
        elevation: 3,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? navySoft : Colors.white,
        indicatorColor: sunrise.withOpacity(0.25),
      ),
      textTheme: Typography.material2021().black.apply(
            bodyColor: dark ? cream : navy,
            displayColor: dark ? cream : navy,
          ),
    );
  }
}

class BoardTheme {
  final Color light, dark, highlight, pieceLight, pieceDark;
  const BoardTheme(this.light, this.dark, this.highlight, this.pieceLight, this.pieceDark);

  static const sunrise = BoardTheme(
      Color(0xFFF6DDB8), Color(0xFFD98E5A), Color(0xBFFFE066), Color(0xFFFFFDF8), Color(0xFF1B2A4E));
  static const midnight = BoardTheme(
      Color(0xFF8DA0C8), Color(0xFF3B4F82), Color(0xB3FFB84D), Colors.white, Color(0xFF0E1A36));

  /// Maximum contrast; doesn't rely on hue alone.
  static const highContrast =
      BoardTheme(Colors.white, Color(0xFF555555), Color(0xD9FFEB3B), Colors.white, Colors.black);

  static const names = ['sunrise', 'midnight', 'highContrast'];
  static BoardTheme named(String n) => switch (n) {
        'midnight' => midnight,
        'highContrast' => highContrast,
        _ => sunrise,
      };
}

/// Primary call-to-action: sunrise gradient pill.
class WMButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const WMButton(this.label, {super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: const BoxDecoration(gradient: WM.gradient, borderRadius: BorderRadius.all(Radius.circular(28))),
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(label,
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }
}

class WMSoftButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const WMSoftButton(this.label, {super.key, this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.onSurface;
    return TextButton.icon(
      onPressed: onPressed,
      icon: icon == null ? const SizedBox.shrink() : Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      style: TextButton.styleFrom(
        foregroundColor: c,
        backgroundColor: c.withOpacity(0.08),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
      ),
    );
  }
}

class WMCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const WMCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: padding, child: child));
}
