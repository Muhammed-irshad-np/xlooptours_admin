import 'package:flutter/material.dart';

import 'anchored_search_menu.dart';

/// Dropdowns with at least this many items open a searchable picker instead
/// of the plain Material menu. See rules.md ("Dropdowns").
const int kSearchableDropdownThreshold = 4;

/// Drop-in replacement for [DropdownButtonFormField].
///
/// The closed field is the real [DropdownButtonFormField], so decoration,
/// hint, validation and error text look exactly as before. When the list has
/// [kSearchableDropdownThreshold] or more items, tapping it opens a
/// searchable list next to it instead of the Material menu. Set [searchable]
/// to force either way.
class AppDropdownFormField<T> extends StatefulWidget {
  const AppDropdownFormField({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.initialValue,
    this.selectedItemBuilder,
    this.hint,
    this.disabledHint,
    this.onTap,
    this.elevation = 8,
    this.style,
    this.icon,
    this.iconDisabledColor,
    this.iconEnabledColor,
    this.iconSize = 24.0,
    this.isDense = true,
    this.isExpanded = false,
    this.itemHeight,
    this.focusColor,
    this.focusNode,
    this.autofocus = false,
    this.dropdownColor,
    this.decoration,
    this.onSaved,
    this.validator,
    this.autovalidateMode,
    this.menuMaxHeight,
    this.alignment = AlignmentDirectional.centerStart,
    this.borderRadius,
    this.padding,
    this.searchable,
    this.searchHint = 'Search…',
  });

  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;

  /// Same as [initialValue]; kept so existing `value:` call sites still work.
  final T? value;
  final T? initialValue;
  final DropdownButtonBuilder? selectedItemBuilder;
  final Widget? hint;
  final Widget? disabledHint;
  final VoidCallback? onTap;
  final int elevation;
  final TextStyle? style;
  final Widget? icon;
  final Color? iconDisabledColor;
  final Color? iconEnabledColor;
  final double iconSize;
  final bool isDense;
  final bool isExpanded;
  final double? itemHeight;
  final Color? focusColor;
  final FocusNode? focusNode;
  final bool autofocus;
  final Color? dropdownColor;
  final InputDecoration? decoration;
  final FormFieldSetter<T>? onSaved;
  final FormFieldValidator<T>? validator;
  final AutovalidateMode? autovalidateMode;
  final double? menuMaxHeight;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  /// Null = automatic (searchable when items >= [kSearchableDropdownThreshold]).
  final bool? searchable;

  final String searchHint;

  @override
  State<AppDropdownFormField<T>> createState() => _AppDropdownFormFieldState<T>();
}

class _AppDropdownFormFieldState<T> extends State<AppDropdownFormField<T>> {
  final GlobalKey<FormFieldState<T>> _fieldKey = GlobalKey<FormFieldState<T>>();

  Future<void> _openSearch() async {
    widget.onTap?.call();
    final field = _fieldKey.currentState;
    final picked = await _showSearchMenu<T>(
      context: context,
      items: widget.items!,
      selectedValue: field?.value,
      searchHint: widget.searchHint,
    );
    if (picked == null || !mounted) return;
    picked.onTap?.call();
    // didChange updates the form field and calls onChanged.
    _fieldKey.currentState?.didChange(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final field = DropdownButtonFormField<T>(
      key: _fieldKey,
      items: widget.items,
      onChanged: widget.onChanged,
      initialValue: widget.initialValue ?? widget.value,
      selectedItemBuilder: widget.selectedItemBuilder,
      hint: widget.hint,
      disabledHint: widget.disabledHint,
      onTap: widget.onTap,
      elevation: widget.elevation,
      style: widget.style,
      icon: widget.icon,
      iconDisabledColor: widget.iconDisabledColor,
      iconEnabledColor: widget.iconEnabledColor,
      iconSize: widget.iconSize,
      isDense: widget.isDense,
      isExpanded: widget.isExpanded,
      itemHeight: widget.itemHeight,
      focusColor: widget.focusColor,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      dropdownColor: widget.dropdownColor,
      decoration: widget.decoration,
      onSaved: widget.onSaved,
      validator: widget.validator,
      autovalidateMode: widget.autovalidateMode,
      menuMaxHeight: widget.menuMaxHeight,
      alignment: widget.alignment,
      borderRadius: widget.borderRadius,
      padding: widget.padding,
    );

    final enabled = widget.onChanged != null && (widget.items?.isNotEmpty ?? false);
    if (!enabled || !_useSearch(widget.searchable, widget.items)) return field;
    return _SearchTapOverlay(
      onTap: _openSearch,
      // Leave a decoration suffix (e.g. a "quick add" IconButton) clickable.
      endInset: widget.decoration?.suffixIcon != null ? 48 : 0,
      child: field,
    );
  }
}

/// Drop-in replacement for [DropdownButton] (the non-form variant used for
/// filters and toolbars). Same search behaviour as [AppDropdownFormField].
class AppDropdownButton<T> extends StatelessWidget {
  const AppDropdownButton({
    super.key,
    required this.items,
    required this.onChanged,
    this.value,
    this.selectedItemBuilder,
    this.hint,
    this.disabledHint,
    this.onTap,
    this.elevation = 8,
    this.style,
    this.underline,
    this.icon,
    this.iconDisabledColor,
    this.iconEnabledColor,
    this.iconSize = 24.0,
    this.isDense = false,
    this.isExpanded = false,
    this.itemHeight = kMinInteractiveDimension,
    this.focusColor,
    this.focusNode,
    this.autofocus = false,
    this.dropdownColor,
    this.menuMaxHeight,
    this.alignment = AlignmentDirectional.centerStart,
    this.borderRadius,
    this.padding,
    this.searchable,
    this.searchHint = 'Search…',
  });

  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final DropdownButtonBuilder? selectedItemBuilder;
  final Widget? hint;
  final Widget? disabledHint;
  final VoidCallback? onTap;
  final int elevation;
  final TextStyle? style;
  final Widget? underline;
  final Widget? icon;
  final Color? iconDisabledColor;
  final Color? iconEnabledColor;
  final double iconSize;
  final bool isDense;
  final bool isExpanded;
  final double? itemHeight;
  final Color? focusColor;
  final FocusNode? focusNode;
  final bool autofocus;
  final Color? dropdownColor;
  final double? menuMaxHeight;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final bool? searchable;
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    final button = DropdownButton<T>(
      items: items,
      onChanged: onChanged,
      value: value,
      selectedItemBuilder: selectedItemBuilder,
      hint: hint,
      disabledHint: disabledHint,
      onTap: onTap,
      elevation: elevation,
      style: style,
      underline: underline,
      icon: icon,
      iconDisabledColor: iconDisabledColor,
      iconEnabledColor: iconEnabledColor,
      iconSize: iconSize,
      isDense: isDense,
      isExpanded: isExpanded,
      itemHeight: itemHeight,
      focusColor: focusColor,
      focusNode: focusNode,
      autofocus: autofocus,
      dropdownColor: dropdownColor,
      menuMaxHeight: menuMaxHeight,
      alignment: alignment,
      borderRadius: borderRadius,
      padding: padding,
    );

