import 'package:flutter/material.dart';

class C {
  static const charcoal = Color(0xFF1F2937);
  static const deep = Color(0xFF18212D);
  static const card = Color(0xFF273244);
  static const line = Color(0xFF3B4656);
  static const lime = Color(0xFFA3E635);
  static const soft = Color(0xFFF3F4F6);
  static const muted = Color(0xFF9CA3AF);
  static const dim = Color(0xFF6B7280);
  static const red = Color(0xFFDC2626);
  static const redBg = Color(0xFF451A1A);
  static const redText = Color(0xFFFCA5A5);
  static const blue = Color(0xFF2563EB);
}

const head = 'Archivo';

TextStyle h(double size, {Color color = C.soft, FontWeight w = FontWeight.w800}) =>
    TextStyle(fontFamily: head, fontSize: size, fontWeight: w, color: color, height: 1.1,
        fontFeatures: const [FontFeature.tabularFigures()]);

TextStyle t(double size, {Color color = C.soft, FontWeight w = FontWeight.w400}) =>
    TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: w, color: color, height: 1.3);

ThemeData appTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: C.charcoal,
    colorScheme: const ColorScheme.dark(
      primary: C.lime,
      onPrimary: C.charcoal,
      secondary: C.lime,
      surface: C.charcoal,
      onSurface: C.soft,
      error: C.red,
    ),
  );
  return base.copyWith(
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: C.deep,
      indicatorColor: const Color(0x33A3E635),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => t(11.5,
          color: s.contains(WidgetState.selected) ? C.lime : C.muted,
          w: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400)),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? C.lime : C.muted)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// A rounded card in the app's style.
class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final Color? border;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 14), this.color = C.card, this.border});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(16), border: border == null ? null : Border.all(color: border!)),
        child: child,
      );
}

class Stat extends StatelessWidget {
  final String value, label;
  final double size;
  final Color color;
  const Stat(this.value, this.label, {super.key, this.size = 24, this.color = C.soft});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: h(size, color: color))),
        const SizedBox(height: 3),
        Text(label, style: t(12, color: C.muted)),
      ]);
}

class BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final Color? color;
  final IconData? icon;
  const BigButton(this.label, {super.key, this.onTap, this.primary = false, this.color, this.icon});
  @override
  Widget build(BuildContext context) {
    final bg = color ?? (primary ? C.lime : C.card);
    final fg = primary || color == C.lime ? C.charcoal : C.soft;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 6)],
            Flexible(
                child: Text(label,
                    textAlign: TextAlign.center,
                    style: primary ? h(15.5, color: fg) : t(15, color: fg, w: FontWeight.w600))),
          ]),
        ),
      ),
    );
  }
}

class ScreenTitle extends StatelessWidget {
  final String title;
  final String? sub;
  const ScreenTitle(this.title, {super.key, this.sub});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: h(26)),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub!, style: t(13, color: C.muted))),
        ]),
      );
}
