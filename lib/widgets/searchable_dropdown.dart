import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/widgets/anchored_search_menu.dart';

class SearchableDropdown<T> extends FormField<T> {
  final List<T> items;
  final T? value;
  final String labelText;
  final String searchHint;
  final String Function(T) itemToString;
  final ValueChanged<T?> onChanged;
  final Widget Function(BuildContext, T)? itemWidgetBuilder;

  /// Replaces the default outlined look, so the field can match the
  /// surrounding form. [labelText] still titles the search dialog.
  final InputDecoration? decoration;
  final TextStyle? style;

  /// Shown at the start of the field, e.g. a search icon so users can tell
  /// the list is searchable before opening it.
  final Widget? prefixIcon;

  SearchableDropdown({
    super.key,
    required this.items,
    this.value,
    required this.labelText,
    this.searchHint = 'Search…',
    required this.itemToString,
    required this.onChanged,
    this.itemWidgetBuilder,
    this.decoration,
    this.style,
    this.prefixIcon,
    super.validator,
    super.enabled,
  }) : super(
          initialValue: value,
          builder: (FormFieldState<T> state) {
            final context = state.context;
            final hasError = state.hasError;
            final displayValue = state.value != null ? itemToString(state.value as T) : '';

            return GestureDetector(
              onTap: !state.widget.enabled
                  ? null
                  : () {
                showAnchoredSearchMenu(
                  context: context,
                  itemCount: items.length,
                  searchText: (i) => itemToString(items[i]),
                  itemBuilder: (context, i) =>
                      itemWidgetBuilder?.call(context, items[i]) ??
                      Text(itemToString(items[i])),
                  isSelected: (i) => items[i] == state.value,
                  searchHint: searchHint,
                ).then((index) {
                  if (index != null && state.mounted) {
                    state.didChange(items[index]);
                    onChanged(items[index]);
                  }
                });
              },
              child: InputDecorator(
                decoration: (decoration ??
                        InputDecoration(
                          labelText: labelText,
                          border: const OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                        ))
                    .copyWith(
                  errorText: hasError ? state.errorText : null,
                  prefixIcon: decoration?.prefixIcon ?? prefixIcon,
                  suffixIcon: decoration?.suffixIcon ??
                      Icon(
                        Icons.arrow_drop_down,
                        color: const Color(0xFF64748B),
                        size: 24.sp,
                      ),
                ),
                isEmpty: state.value == null,
                child: Text(
                  displayValue,
                  style: style ??
                      GoogleFonts.inter(
                        fontSize: 14.sp,
                        color: state.value == null ? const Color(0xFF94A3B8) : const Color(0xFF0F172A),
                        fontWeight: state.value == null ? FontWeight.w400 : FontWeight.w500,
                      ),
                ),
              ),
            );
          },
        );
}
