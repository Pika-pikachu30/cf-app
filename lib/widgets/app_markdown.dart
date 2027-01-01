import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import '../theme/app_theme.dart';

/// Shared Markdown + LaTeX renderer for all AI screens (Problem Overview,
/// AI Mentor, AI Hint Coach, and Contest Analysis Strategy).
///
/// Supports:
/// - Inline math: `$a_i + X$`, `\(...\)`
/// - Display math: `$$...$$`, `\[...\]` (single-line or multi-line)
/// - Graceful fallback when an LLM emits malformed TeX
/// - Seamless inline wrapping via `Text.rich(WidgetSpan(...))`
class AppMarkdown extends StatelessWidget {
  final String data;
  final bool isStreaming;
  final Color textColor;
  final Color strongColor;
  final double fontSize;
  final double lineHeight;

  const AppMarkdown({
    super.key,
    required this.data,
    this.isStreaming = false,
    this.textColor = AppTheme.textPrimary,
    this.strongColor = AppTheme.accentSoft,
    this.fontSize = 15.5,
    this.lineHeight = 1.58,
  });

  String _prepareMarkdown() {
    if (!isStreaming || data.trim().isEmpty) return data;
    final trimmed = data.trimRight();
    if (trimmed.endsWith(r'$$') ||
        trimmed.endsWith(r'\]') ||
        trimmed.endsWith('```')) {
      return '$data\n\n▍';
    }
    return '$data ▍';
  }

  @override
  Widget build(BuildContext context) {
    final rendered = _prepareMarkdown();

    return MarkdownBody(
      data: rendered,
      selectable: !isStreaming,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      blockSyntaxes: [
        _LatexBlockSyntax(),
      ],
      inlineSyntaxes: [
        _LatexInlineSyntax(),
      ],
      builders: {
        'latex': _LatexInlineBuilder(
          fontSize: fontSize,
          color: AppTheme.textPrimary,
        ),
        'latexBlock': _LatexBlockBuilder(
          fontSize: fontSize + 1.5,
          color: AppTheme.textPrimary,
        ),
      },
      styleSheet: MarkdownStyleSheet(
        p: TextStyle(
          color: textColor,
          fontSize: fontSize,
          height: lineHeight,
        ),
        h1: TextStyle(
          color: AppTheme.textPrimary,
          fontSize: fontSize + 5,
          fontWeight: FontWeight.w800,
          height: 1.35,
        ),
        h2: TextStyle(
          color: AppTheme.textPrimary,
          fontSize: fontSize + 3,
          fontWeight: FontWeight.w800,
          height: 1.35,
        ),
        h3: TextStyle(
          color: AppTheme.textPrimary,
          fontSize: fontSize + 1.5,
          fontWeight: FontWeight.w700,
          height: 1.4,
        ),
        strong: TextStyle(
          color: strongColor,
          fontWeight: FontWeight.w700,
        ),
        em: TextStyle(
          color: textColor,
          fontStyle: FontStyle.italic,
        ),
        listBullet: TextStyle(
          color: AppTheme.accentSoft,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
        blockquote: TextStyle(
          color: AppTheme.textSecondary,
          fontSize: fontSize - 0.5,
          height: lineHeight,
        ),
        blockquoteDecoration: BoxDecoration(
          color: AppTheme.bg,
          borderRadius: BorderRadius.circular(10),
          border: const Border(
            left: BorderSide(color: AppTheme.accent, width: 3),
          ),
        ),
        blockquotePadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        code: TextStyle(
          color: AppTheme.accentSoft,
          backgroundColor: AppTheme.bg,
          fontFamily: AppTheme.fontMono,
          fontSize: fontSize - 1.5,
        ),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(
          color: AppTheme.bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
      ),
    );
  }
}

/// Parses standalone block display math (`$$...$$` or `\[...\]`),
/// supporting both single-line and multi-line equations.
class _LatexBlockSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^\s*(?:\$\$|\\\[)');

  @override
  bool canParse(md.BlockParser parser) {
    final line = parser.current.content.trim();
    return line.startsWith(r'$$') || line.startsWith(r'\[');
  }

  @override
  md.Node? parse(md.BlockParser parser) {
    final firstLine = parser.current.content.trim();
    final isBracket = firstLine.startsWith(r'\[');
    final openDelim = isBracket ? r'\[' : r'$$';
    final closeDelim = isBracket ? r'\]' : r'$$';

    final afterOpen = firstLine.substring(openDelim.length);
    final sameLineClose = afterOpen.indexOf(closeDelim);

    // Single-line block equation: $$ a_i + X $$
    if (sameLineClose != -1) {
      final formula = afterOpen.substring(0, sameLineClose).trim();
      parser.advance();
      if (formula.isEmpty) return md.Element.text('p', firstLine);
      final el = md.Element.empty('latexBlock');
      el.attributes['tex'] = formula;
      return el;
    }

    // Multi-line block equation
    final lines = <String>[];
    if (afterOpen.trim().isNotEmpty) {
      lines.add(afterOpen);
    }
    parser.advance();

    while (!parser.isDone) {
      final cur = parser.current.content;
      final closeIdx = cur.indexOf(closeDelim);
      if (closeIdx != -1) {
        final beforeClose = cur.substring(0, closeIdx).trimRight();
        if (beforeClose.isNotEmpty) {
          lines.add(beforeClose);
        }
        parser.advance();
        break;
      }
      lines.add(cur);
      parser.advance();
    }

    final formula = lines.join('\n').trim();
    if (formula.isEmpty) return md.Element.text('p', firstLine);
    final el = md.Element.empty('latexBlock');
    el.attributes['tex'] = formula;
    return el;
  }
}

/// Parses inline math: `$$...$$`, `\[...\]`, `\(...\)`, and `$...$`.
class _LatexInlineSyntax extends md.InlineSyntax {
  _LatexInlineSyntax()
      : super(
          r'\$\$([^\n]+?)\$\$|\\\[([^\n]+?)\\\]|\\\(([^\n]+?)\\\)|\$(?!\s)((?:[^$\n\\]|\\.)+?)(?<!\s)\$',
        );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    // Respect escaped dollar signs like `\$100`
    if (match.start > 0 && parser.source[match.start - 1] == r'\') {
      return false;
    }

    final bool isDisplay = match.group(1) != null || match.group(2) != null;
    final raw =
        (match.group(1) ?? match.group(2) ?? match.group(3) ?? match.group(4) ?? '')
            .trim();
    if (raw.isEmpty) return false;

    final el = md.Element.empty('latex');
    el.attributes['tex'] = raw;
    el.attributes['display'] = isDisplay ? 'true' : 'false';
    parser.addNode(el);
    return true;
  }
}

/// Renders inline math inside `Text.rich(WidgetSpan(...))` so `flutter_markdown`
/// merges it seamlessly into the surrounding paragraph without breaking line wraps.
class _LatexInlineBuilder extends MarkdownElementBuilder {
  final double fontSize;
  final Color color;

