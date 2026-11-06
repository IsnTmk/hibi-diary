import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/diary_entry.dart';
import '../theme.dart';

/// Renders body text with #tags colored and tappable.
class TagText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final void Function(String tag)? onTagTap;
  final int? maxLines;
  final TextOverflow overflow;

  const TagText(this.text, {super.key, this.style, this.onTagTap, this.maxLines, this.overflow = TextOverflow.clip});

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyLarge!;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in DiaryEntry.tagRegExp.allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      final tag = m.group(1)!;
      spans.add(TextSpan(
        text: m.group(0),
        style: base.copyWith(color: AppTheme.tagColor),
        recognizer: onTagTap == null ? null : (TapGestureRecognizer()..onTap = () => onTagTap!(tag)),
      ));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return SelectableText.rich(
      TextSpan(style: base, children: spans),
      maxLines: maxLines,
    );
  }
}
