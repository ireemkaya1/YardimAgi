import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class WorkListTabs extends StatelessWidget {
  const WorkListTabs({super.key, required this.tabs});

  final List<WorkListTab> tabs;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: AppPalette.mint,
      shape: StadiumBorder(),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: tabs,
      ),
    ),
  );
}

class WorkListSearchBar extends StatelessWidget {
  const WorkListSearchBar({
    super.key,
    required this.searchKey,
    required this.controller,
    required this.hint,
    required this.filterLabel,
    required this.hasFilters,
    required this.onSearchChanged,
    required this.onFilterPressed,
  });

  final Key searchKey;
  final TextEditingController controller;
  final String hint;
  final String filterLabel;
  final bool hasFilters;
  final VoidCallback onSearchChanged;
  final VoidCallback onFilterPressed;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: _searchField()),
      const SizedBox(width: AppSpace.sm),
      IconButton.filledTonal(
        tooltip: hasFilters ? '$filterLabel, etkin filtreler var' : filterLabel,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          backgroundColor: hasFilters ? AppPalette.emerald : AppPalette.mint,
          foregroundColor: hasFilters ? Colors.white : AppPalette.emerald,
        ),
        onPressed: onFilterPressed,
        icon: const Icon(Icons.filter_alt_outlined),
      ),
    ],
  );

  Widget _searchField() {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.sheet)),
      borderSide: BorderSide(color: AppPalette.mintOutline),
    );
    return TextField(
      key: searchKey,
      controller: controller,
      textInputAction: TextInputAction.search,
      onChanged: (_) => onSearchChanged(),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        constraints: const BoxConstraints(minHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AppPalette.emerald, width: 1.5),
        ),
        fillColor: AppPalette.softMint,
        prefixIcon: const Icon(Icons.search_rounded, color: AppPalette.emerald),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Aramayı temizle',
                onPressed: () {
                  controller.clear();
                  onSearchChanged();
                },
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    );
  }
}

class WorkListTab extends StatelessWidget {
  static const _selectedBackground = Color(0xFF056347);

  const WorkListTab({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _selectedBackground : Colors.transparent,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.xs,
              ),
              child: Center(
                child: Text(
                  count == null ? label : '$label ($count)',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? Colors.white : AppPalette.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
