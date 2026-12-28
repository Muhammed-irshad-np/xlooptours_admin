import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

const double _gap = 4;
const double _screenMargin = 8;
const double _minWidth = 240;
const double _maxHeight = 360;

/// Below this the list is unusable, so the menu may cover the field instead
/// (e.g. a phone with the keyboard open).
const double _minHeight = 180;

/// Opens a searchable list next to the field that [context] belongs to: under
/// it and as wide as it, or above it when there is more room there.
///
/// Returns the index of the picked item, or null when closed without picking.
Future<int?> showAnchoredSearchMenu({
  required BuildContext context,
  required int itemCount,
  required String Function(int index) searchText,
  required Widget Function(BuildContext context, int index) itemBuilder,
  required bool Function(int index) isSelected,
  bool Function(int index)? isEnabled,
  String searchHint = 'Search…',
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push(
    _MenuRoute(
      fieldContext: context,
      overlayContext: navigator.overlay!.context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      itemCount: itemCount,
      menu: _SearchMenu(
        searchHint: searchHint,
        searchTexts: [
          for (var i = 0; i < itemCount; i++) searchText(i).toLowerCase(),
        ],
        itemBuilder: itemBuilder,
        isSelected: isSelected,
        isEnabled: isEnabled ?? (_) => true,
      ),
    ),
  );
}

class _MenuRoute extends PopupRoute<int> {
  _MenuRoute({
    required this.fieldContext,
    required this.overlayContext,
    required this.themes,
    required this.barrierLabel,
    required this.itemCount,
    required this.menu,
  });

  final BuildContext fieldContext;
  final BuildContext overlayContext;
  final CapturedThemes themes;
  final int itemCount;
  final Widget menu;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  Rect _field = Rect.zero;

  /// Where the field is now. It moves when the window is resized.
  Rect _fieldRect() {
    if (fieldContext.mounted && overlayContext.mounted) {
      final field = fieldContext.findRenderObject();
      final overlay = overlayContext.findRenderObject();
      if (field is RenderBox && field.attached && field.hasSize) {
        _field =
            field.localToGlobal(Offset.zero, ancestor: overlay) & field.size;
      }
    }
    return _field;
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, _) => CustomSingleChildLayout(
        delegate: _MenuLayout(
          field: _fieldRect(),
          // Notches and the on-screen keyboard.
          insets: media.padding + media.viewInsets,
          wantedHeight: math.min(_maxHeight, 80 + itemCount * 48.0),
        ),
        child: themes.wrap(menu),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}

class _MenuLayout extends SingleChildLayoutDelegate {
  _MenuLayout({
    required this.field,
    required this.insets,
    required this.wantedHeight,
  });

  final Rect field;
  final EdgeInsets insets;
  final double wantedHeight;

  double _top() => insets.top + _screenMargin;
  double _bottom(Size size) => size.height - insets.bottom - _screenMargin;
  double _below(Size size) => _bottom(size) - field.bottom - _gap;
  double _above() => field.top - _gap - _top();

  bool _opensBelow(Size size) =>
      _below(size) >= wantedHeight || _below(size) >= _above();

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final screenWidth = math.max(0.0, size.width - 2 * _screenMargin);
    final screenHeight = math.max(0.0, _bottom(size) - _top());
    final room = _opensBelow(size) ? _below(size) : _above();
    return BoxConstraints.tightFor(
      width: math.min(math.max(field.width, _minWidth), screenWidth),
    ).copyWith(
      maxHeight: math.min(
        math.min(math.max(room, _minHeight), wantedHeight),
        screenHeight,
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final top = _opensBelow(size)
        ? field.bottom + _gap
        : field.top - _gap - child.height;
    double within(double value, double min, double max) =>
        value.clamp(min, math.max(min, max)).toDouble();
    return Offset(
      within(
        field.left,
        _screenMargin,
        size.width - _screenMargin - child.width,
      ),
      within(top, _top(), _bottom(size) - child.height),
    );
  }

  @override
  bool shouldRelayout(_MenuLayout old) =>
      field != old.field ||
      insets != old.insets ||
      wantedHeight != old.wantedHeight;
}

/// The search box and the list under it.
class _SearchMenu extends StatefulWidget {
  const _SearchMenu({
    required this.searchHint,
    required this.searchTexts,
    required this.itemBuilder,
    required this.isSelected,
    required this.isEnabled,
  });

  final String searchHint;
  final List<String> searchTexts;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final bool Function(int index) isSelected;
  final bool Function(int index) isEnabled;

  @override
  State<_SearchMenu> createState() => _SearchMenuState();
}

class _SearchMenuState extends State<_SearchMenu> {
  final TextEditingController _searchController = TextEditingController();
  late List<int> _visible = _matching('');

  List<int> _matching(String query) => [
    for (var i = 0; i < widget.searchTexts.length; i++)
      if (widget.searchTexts[i].contains(query)) i,
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) =>
      setState(() => _visible = _matching(raw.trim().toLowerCase()));

  /// Enter picks the first match that can be picked.
  void _onSubmitted(String _) {
    final first = _visible.where(widget.isEnabled).firstOrNull;
    if (first != null) Navigator.pop(context, first);
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(8.r),
          borderSide: BorderSide(color: color, width: width),
        );

    return Material(
      key: const ValueKey('anchored-search-menu'),
      elevation: 8,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8.r),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: _onQueryChanged,
              onSubmitted: _onSubmitted,
              style: GoogleFonts.inter(
                fontSize: 14.sp,
                color: const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.searchHint,
                hintStyle: GoogleFonts.inter(
                  fontSize: 14.sp,
                  color: const Color(0xFF94A3B8),
                ),
                prefixIcon: Icon(
                  Icons.search,
                  size: 20.sp,
                  color: const Color(0xFF64748B),
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(
                          Icons.clear,
                          size: 18.sp,
                          color: const Color(0xFF64748B),
                        ),
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          _onQueryChanged('');
                        },
                      ),
                border: border(const Color(0xFFCBD5E1)),
                enabledBorder: border(const Color(0xFFE2E8F0)),
                focusedBorder: border(const Color(0xFF13B1F2), 1.5),
              ),
            ),
          ),
          Flexible(
            child: _visible.isEmpty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                    child: Text(
                      'No items match your search',
                      style: GoogleFonts.inter(
                        fontSize: 14.sp,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: _visible.length,
                    itemBuilder: (context, row) =>
                        _buildItem(context, _visible[row]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, int index) {
    final selected = widget.isSelected(index);
    final enabled = widget.isEnabled(index);
    return Ink(
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFECFDF5) : null,
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: InkWell(
        onTap: enabled ? () => Navigator.pop(context, index) : null,
        borderRadius: BorderRadius.circular(8.r),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Opacity(
                  opacity: enabled ? 1 : 0.45,
                  child: DefaultTextStyle.merge(
                    style: GoogleFonts.inter(
                      fontSize: 14.sp,
                      color: selected
                          ? const Color(0xFF059669)
                          : const Color(0xFF334155),
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                    child: widget.itemBuilder(context, index),
                  ),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle,
                  color: const Color(0xFF059669),
                  size: 18.sp,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
