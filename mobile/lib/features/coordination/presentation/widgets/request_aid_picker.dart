import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/request_creation.dart';
import 'quantity_selector.dart';

class RequestAidItemCard extends StatelessWidget {
  const RequestAidItemCard({
    super.key,
    required this.option,
    required this.value,
    required this.validateQuantity,
    required this.onQuantityChanged,
    required this.onRemove,
  });

  final AidCategory option;
  final String value;
  final FormFieldValidator<String> validateQuantity;
  final ValueChanged<String> onQuantityChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Card(
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.action)),
      side: BorderSide(color: AppPalette.divider),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 88),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final type = Theme.of(context).textTheme;
            const removeSize = 48.0;
            final controlsWidth =
                QuantitySelector.preferredWidth(context, value) +
                removeSize +
                AppSpace.xs;
            final detailsWidth =
                constraints.maxWidth - controlsWidth - AppSpace.sm;
            final useInlineLayout =
                detailsWidth >= 128 &&
                MediaQuery.textScalerOf(context).scale(16) <= 19;
            final details = Row(
              children: [
                const AppIconTile(Icons.inventory_2_outlined),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.name,
                        style: type.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (option.unit case final unit?)
                        Text(
                          unit,
                          style: type.bodySmall?.copyWith(
                            fontSize: 13,
                            color: AppPalette.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
            final quantity = QuantitySelector(
              accessibilityLabel: '${option.name} miktarını',
              fieldKey: ValueKey('${option.name} Miktarı'),
              initialValue: value,
              validator: validateQuantity,
              onChanged: onQuantityChanged,
            );
            final remove = SizedBox.square(
              dimension: removeSize,
              child: IconButton(
                tooltip: '${option.name} kalemini kaldır',
                color: AppPalette.muted,
                icon: const Icon(Icons.close_rounded),
                onPressed: onRemove,
              ),
            );
            return Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: useInlineLayout ? detailsWidth : constraints.maxWidth,
                  child: details,
                ),
                SizedBox(
                  width: useInlineLayout ? controlsWidth : constraints.maxWidth,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(child: quantity),
                      const SizedBox(width: AppSpace.xs),
                      remove,
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class RequestAidCategoryPicker extends StatefulWidget {
  const RequestAidCategoryPicker({
    super.key,
    required this.options,
    required this.selected,
  });

  final List<AidCategory> options;
  final Set<String> selected;

  @override
  State<RequestAidCategoryPicker> createState() =>
      _RequestAidCategoryPickerState();
}

class _RequestAidCategoryPickerState extends State<RequestAidCategoryPicker> {
  late final _selected = widget.selected.toSet();

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: 0.8,
    child: SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIconTile(Icons.inventory_2_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Yardım Kalemleri',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppPalette.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Bir veya daha fazla ihtiyaç seçebilirsiniz.',
                  style: TextStyle(color: AppPalette.muted),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: widget.options.length,
              separatorBuilder: (context, index) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final option = widget.options[index];
                final selected = _selected.contains(option.code);
                return CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: selected
                          ? AppPalette.mintOutline
                          : AppPalette.divider,
                    ),
                  ),
                  tileColor: selected ? AppPalette.mint : AppPalette.canvas,
                  title: Text(option.name),
                  subtitle: option.unit == null ? null : Text(option.unit!),
                  value: selected,
                  onChanged: (checked) => setState(() {
                    if (checked == true) {
                      _selected.add(option.code);
                    } else {
                      _selected.remove(option.code);
                    }
                  }),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_selected),
              child: Text('Seçimleri Uygula (${_selected.length})'),
            ),
          ),
        ],
      ),
    ),
  );
}
