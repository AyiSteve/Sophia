/// Purpose: Renders Sophie's chat text as a rich, styled message — accent
/// headings, colored bullet dots, numbered step badges, quote callouts, code
/// blocks, dividers, tappable links, and **bold**/*italic*/`code` inline. No
/// markdown dependency; a small block + inline parser themed to the app palette.
/// Responsibilities: parse a string into styled blocks; manage link taps.
/// Dependencies: flutter, url_launcher.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class StyledMessage extends StatefulWidget {
  const StyledMessage({super.key, required this.text, required this.color});

  final String text;
  final Color color;

  @override
  State<StyledMessage> createState() => _StyledMessageState();
}

class _StyledMessageState extends State<StyledMessage> {
  final _recognizers = <TapGestureRecognizer>[];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.secondary; // sky by day, warm by night — good contrast
    final base = TextStyle(color: widget.color, fontSize: 15, height: 1.45);

    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final lines = widget.text.split('\n');
    final children = <Widget>[];
    var i = 0;

    while (i < lines.length) {
      final line = lines[i].trimRight();
      final trimmed = line.trimLeft();

      // Blank line → spacing.
      if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 7));
        i++;
        continue;
      }

      // Fenced code block: ``` ... ```
      if (trimmed.startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        i++; // skip closing fence
        children.add(_codeBlock(code.join('\n'), scheme));
        continue;
      }

      // Blockquote / callout: consecutive "> " lines.
      if (trimmed.startsWith('>')) {
        final quote = <String>[];
        while (i < lines.length && lines[i].trimLeft().startsWith('>')) {
          quote.add(lines[i].trimLeft().replaceFirst(RegExp(r'^>\s?'), ''));
          i++;
        }
        children.add(_callout(quote.join('\n'), base, accent, scheme));
        continue;
      }

      // Horizontal rule.
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1, color: widget.color.withOpacity(0.2)),
        ));
        i++;
        continue;
      }

      // Heading: #, ##, ###
      final heading = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final size = level == 1 ? 18.5 : (level == 2 ? 16.5 : 15.5);
        final style = base.copyWith(
            fontWeight: FontWeight.w800, fontSize: size, color: accent, height: 1.3);
        children.add(Padding(
          padding: EdgeInsets.only(top: children.isEmpty ? 0 : 6, bottom: 3),
          child: RichText(
              text: TextSpan(style: style, children: _inline(heading.group(2)!, style, accent))),
        ));
        i++;
        continue;
      }

      // Bullet: -, *, •
      final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(trimmed);
      if (bullet != null) {
        children.add(_bulletRow(bullet.group(1)!, base, accent));
        i++;
        continue;
      }

      // Numbered: 1. / 1)
      final numbered = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(trimmed);
      if (numbered != null) {
        children.add(_numberRow(numbered.group(1)!, numbered.group(2)!, base, scheme));
        i++;
        continue;
      }

      // Paragraph.
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: RichText(text: TextSpan(style: base, children: _inline(trimmed, base, accent))),
      ));
      i++;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _bulletRow(String content, TextStyle base, Color accent) => Padding(
        padding: const EdgeInsets.only(bottom: 4, top: 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 10, left: 2),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
            ),
            Expanded(
              child: RichText(text: TextSpan(style: base, children: _inline(content, base, accent))),
            ),
          ],
        ),
      );

  Widget _numberRow(String n, String content, TextStyle base, ColorScheme scheme) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 5, top: 1),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(right: 10, top: 1),
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
              child: Text(n,
                  style: TextStyle(
                      color: scheme.onPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: RichText(
                    text: TextSpan(style: base, children: _inline(content, base, scheme.secondary))),
              ),
            ),
          ],
        ),
      );

  Widget _callout(String content, TextStyle base, Color accent, ColorScheme scheme) =>
      Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        decoration: BoxDecoration(
          color: accent.withOpacity(0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border(left: BorderSide(color: accent, width: 3)),
        ),
        child: RichText(
          text: TextSpan(
              style: base.copyWith(fontStyle: FontStyle.italic),
              children: _inline(content, base.copyWith(fontStyle: FontStyle.italic), accent)),
        ),
      );

  Widget _codeBlock(String code, ColorScheme scheme) => Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: widget.color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Text(code,
              style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13.5,
                  height: 1.4,
                  color: widget.color)),
        ),
      );

  static final _inlinePattern = RegExp(
      r'(\[([^\]]+)\]\((https?:\/\/[^)]+)\))|(\*\*(.+?)\*\*)|(`(.+?)`)|(\*(.+?)\*)');

  List<InlineSpan> _inline(String text, TextStyle base, Color accent) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _inlinePattern.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start), style: base));
      }
      if (m.group(2) != null) {
        // [text](url) — tappable link
        final url = m.group(3)!;
        final recognizer = TapGestureRecognizer()
          ..onTap = () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        _recognizers.add(recognizer);
        spans.add(TextSpan(
          text: m.group(2),
          style: base.copyWith(
              color: accent, decoration: TextDecoration.underline),
          recognizer: recognizer,
        ));
      } else if (m.group(5) != null) {
        spans.add(TextSpan(
            text: m.group(5), style: base.copyWith(fontWeight: FontWeight.w700)));
      } else if (m.group(7) != null) {
        spans.add(TextSpan(
            text: m.group(7),
            style: base.copyWith(
                fontFamily: 'monospace',
                fontSize: (base.fontSize ?? 15) - 1,
                backgroundColor: widget.color.withOpacity(0.08))));
      } else if (m.group(9) != null) {
        spans.add(TextSpan(
            text: m.group(9), style: base.copyWith(fontStyle: FontStyle.italic)));
      }
      last = m.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last), style: base));
    }
    return spans;
  }
}
