import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shows the main tabs side by side, so a sideways swipe moves between them.
///
/// Rows that scroll sideways and the map take the swipe first when it starts on
/// them. Each tab is built on its first visit and then keeps its state.
class SwipeBranches extends StatefulWidget {
  const SwipeBranches({
    super.key,
    required this.navigationShell,
    required this.children,
  });

  final StatefulNavigationShell navigationShell;
  final List<Widget> children;

  /// Moves one tab from [context], if it is inside the main tabs.
  static void step(BuildContext context, int direction) =>
      context.findAncestorStateOfType<_SwipeBranchesState>()?._step(direction);

  @override
  State<SwipeBranches> createState() => _SwipeBranchesState();
}

class _SwipeBranchesState extends State<SwipeBranches> {
  late final _pages = PageController(initialPage: _index);

  int get _index => widget.navigationShell.currentIndex;

  @override
  void didUpdateWidget(SwipeBranches oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSelected());
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _showSelected() {
    if (!mounted || !_pages.hasClients) return;
    final shown = _pages.page!.round();
    if (shown == _index) return;
    if ((shown - _index).abs() > 1) {
      _pages.jumpToPage(_index);
    } else {
      _animateTo(_index);
    }
  }

  void _animateTo(int index) => _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );

  void _step(int direction) {
    final target = _index + direction;
    if (target >= 0 && target < widget.children.length) _animateTo(target);
  }

  void _onPageChanged(int index) {
    if (index == _index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.navigationShell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) => PageView(
        controller: _pages,
        onPageChanged: _onPageChanged,
        children: [
          for (final (index, child) in widget.children.indexed)
            _KeepAlive(
              child: TickerMode(enabled: index == _index, child: child),
            ),
        ],
      );
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Wrap a [TabBarView] in this so that swiping past its first or last tab moves
/// to the next main tab instead of stopping.
class SwipeHandoff extends StatefulWidget {
  const SwipeHandoff({super.key, required this.child});

  final Widget child;

  @override
  State<SwipeHandoff> createState() => _SwipeHandoffState();
}

class _SwipeHandoffState extends State<SwipeHandoff> {
  static const _threshold = 40.0;

  var _past = 0.0;
  var _handedOff = false;

  bool _onScroll(ScrollNotification n) {
    // Depth 0 is the tab view itself, not a scrollable inside one of its tabs.
    if (n.depth != 0 || n.metrics.axis != Axis.horizontal) return false;
    if (n is ScrollStartNotification) {
      _past = 0;
      _handedOff = false;
    } else if (n is OverscrollNotification && n.dragDetails != null) {
      _past += n.overscroll; // Android stops at the edge.
    } else if (n is ScrollUpdateNotification && n.dragDetails != null) {
      // iOS moves past the edge and springs back.
      _past = n.metrics.pixels -
          n.metrics.pixels
              .clamp(n.metrics.minScrollExtent, n.metrics.maxScrollExtent);
    }
    if (!_handedOff && _past.abs() > _threshold) {
      _handedOff = true;
      SwipeBranches.step(context, _past > 0 ? 1 : -1);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      );
}
