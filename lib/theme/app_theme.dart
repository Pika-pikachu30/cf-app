import 'package:flutter/material.dart';

class AppTheme {
  // Single cohesive Midnight Obsidian + Electric Indigo theme
  static const Color bg = Color(0xFF0B0D14);
  static const Color surface = Color(0xFF131622);
  static const Color surfaceTop = Color(0xFF161A28);
  static const Color surfaceAlt = Color(0xFF1A1F30);
  static const Color surfaceElevated = Color(0xFF20263A);
  static const Color border = Color(0xFF23283C);
  static const Color borderBright = Color(0xFF323956);

  // One signature brand accent + subtle light tint
  static const Color accent = Color(0xFF7C6FF6);
  static const Color accentSoft = Color(0xFFA79DFF);
  // Secondary & warning mapped calmly into the same indigo/slate family
  static const Color cyan = Color(0xFFA79DFF);
  static const Color warning = Color(0xFFA79DFF);

  // Minimal restrained semantic signals (ONLY for gain/AC and loss/WA)
  static const Color success = Color(0xFF34D399);
  static const Color danger = Color(0xFFF87171);

  static const Color textPrimary = Color(0xFFECEFF6);
  static const Color textSecondary = Color(0xFF8E99B3);
  static const Color textMuted = Color(0xFF5E6882);

  static const String fontSans = 'PlusJakartaSans';
  static const String fontMono = 'JetBrainsMono';

  static TextStyle mono({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: fontMono,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? textPrimary,
      letterSpacing: letterSpacing ?? -0.2,
    );
  }

