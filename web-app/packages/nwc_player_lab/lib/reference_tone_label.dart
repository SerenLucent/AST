import 'package:flutter/widgets.dart';

/// Reserve the longest localized spelling, including enharmonic parentheses.
/// Normal text layout also accounts for the actual font and accessibility scale.
class ReferenceToneLabel extends StatelessWidget {
  const ReferenceToneLabel({
    super.key,
    required this.text,
    required this.widthLabels,
  });

  final String text;
  final List<String> widthLabels;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: AlignmentDirectional.centerStart,
    children: [
      for (final label in widthLabels)
        Visibility(
          visible: false,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: Text(label),
        ),
      Text(text, key: const ValueKey('visible-reference-tone-label')),
    ],
  );
}
