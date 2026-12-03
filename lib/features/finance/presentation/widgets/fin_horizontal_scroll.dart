import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// Horizontal scroller used across the finance module for rows and tables
/// that can be wider than the screen (tab strips, filter bars, the expenses
/// table, report tables).
///
/// It shows a scrollbar whenever the content overflows, so the user can see
/// that more options sit off to the side and can drag the bar to reach them
/// with a mouse. When everything fits, no bar is drawn and no space is
/// reserved for one.
class FinHorizontalScroll extends StatefulWidget {
  final Widget child;

  /// Draw the bar above the content instead of below it. Use this for tall
  /// tables and lists, where a bottom bar would sit far down the page.
  final bool scrollbarOnTop;

  /// Stretch the child to at least the visible width. Tables use this so
  /// they still fill the card when their columns fit.
  final bool fillWidth;

  const FinHorizontalScroll({
    super.key,
    required this.child,
    this.scrollbarOnTop = false,
    this.fillWidth = false,
  });

  @override
  State<FinHorizontalScroll> createState() => _FinHorizontalScrollState();
}

class _FinHorizontalScrollState extends State<FinHorizontalScroll> {
  final _controller = ScrollController();
  bool _overflows = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0) return false;
    final overflows = n.metrics.maxScrollExtent > n.metrics.minScrollExtent;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // Room for the bar, so it doesn't sit on top of the content.
    final gap = _overflows ? 12.h : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        Widget content = widget.child;
        if (widget.fillWidth && constraints.hasBoundedWidth) {
          content = ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: content,
          );
        }

        return NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: Scrollbar(
            controller: _controller,
            thumbVisibility: true,
            trackVisibility: _overflows,
            interactive: true,
            scrollbarOrientation: widget.scrollbarOnTop
                ? ScrollbarOrientation.top
                : ScrollbarOrientation.bottom,
            child: SingleChildScrollView(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              padding: widget.scrollbarOnTop
                  ? EdgeInsets.only(top: gap)
                  : EdgeInsets.only(bottom: gap),
              child: content,
            ),
          ),
        );
      },
    );
  }
}