  _LatexInlineBuilder({required this.fontSize, required this.color});

  @override
  bool isBlockElement() => false;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.attributes['tex'] ?? element.textContent;
    final isDisplay = element.attributes['display'] == 'true';
    if (tex.trim().isEmpty) return const SizedBox.shrink();

    final effectiveSize = (parentStyle?.fontSize ?? fontSize) + 0.5;
    final effectiveColor = color;

    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: Math.tex(
                tex,
                mathStyle: isDisplay ? MathStyle.display : MathStyle.text,
                textStyle: TextStyle(
                  color: effectiveColor,
                  fontSize: effectiveSize,
                ),
                onErrorFallback: (_) => Text(
                  tex,
                  style: TextStyle(
                    color: AppTheme.accentSoft,
                    fontFamily: AppTheme.fontMono,
                    fontSize: effectiveSize - 1.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders standalone block display math centered in a clean scrollable container.
class _LatexBlockBuilder extends MarkdownElementBuilder {
  final double fontSize;
  final Color color;

  _LatexBlockBuilder({required this.fontSize, required this.color});

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.attributes['tex'] ?? element.textContent;
    if (tex.trim().isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Center(
          child: Math.tex(
            tex,
            mathStyle: MathStyle.display,
            textStyle: TextStyle(
              color: color,
              fontSize: fontSize,
            ),
            onErrorFallback: (_) => Text(
              tex,
              style: TextStyle(
                color: AppTheme.accentSoft,
                fontFamily: AppTheme.fontMono,
                fontSize: fontSize - 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
