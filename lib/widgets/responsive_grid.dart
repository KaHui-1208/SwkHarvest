import 'package:flutter/widgets.dart';

/// Cards per row for a list this wide. Each card stays at least 320 wide
/// (about a phone's width), so phones get 1, tablets 2, wide screens 3.
/// Used by every card list in the app so they all switch at the same widths.
int gridColumns(double width) => ((width + 12) / (320 + 12)).floor().clamp(1, 3);

/// Lays already-built cards out in rows of [gridColumns], for card lists that
/// sit inside a scroll view (e.g. a ListView with headers above the cards).
/// Each card keeps its own bottom margin as the gap between rows; [gap] is
/// the space between cards in the same row.
///
/// With [equalHeight], every card in a row is stretched to the height of the
/// tallest one, so rows look even when cards have different amounts of
/// content (e.g. order cards at different steps). The cards must be plain
/// widgets that can measure their own height (no LayoutBuilder / ListView).
class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({super.key, required this.children, this.gap = 12, this.equalHeight = false});

  final List<Widget> children;
  final double gap;
  final bool equalHeight;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, constraints) {
      final cols = gridColumns(constraints.maxWidth);
      if (cols == 1) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i += cols) _row(i, cols),
        ],
      );
    });
  }

  Widget _row(int start, int cols) {
    final row = Row(
      crossAxisAlignment: equalHeight ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
      children: [
        for (var c = 0; c < cols; c++) ...[
          if (c > 0) SizedBox(width: gap),
          Expanded(child: start + c < children.length ? children[start + c] : const SizedBox.shrink()),
        ],
      ],
    );
    return equalHeight ? IntrinsicHeight(child: row) : row;
  }
}