    final enabled = onChanged != null && (items?.isNotEmpty ?? false);
    if (!enabled || !_useSearch(searchable, items)) return button;

    return _SearchTapOverlay(
      onTap: () async {
        onTap?.call();
        final picked = await _showSearchMenu<T>(
          context: context,
          items: items!,
          selectedValue: value,
          searchHint: searchHint,
        );
        if (picked == null) return;
        picked.onTap?.call();
        onChanged?.call(picked.value);
      },
      child: button,
    );
  }
}

/// Opens the searchable list next to the dropdown that [context] belongs to.
/// Returns null when closed without picking. The whole item is returned, so a
/// `null`-valued one (e.g. "All") can be told apart from that.
Future<DropdownMenuItem<T>?> _showSearchMenu<T>({
  required BuildContext context,
  required List<DropdownMenuItem<T>> items,
  required String searchHint,
  T? selectedValue,
}) async {
  final index = await showAnchoredSearchMenu(
    context: context,
    itemCount: items.length,
    searchText: (i) => _searchTextOf(items[i]),
    itemBuilder: (_, i) => items[i].child,
    isSelected: (i) => items[i].enabled && items[i].value == selectedValue,
    isEnabled: (i) => items[i].enabled,
    searchHint: searchHint,
  );
  return index == null ? null : items[index];
}

bool _useSearch<T>(bool? searchable, List<DropdownMenuItem<T>>? items) =>
    searchable ?? (items?.length ?? 0) >= kSearchableDropdownThreshold;

/// Sits over the real dropdown so taps open the search list instead of the
/// Material menu, while the dropdown still draws itself.
class _SearchTapOverlay extends StatelessWidget {
  const _SearchTapOverlay({required this.onTap, required this.child, this.endInset = 0});

  final VoidCallback onTap;
  final Widget child;

  /// Width left uncovered at the trailing edge.
  final double endInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        PositionedDirectional(
          top: 0,
          bottom: 0,
          start: 0,
          end: endInset,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
            ),
          ),
        ),
      ],
    );
  }
}

/// Plain text shown by a dropdown item, used for searching. Walks the common
/// layout wrappers (Row, Padding, Expanded, Container, ...) collecting Text.
String _textOf(Widget? widget) {
  if (widget == null) return '';
  final parts = <String>[];
  void visit(Widget? w) {
    if (w == null) return;
    if (w is Text) {
      final s = w.data ?? w.textSpan?.toPlainText() ?? '';
      if (s.isNotEmpty) parts.add(s);
    } else if (w is RichText) {
      parts.add(w.text.toPlainText());
    } else if (w is MultiChildRenderObjectWidget) {
      w.children.forEach(visit);
    } else if (w is SingleChildRenderObjectWidget) {
      visit(w.child);
    } else if (w is ProxyWidget) {
      visit(w.child);
    } else if (w is Container) {
      visit(w.child);
    } else if (w is Tooltip) {
      visit(w.child);
    }
  }

  visit(widget);
  return parts.join(' ').trim();
}

String _searchTextOf<T>(DropdownMenuItem<T> item) {
  final text = _textOf(item.child);
  return text.isNotEmpty ? text : (item.value?.toString() ?? '');
}
