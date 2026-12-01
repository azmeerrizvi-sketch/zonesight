import 'package:flutter/material.dart';

/// ZoneSight AI design tokens — extracted from the user's approved
/// Stitch designs (designs/stitch-ui-2026-11-29/*.html, Tailwind
/// config is the source of truth). Deep navy surfaces, gold primary,
/// cyan secondary, green/red market semantics. UI font: Plus Jakarta
/// Sans; data font: JetBrains Mono.
class ZsColors {
  /// App canvas (surface-container-lowest).
  static const Color background = Color(0xFF060E20);

  /// Design "background" token, used for the chart well surround.
  static const Color surface = Color(0xFF0A1325);

  /// Panels (surface-container-low).
  static const Color panel = Color(0xFF131B2E);

  /// Raised / nested panel (surface-container).
  static const Color panelAlt = Color(0xFF171F32);

  /// Highest container (surface-container-high).
  static const Color panelHigh = Color(0xFF222A3D);

  /// Brightest container (surface-container-highest / variant).
  static const Color panelHighest = Color(0xFF2C3448);

  static const Color border = Color(0xFF1E2D4A);
  static const Color borderVariant = Color(0xFF4D4635);
  static const Color text = Color(0xFFDAE2FC);
  static const Color textVariant = Color(0xFFD0C5AF);
  static const Color muted = Color(0xFF99907C);
  static const Color gold = Color(0xFFF2CA50);
  static const Color goldDeep = Color(0xFFD4AF37);
  static const Color onGold = Color(0xFF3C2F00);
  static const Color cyan = Color(0xFF5DE6FF);
  static const Color cyanDeep = Color(0xFF00CBE6);
  static const Color green = Color(0xFF58E7AA);
  static const Color greenDeep = Color(0xFF33CA90);
  static const Color red = Color(0xFFFFB4AB);
  static const Color redDeep = Color(0xFF93000A);

  /// Kill-switch button (pale red fill, dark red text — as drawn).
  static const Color killBg = Color(0xFFF0B8B2);
  static const Color killText = Color(0xFF5A1210);

  /// Sell / short button (dark maroon fill, pale red text — as drawn).
  static const Color sellBg = Color(0xFF3D1220);

  /// Candle chart well (literal #050D1F in the Terminal design).
  static const Color chartBg = Color(0xFF050D1F);

  /// Legacy alias kept for older widgets.
  static const Color amber = gold;
}

/// Type scale from the design config. `data*` styles are JetBrains
/// Mono (numbers, prices, tickers); everything else is Plus Jakarta
/// Sans. `caps` is the 10px mono label used for panel eyebrows.
class ZsText {
  static const String uiFont = 'Plus Jakarta Sans';
  static const String monoFont = 'JetBrains Mono';

  static const TextStyle headlineXl = TextStyle(
      fontFamily: uiFont,
      fontSize: 36,
      height: 44 / 36,
      letterSpacing: -0.72,
      fontWeight: FontWeight.w700,
      color: ZsColors.text);
  static const TextStyle headlineLg = TextStyle(
      fontFamily: uiFont,
      fontSize: 24,
      height: 32 / 24,
      letterSpacing: -0.36,
      fontWeight: FontWeight.w600,
      color: ZsColors.text);
  static const TextStyle headlineMd = TextStyle(
      fontFamily: uiFont,
      fontSize: 20,
      height: 28 / 20,
      letterSpacing: -0.2,
      fontWeight: FontWeight.w600,
      color: ZsColors.text);
  static const TextStyle titleSm = TextStyle(
      fontFamily: uiFont,
      fontSize: 16,
      height: 24 / 16,
      fontWeight: FontWeight.w600,
      color: ZsColors.text);
  static const TextStyle bodyMd = TextStyle(
      fontFamily: uiFont,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w400,
      color: ZsColors.text);
  static const TextStyle bodySm = TextStyle(
      fontFamily: uiFont,
      fontSize: 12,
      height: 16 / 12,
      letterSpacing: 0.12,
      fontWeight: FontWeight.w400,
      color: ZsColors.text);
  static const TextStyle dataSm = TextStyle(
      fontFamily: monoFont,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w400,
      color: ZsColors.text);
  static const TextStyle dataMd = TextStyle(
      fontFamily: monoFont,
      fontSize: 14,
      height: 20 / 14,
      letterSpacing: -0.14,
      fontWeight: FontWeight.w500,
      color: ZsColors.text);
  static const TextStyle dataLg = TextStyle(
      fontFamily: monoFont,
      fontSize: 18,
      height: 24 / 18,
      letterSpacing: -0.36,
      fontWeight: FontWeight.w500,
      color: ZsColors.text);
  static const TextStyle dataXl = TextStyle(
      fontFamily: monoFont,
      fontSize: 28,
      height: 32 / 28,
      letterSpacing: -0.84,
      fontWeight: FontWeight.w600,
      color: ZsColors.text);
  static const TextStyle caps = TextStyle(
      fontFamily: monoFont,
      fontSize: 10,
      height: 14 / 10,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w600,
      color: ZsColors.muted);
}

/// Spacing scale from the design config (space-xs..xl + gutters).
class ZsSpace {
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 12;
  static const double lg = 20;
  static const double xl = 32;
  static const double gutter = 12;
}

