import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';

class QuantitySelector extends StatefulWidget {
  const QuantitySelector({
    super.key,
    required this.accessibilityLabel,
    required this.fieldKey,
    required this.initialValue,
    required this.validator,
    required this.onChanged,
    this.enabled = true,
  });

  final String accessibilityLabel;
  final Key fieldKey;
  final String initialValue;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;
  final bool enabled;

  static const _horizontalPadding = AppSpace.xs;

  static TextStyle _numberStyle(BuildContext context) =>
      (Theme.of(context).textTheme.titleMedium ?? const TextStyle()).copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
      );

  static bool _usesLargeTargets(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(18) > 22;

  static Size _arrowSize(BuildContext context) =>
      _usesLargeTargets(context) ? const Size(48, 48) : const Size(44, 32);

  static Size _measure(
    BuildContext context,
    String text, {
    double maxWidth = double.infinity,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text.isEmpty ? '0' : text,
        style: _numberStyle(context),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    final size = painter.size;
    painter.dispose();
    return size;
  }

  static double preferredWidth(BuildContext context, String value) {
    final minimum = _usesLargeTargets(context) ? 136.0 : 100.0;
    final textWidth = _measure(context, value).width.ceilToDouble();
    return math.max(
      minimum,
      textWidth + _horizontalPadding * 2 + _arrowSize(context).width + 3,
    );
  }

  @override
  State<QuantitySelector> createState() => _QuantitySelectorState();
}

class _QuantitySelectorState extends State<QuantitySelector> {
  late final _controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(FormFieldState<String> field, String value) {
    field.didChange(value);
    widget.onChanged(value);
  }

  void _step(FormFieldState<String> field, int quantity) {
    final text = quantity.toString();
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _update(field, text);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final arrowSize = QuantitySelector._arrowSize(context);
    return FormField<String>(
      initialValue: widget.initialValue,
      validator: widget.validator,
      enabled: widget.enabled,
      builder: (field) {
        final text = field.value ?? '';
        final current = int.tryParse(text.trim());
        final valid = widget.enabled && current != null && current >= 1;
        final incremented = valid ? current + 1 : null;
        final error = field.errorText;
        return SizedBox(
          width: QuantitySelector.preferredWidth(context, text),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final textWidth =
                      constraints.maxWidth -
                      arrowSize.width -
                      QuantitySelector._horizontalPadding * 2 -
                      3;
                  final textHeight = QuantitySelector._measure(
                    context,
                    text,
                    maxWidth: math.max(1, textWidth),
                  ).height;
                  return SizedBox(
                    height: math.max(
                      arrowSize.height * 2,
                      textHeight + AppSpace.md,
                    ),
                    child: Material(
                      color: AppPalette.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppSpace.md),
                        side: BorderSide(
                          color: error == null
                              ? AppPalette.outline
                              : AppPalette.error,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Semantics(
                              label: '${widget.accessibilityLabel} düzenle',
                              child: TextField(
                                key: widget.fieldKey,
                                controller: _controller,
                                enabled: widget.enabled,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.done,
                                inputFormatters: [
                                  FilteringTextInputFormatter
                                      .singleLineFormatter,
                                ],
                                maxLines: null,
                                textAlign: TextAlign.center,
                                textAlignVertical: TextAlignVertical.center,
                                style: QuantitySelector._numberStyle(context),
                                decoration: const InputDecoration(
                                  filled: false,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal:
                                        QuantitySelector._horizontalPadding,
                                  ),
                                ),
                                onChanged: (value) => _update(field, value),
                              ),
                            ),
                          ),
                          const SizedBox(
                            width: 1,
                            child: ColoredBox(color: AppPalette.divider),
                          ),
                          SizedBox(
                            width: arrowSize.width,
                            child: ColoredBox(
                              color: AppPalette.softMint,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _arrow(
                                          'artır',
                                          Icons.keyboard_arrow_up_rounded,
                                          incremented != null &&
                                                  incremented > current!
                                              ? () => _step(field, incremented)
                                              : null,
                                        ),
                                      ),
                                      Expanded(
                                        child: _arrow(
                                          'azalt',
                                          Icons.keyboard_arrow_down_rounded,
                                          valid && current > 1
                                              ? () => _step(field, current - 1)
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const IgnorePointer(
                                    child: Center(
                                      child: SizedBox(
                                        width: double.infinity,
                                        height: 1,
                                        child: ColoredBox(
                                          color: AppPalette.divider,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.xs),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: type.bodySmall?.copyWith(color: AppPalette.error),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _arrow(String action, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: '${widget.accessibilityLabel} $action',
        color: AppPalette.emerald,
        style: IconButton.styleFrom(
          iconSize: 20,
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: onPressed,
        icon: Icon(icon),
      );
}
