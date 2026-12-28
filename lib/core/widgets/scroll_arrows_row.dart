import 'package:flutter/material.dart';

/// A row that scrolls sideways, with a left and a right button when not
/// everything fits. A mouse can't drag the row, so without the buttons the
/// items past the edge can't be reached on a laptop.
class ScrollArrowsRow extends StatefulWidget {
  const ScrollArrowsRow({super.key, required this.children});

  final List<Widget> children;

  @override
  State<ScrollArrowsRow> createState() => _ScrollArrowsRowState();
}

class _ScrollArrowsRowState extends State<ScrollArrowsRow> {
  final ScrollController _controller = ScrollController();
  bool _canGoLeft = false;
  bool _canGoRight = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetrics metrics) {
    final left = metrics.extentBefore > 0.5;
    final right = metrics.extentAfter > 0.5;
    if (left != _canGoLeft || right != _canGoRight) {
      setState(() {
        _canGoLeft = left;
        _canGoRight = right;
      });
    }
    return false;
  }

  void _scroll(int direction) {
    final position = _controller.position;
    // A little less than a full page, so the last item seen stays in view.
    final target = position.pixels + direction * position.viewportDimension * 0.8;
    _controller.animateTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final overflows = _canGoLeft || _canGoRight;
    return Row(
      children: [
        if (overflows)
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Scroll left',
            onPressed: _canGoLeft ? () => _scroll(-1) : null,
          ),
        Expanded(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) => _onMetrics(n.metrics),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) => _onMetrics(n.metrics),
              child: SingleChildScrollView(
                key: const ValueKey('scroll-arrows-row'),
                controller: _controller,
                scrollDirection: Axis.horizontal,
                child: Row(children: widget.children),
              ),
            ),
          ),
        ),
        if (overflows)
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Scroll right',
            onPressed: _canGoRight ? () => _scroll(1) : null,
          ),
      ],
    );
  }
}