/// Radii from the design config: DEFAULT 2, lg 4, xl 8, full 12.
class ZsRadii {
  static const double sm = 2;
  static const double md = 4;
  static const double lg = 8;
  static const double xl = 12;
}

class ZsTheme {
  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ZsColors.background,
      fontFamily: ZsText.uiFont,
      colorScheme: const ColorScheme.dark(
        primary: ZsColors.gold,
        secondary: ZsColors.cyan,
        surface: ZsColors.panel,
        onPrimary: ZsColors.onGold,
        onSurface: ZsColors.text,
      ),
      textTheme: const TextTheme(
        bodyMedium: ZsText.bodyMd,
        bodyLarge: ZsText.bodyMd,
        bodySmall: ZsText.bodySm,
        titleMedium: ZsText.titleSm,
        titleLarge: ZsText.headlineMd,
        headlineMedium: ZsText.headlineLg,
        labelSmall: ZsText.caps,
        labelMedium: ZsText.bodySm,
      ),
      cardTheme: CardTheme(
        color: ZsColors.panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ZsRadii.lg),
          side: const BorderSide(color: ZsColors.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ZsColors.background,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZsRadii.md),
          borderSide: const BorderSide(color: ZsColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZsRadii.md),
          borderSide: const BorderSide(color: ZsColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ZsRadii.md),
          borderSide: const BorderSide(color: ZsColors.gold),
        ),
        labelStyle:
            const TextStyle(color: ZsColors.muted, fontFamily: ZsText.uiFont),
        hintStyle:
            const TextStyle(color: ZsColors.muted, fontFamily: ZsText.uiFont),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ZsColors.gold,
          foregroundColor: ZsColors.onGold,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ZsRadii.md)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(
              fontFamily: ZsText.uiFont,
              fontWeight: FontWeight.w700,
              fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ZsColors.text,
          side: const BorderSide(color: ZsColors.border),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ZsRadii.md)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(
              fontFamily: ZsText.uiFont,
              fontWeight: FontWeight.w600,
              fontSize: 13),
        ),
      ),
      dividerColor: ZsColors.border,
      sliderTheme: const SliderThemeData(
        activeTrackColor: ZsColors.gold,
        inactiveTrackColor: ZsColors.panelHighest,
        thumbColor: ZsColors.gold,
        overlayColor: Color(0x29F2CA50),
        trackHeight: 3,
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: ZsColors.gold),
      useMaterial3: true,
    );
  }
}

/// Panel container in the design language: surface-low fill, hairline
/// border, 8px radius. Default padding is the design's space-lg (20).
class ZsPanel extends StatelessWidget {
  const ZsPanel({super.key, required this.child, this.padding, this.color});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color ?? ZsColors.panel,
        border: Border.all(color: ZsColors.border),
        borderRadius: BorderRadius.circular(ZsRadii.lg),
      ),
      padding: padding ?? const EdgeInsets.all(ZsSpace.lg),
      child: child,
    );
  }
}

/// Panel/section heading. In the designs, panel titles are 16px
/// semibold Jakarta with an optional eyebrow above them.
class ZsSectionTitle extends StatelessWidget {
  const ZsSectionTitle(this.title, {super.key, this.trailing, this.style});

  final String title;
  final Widget? trailing;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: style ?? ZsText.titleSm),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Uppercase mono eyebrow label (the designs' label-caps).
class ZsCaps extends StatelessWidget {
  const ZsCaps(this.text, {super.key, this.color, this.style});

  final String text;
  final Color? color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: (style ?? ZsText.caps)
          .copyWith(color: color ?? (style?.color ?? ZsColors.muted)),
    );
  }
}

/// Screen header band used by the content screens: gold eyebrow,
/// headline, muted sub-line, optional trailing actions — the pattern
/// every Stitch content screen opens with.
class ZsScreenBand extends StatelessWidget {
  const ZsScreenBand({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ZsSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                        width: 3,
                        height: 12,
                        color: ZsColors.gold),
                    const SizedBox(width: 8),
                    ZsCaps(eyebrow, color: ZsColors.gold),
                  ],
                ),
                const SizedBox(height: 6),
                Text(title, style: ZsText.headlineLg),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!,
                      style: ZsText.bodySm
                          .copyWith(color: ZsColors.textVariant)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: ZsSpace.md),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Small pill badge (DEMO MODE, CONNECTED, ARMED…) as drawn in the
/// designs: tinted fill, hairline border, caps text.
class ZsBadge extends StatelessWidget {
  const ZsBadge(this.text, {super.key, required this.color, this.dot = false});

  final String text;
  final Color color;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        border: Border.all(color: color.withOpacity(0.45)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Text(text.toUpperCase(),
              style: ZsText.caps.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// Label-over-value cell (the designs' stat / parameter grids).
class ZsValueCell extends StatelessWidget {
  const ZsValueCell({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.sub,
    this.subColor,
    this.valueStyle,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? sub;
  final Color? subColor;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ZsCaps(label),
        const SizedBox(height: 3),
        Text(value,
            style: (valueStyle ?? ZsText.dataMd)
                .copyWith(color: valueColor ?? ZsColors.text)),
        if (sub != null)
          Text(sub!,
              style: ZsText.bodySm.copyWith(
                  color: subColor ?? ZsColors.muted, fontSize: 11)),
      ],
    );
  }
}
