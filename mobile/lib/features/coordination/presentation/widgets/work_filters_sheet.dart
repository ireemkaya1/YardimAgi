import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_creation.dart';

Future<T?> showWorkFilters<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      constraints: const BoxConstraints(maxWidth: AppSpace.contentWidth),
      builder: builder,
    );

typedef WorkFilterSelection<S, O> = ({
  RequestUrgency? urgency,
  S? status,
  O order,
  bool cleared,
});

class WorkFiltersSheet<S, O> extends StatefulWidget {
  const WorkFiltersSheet({
    super.key,
    required this.initial,
    required this.defaultOrder,
    required this.orders,
    required this.orderLabel,
    required this.orderIcon,
    required this.onApply,
    required this.statuses,
    required this.statusTitle,
    required this.statusLabel,
    this.notice,
    this.dragHandleKey,
  });

  final WorkFilterSelection<S, O> initial;
  final O defaultOrder;
  final List<O> orders;
  final String Function(O) orderLabel;
  final IconData Function(O) orderIcon;
  final ValueChanged<WorkFilterSelection<S, O>> onApply;
  final List<S> statuses;
  final String statusTitle;
  final String Function(S) statusLabel;
  final String? notice;
  final Key? dragHandleKey;

  @override
  State<WorkFiltersSheet<S, O>> createState() => _WorkFiltersSheetState<S, O>();
}

class _WorkFiltersSheetState<S, O> extends State<WorkFiltersSheet<S, O>> {
  late RequestUrgency? _urgency = widget.initial.urgency;
  late S? _status = widget.initial.status;
  late O _order = widget.initial.order;
  bool _cleared = false;

  void _clear() => setState(() {
    _urgency = null;
    _status = null;
    _order = widget.defaultOrder;
    _cleared = true;
  });

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            child: Tooltip(
              message: 'Filtre panelini kapat',
              child: InkResponse(
                onTap: () => Navigator.pop(context),
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: SizedBox(
                      key: widget.dragHandleKey,
                      width: 36,
                      height: 4,
                      child: const DecoratedBox(
                        decoration: ShapeDecoration(
                          color: AppPalette.outline,
                          shape: StadiumBorder(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.xl,
                0,
                AppSpace.xl,
                AppSpace.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Filtrele ve sırala',
                            style: type.titleLarge?.copyWith(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      TextButton(
                        onPressed: _clear,
                        style: TextButton.styleFrom(
                          foregroundColor: AppPalette.emerald,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.xs,
                          ),
                          textStyle: type.labelLarge?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: const Text('Temizle'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.page),
                  _FilterSection(title: 'Aciliyet', child: _urgencyGrid()),
                  const Divider(height: AppSpace.xl),
                  if (widget.statuses.isNotEmpty) ...[
                    _FilterSection(
                      title: widget.statusTitle,
                      child: Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.sm,
                        children: [
                          for (final status in widget.statuses)
                            _FilterOption(
                              label: widget.statusLabel(status),
                              selected: _status == status,
                              foreground: AppPalette.emerald,
                              selectedBackground: AppPalette.mint,
                              onPressed: () => setState(
                                () =>
                                    _status = _status == status ? null : status,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Divider(height: AppSpace.xl),
                  ],
                  _FilterSection(
                    title: 'Sıralama',
                    child: RadioGroup<O>(
                      groupValue: _order,
                      onChanged: (order) {
                        if (order != null) setState(() => _order = order);
                      },
                      child: Column(
                        children: [
                          for (final order in widget.orders)
                            RadioListTile<O>(
                              value: order,
                              title: Text(
                                widget.orderLabel(order),
                                style: type.bodyMedium,
                              ),
                              secondary: Icon(
                                widget.orderIcon(order),
                                color: AppPalette.muted,
                              ),
                              controlAffinity: ListTileControlAffinity.trailing,
                              activeColor: AppPalette.emerald,
                              minTileHeight: 48,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.page),
                  if (widget.notice case final notice?) ...[
                    AppNotice(notice, icon: Icons.info_outline_rounded),
                    const SizedBox(height: AppSpace.page),
                  ],
                  FilledButton(
                    onPressed: () => widget.onApply((
                      urgency: _urgency,
                      status: _status,
                      order: _order,
                      cleared: _cleared,
                    )),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppPalette.emerald,
                      foregroundColor: Colors.white,
                      minimumSize: AppTheme.actionSize,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(
                          Radius.circular(AppRadius.field),
                        ),
                      ),
                      textStyle: type.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text(
                      'Filtreleri Uygula',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _urgencyGrid() => LayoutBuilder(
    builder: (context, constraints) {
      final columnWidth = (constraints.maxWidth - AppSpace.sm) / 2;
      final labelSize = MediaQuery.textScalerOf(context).scale(14);
      final optionWidth = columnWidth >= 64 + 3 * labelSize
          ? columnWidth
          : constraints.maxWidth;

      return Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final MapEntry(key: urgency, value: colors)
              in _urgencyColors.entries)
            SizedBox(
              width: optionWidth,
              child: _FilterOption(
                label: urgency.label,
                selected: _urgency == urgency,
                foreground: colors.foreground,
                selectedBackground: colors.background,
                showIndicator: true,
                onPressed: () => setState(
                  () => _urgency = _urgency == urgency ? null : urgency,
                ),
              ),
            ),
        ],
      );
    },
  );
}

const _urgencyColors = {
  RequestUrgency.low: (
    foreground: Color(0xFF42765A),
    background: Color(0xFFE8F3E9),
  ),
  RequestUrgency.medium: (
    foreground: Color(0xFF316590),
    background: Color(0xFFEAF1FA),
  ),
  RequestUrgency.high: (
    foreground: Color(0xFF9B650F),
    background: Color(0xFFFFF2DA),
  ),
  RequestUrgency.critical: (
    foreground: Color(0xFFB53232),
    background: Color(0xFFFDE8E7),
  ),
};

class _FilterSection extends StatelessWidget {
  const _FilterSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      const SizedBox(height: AppSpace.sm),
      child,
    ],
  );
}

class _FilterOption extends StatelessWidget {
  const _FilterOption({
    required this.label,
    required this.selected,
    required this.foreground,
    required this.selectedBackground,
    required this.onPressed,
    this.showIndicator = false,
  });

  final String label;
  final bool selected;
  final Color foreground;
  final Color selectedBackground;
  final VoidCallback onPressed;
  final bool showIndicator;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: selected ? selectedBackground : Colors.white,
        foregroundColor: selected || showIndicator
            ? foreground
            : AppPalette.ink,
        side: BorderSide(color: selected ? foreground : AppPalette.divider),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        shape: showIndicator
            ? const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
              )
            : const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIndicator) ...[
            Icon(Icons.circle, size: 10, color: foreground),
            const SizedBox(width: AppSpace.sm),
          ],
          Flexible(
            fit: showIndicator ? FlexFit.tight : FlexFit.loose,
            child: Text(label),
          ),
          if (selected || showIndicator) ...[
            const SizedBox(width: AppSpace.xs),
            SizedBox(
              width: 18,
              child: selected
                  ? const Icon(Icons.check_rounded, size: 18)
                  : null,
            ),
          ],
        ],
      ),
    ),
  );
}
