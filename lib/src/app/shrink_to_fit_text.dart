import 'package:flutter/material.dart';

class ShrinkToFitText extends StatelessWidget {
  const ShrinkToFitText({
    super.key,
    required this.text,
    required this.minimumFontSize,
    required this.maxLines,
    required this.textAlign,
    required this.style,
  });

  final String text;
  final double minimumFontSize;
  final int maxLines;
  final TextAlign textAlign;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final resolvedStyle = DefaultTextStyle.of(context).style.merge(style);
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          maxLines: maxLines,
          textAlign: textAlign,
          textDirection: Directionality.of(context),
          textScaler: textScaler,
          locale: Localizations.maybeLocaleOf(context),
        );
        bool fits(double fontSize) {
          painter.text = TextSpan(
            text: text,
            style: resolvedStyle.copyWith(fontSize: fontSize),
          );
          painter.layout(maxWidth: constraints.maxWidth);
          return !painter.didExceedMaxLines &&
              painter.height <= constraints.maxHeight;
        }

        var fontSize = style.fontSize!;
        if (!fits(fontSize)) {
          var lower = minimumFontSize;
          var upper = fontSize;
          if (fits(lower)) {
            for (var step = 0; step < 6; step += 1) {
              final candidate = (lower + upper) / 2;
              if (fits(candidate)) {
                lower = candidate;
              } else {
                upper = candidate;
              }
            }
          }
          fontSize = lower;
        }
        painter.dispose();
        return Text(
          text,
          maxLines: maxLines,
          textAlign: textAlign,
          textScaler: textScaler,
          overflow: TextOverflow.ellipsis,
          style: resolvedStyle.copyWith(fontSize: fontSize),
        );
      },
    );
  }
}