  static ThemeData darkTheme() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      primaryColor: accent,
      fontFamily: fontSans,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        secondary: cyan,
        surface: surface,
        error: danger,
      ),
      useMaterial3: true,
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontFamily: fontSans,
          fontSize: 32,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
          color: textPrimary,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontSans,
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: textPrimary,
        ),
        titleLarge: TextStyle(
          fontFamily: fontSans,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: textPrimary,
        ),
        titleMedium: TextStyle(
          fontFamily: fontSans,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontSans,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: textPrimary,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontSans,
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: textPrimary,
          height: 1.45,
        ),
        bodySmall: TextStyle(
          fontFamily: fontSans,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
          color: textSecondary,
        ),
        labelLarge: TextStyle(
          fontFamily: fontSans,
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontSans,
          color: textPrimary,
          fontSize: 23,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        iconTheme: IconThemeData(color: textPrimary, size: 24),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        contentTextStyle: const TextStyle(
          fontFamily: fontSans,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  /// Unified single-theme rating tones (subtle neutral-to-indigo ramp, no rainbow clash)
  static Color ratingColor(int? rating) {
    if (rating == null || rating <= 0) return textSecondary;
    if (rating >= 1900) return accentSoft;
    if (rating >= 1400) return const Color(0xFFC7C2FF);
    return textPrimary;
  }

  /// Official Codeforces rank titles
  static String rankTitle(int? rating) {
    if (rating == null || rating <= 0) return "Unrated";
    if (rating >= 3000) return "Legendary GM";
    if (rating >= 2600) return "International GM";
    if (rating >= 2400) return "Grandmaster";
    if (rating >= 2300) return "Int. Master";
    if (rating >= 2100) return "Master";
    if (rating >= 1900) return "Candidate Master";
    if (rating >= 1600) return "Expert";
    if (rating >= 1400) return "Specialist";
    if (rating >= 1200) return "Pupil";
    return "Newbie";
  }

  static String shortRank(int? rating) {
    if (rating == null || rating <= 0) return "Unrated";
    if (rating >= 3000) return "LGM";
    if (rating >= 2600) return "IGM";
    if (rating >= 2400) return "GM";
    if (rating >= 2300) return "IM";
    if (rating >= 2100) return "Master";
    if (rating >= 1900) return "CM";
    if (rating >= 1600) return "Expert";
    if (rating >= 1400) return "Specialist";
    if (rating >= 1200) return "Pupil";
    return "Newbie";
  }

  /// Next rank milestone (threshold, title)
  static ({int target, String title})? nextMilestone(int? rating) {
    final r = rating ?? 0;
    const tiers = [
      (1200, "Pupil"),
      (1400, "Specialist"),
      (1600, "Expert"),
      (1900, "Candidate Master"),
      (2100, "Master"),
      (2300, "Int. Master"),
      (2400, "Grandmaster"),
      (2600, "Int. GM"),
      (3000, "Legendary GM"),
    ];
    for (final t in tiers) {
      if (r < t.$1) return (target: t.$1, title: t.$2);
    }
    return null;
  }

  static Color verdictColor(String? verdict) {
    switch ((verdict ?? '').toUpperCase()) {
      case 'OK':
        return success;
      case 'COMPILATION_ERROR':
      case 'SKIPPED':
        return textSecondary;
      case 'TESTING':
        return accentSoft;
      default:
        return danger;
    }
  }

  static String shortVerdict(String? verdict) {
    switch ((verdict ?? '').toUpperCase()) {
      case 'OK':
        return 'AC';
      case 'WRONG_ANSWER':
        return 'WA';
      case 'TIME_LIMIT_EXCEEDED':
        return 'TLE';
      case 'MEMORY_LIMIT_EXCEEDED':
        return 'MLE';
      case 'RUNTIME_ERROR':
        return 'RE';
      case 'COMPILATION_ERROR':
        return 'CE';
      case 'IDLENESS_LIMIT_EXCEEDED':
        return 'ILE';
      case 'CHALLENGED':
        return 'HACK';
      case 'TESTING':
        return 'TEST';
      case 'SKIPPED':
        return 'SKIP';
      default:
        return (verdict == null || verdict.isEmpty) ? '—' : verdict;
    }
  }

  static Color masteryColor(String level) {
    switch (level) {
      case 'Master':
      case 'Strong':
        return accentSoft;
      case 'Proficient':
      case 'Developing':
        return accent;
      default:
        return textSecondary;
    }
  }
}

/// Elevated obsidian-glass surface card with top sheen, hairline border & soft depth
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;
  final Gradient? gradient;
  final double radius;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    this.color,
    this.borderColor,
    this.gradient,
    this.radius = 20,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Gradient? effectiveGradient = gradient ??
        (color == null
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTheme.surfaceTop, AppTheme.surface],
              )
            : null);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: effectiveGradient == null ? color : null,
        gradient: effectiveGradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? AppTheme.border.withValues(alpha: 0.85),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: onTap != null
            ? InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class RatingBadge extends StatelessWidget {
  final int? rating;
  final String? label;
  final double fontSize;

  const RatingBadge({
    super.key,
    required this.rating,
    this.label,
    this.fontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    final text = label ?? (rating != null ? '$rating' : 'Unrated');
    final isRated = rating != null && rating! > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isRated
            ? AppTheme.accent.withValues(alpha: 0.14)
            : AppTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isRated
              ? AppTheme.accent.withValues(alpha: 0.35)
              : AppTheme.border,
        ),
      ),
      child: Text(
        text,
        style: AppTheme.mono(
          color: isRated ? AppTheme.accentSoft : AppTheme.textSecondary,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AppTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;

  const AppTextField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      onSubmitted: onSubmitted,
      style: const TextStyle(
        color: AppTheme.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: AppTheme.textSecondary, size: 22),
        hintText: hintText,
        hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 15),
        filled: true,
        fillColor: AppTheme.surfaceAlt,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppTheme.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppTheme.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppTheme.accent, width: 1.6),
        ),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double height;

  const PrimaryButton({
    super.key,
    required this.onTap,
    required this.child,
    this.height = 56,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: onTap != null
              ? const LinearGradient(
                  colors: [Color(0xFF8B7BFF), AppTheme.accent, Color(0xFF5A45F5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: onTap == null ? AppTheme.surfaceAlt : null,
          borderRadius: BorderRadius.circular(16),
          boxShadow: onTap != null
              ? [
                  BoxShadow(
                    color: AppTheme.accent.withValues(alpha: 0.38),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.accent.withValues(alpha: 0.3),
                ),
              ),
              child: Icon(icon, size: 36, color: AppTheme.accentSoft),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 14.5,
                height: 1.5,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 18),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
