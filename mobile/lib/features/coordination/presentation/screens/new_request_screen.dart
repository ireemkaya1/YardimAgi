import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/delivery_address.dart';
import '../../data/delivery_locations.dart';
import '../../data/request_creation.dart';
import '../request_creation_providers.dart';
import '../widgets/quantity_selector.dart';
import 'delivery_map_screen.dart';

enum _LocationSource { addressSearch, map, device }

class NewRequestScreen extends ConsumerStatefulWidget {
  const NewRequestScreen({super.key});

  @override
  ConsumerState<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends ConsumerState<NewRequestScreen> {
  static const _titles = [
    'Hangi yardımlara ihtiyaç var?',
    'Yardım nereye ulaştırılacak?',
    'Talep detayları',
  ];
  static const _subtitles = [
    'Yardım türlerini ve ihtiyaç duyulan miktarları belirleyin.',
    'Teslimat noktasını belirleyin.',
    'Yardımın önceliğini ve kapsamını belirtin.',
  ];
  static const _sections = ['İhtiyaç', 'Konum', 'Detaylar'];
  static const _bottomActionStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, 52)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.field)),
      ),
    ),
    textStyle: WidgetStatePropertyAll(
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );

  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _quantities = <String, String>{};
  final _pointAddressDrafts = <LatLng, String>{};
  final _province = TextEditingController();
  final _district = TextEditingController();
  final _neighborhood = TextEditingController();
  final _street = TextEditingController();
  final _door = TextEditingController();
  final _landmark = TextEditingController();
  final _people = TextEditingController(text: '1');
  final _description = TextEditingController();
  final _contact = TextEditingController();
  final _phone = TextEditingController();
  int _step = 0;
  bool _editingAddress = false;
  bool _locating = false;
  bool _addressLookupFailed = false;
  ConfirmedDeliveryLocation? _confirmedLocation;
  LatLng? _pointAwaitingAddress;
  LatLng? _lastMapPoint;
  bool _includeAddressDetails = false;
  String? _locationError;
  String? _error;
  RequestSubmissionUncertain? _uncertainSubmission;
  bool _confirmingResubmission = false;
  RequestUrgency _urgency = RequestUrgency.medium;

  @override
  void dispose() {
    _scroll.dispose();
    for (final controller in [
      _province,
      _district,
      _neighborhood,
      _street,
      _door,
      _landmark,
      _people,
      _description,
      _contact,
      _phone,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _value(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  ManualDeliveryAddress get _enteredAddress => (
    street: _value(_street),
    neighborhood: _value(_neighborhood),
    district: _value(_district),
    province: _value(_province),
    buildingNumber: _value(_door),
  );

  String? get _requestDescription {
    final parts = [
      ?_value(_description),
      if (_includeAddressDetails)
        if (_value(_landmark) case final note?) 'Ek adres tarifi: $note',
    ];
    return parts.isEmpty ? null : parts.join('\n');
  }

  void _changeLocation({bool editAddress = false}) {
    setState(() {
      _confirmedLocation = null;
      _pointAwaitingAddress = null;
      _addressLookupFailed = false;
      _includeAddressDetails = false;
      _locationError = null;
      if (editAddress) _editingAddress = true;
    });
  }

  Future<String?> _addressFor(DeliveryLocations service, LatLng point) async {
    try {
      final label = (await service.reverseLookup(point))?.label;
      return label == null || label.isEmpty ? null : label;
    } catch (_) {
      return null;
    }
  }

  String? _positiveInteger(String? text) {
    final value = int.tryParse(text?.trim() ?? '');
    return value == null || value < 1 ? 'En az 1 tam sayı girin.' : null;
  }

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _step = step;
      _error = null;
    });
  }

  bool _validateFields() {
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isEmpty) return true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final field = invalid.first.context;
      if (mounted && field.mounted) {
        Scrollable.ensureVisible(
          field,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
    return false;
  }

  Future<void> _pickCategories(List<AidCategory> options) async {
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<Set<String>>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _CategoryPicker(options: options, selected: _quantities.keys.toSet()),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _quantities.removeWhere((code, _) => !selected.contains(code));
      for (final code in selected) {
        _quantities.putIfAbsent(code, () => '1');
      }
      _error = null;
    });
  }

  Future<void> _chooseLocation(_LocationSource source) async {
    if (_locating) return;
    FocusScope.of(context).unfocus();
    final enteredAddress = _enteredAddress;
    final lookup = source == _LocationSource.addressSearch;
    final useEnteredAddress =
        lookup || (source == _LocationSource.map && _addressLookupFailed);
    if (lookup &&
        (enteredAddress.province == null ||
            (enteredAddress.street == null &&
                enteredAddress.neighborhood == null &&
                enteredAddress.district == null))) {
      setState(
        () => _locationError =
            'Aramak için il ve en az bir yer bilgisi girin veya haritadan seçin.',
      );
      return;
    }
    final service = ref.read(deliveryLocationsProvider);
    setState(() {
      _locating = true;
      if (!_addressLookupFailed || lookup) _locationError = null;
    });
    try {
      final LatLng point;
      final String? address;
      if (source == _LocationSource.device) {
        point = await service.currentPoint();
        if (!isDeliveryPoint(point)) {
          throw const LocationIssue('Geçerli bir cihaz konumu alınamadı.');
        }
        if (!mounted) return;
        address = await _addressFor(service, point);
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: const Icon(Icons.my_location),
            title: const Text('Cihaz konumu onaylansın mı?'),
            content: Text(
              [
                ?address,
                'Bu konumu yalnızca teslimat noktasındaysanız onaylayın.',
              ].join('\n\n'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Konumu Onayla'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
      } else {
        var candidates = const <LatLng>[];
        if (lookup) {
          String? message;
          try {
            candidates = await service.lookup(enteredAddress.searchQuery);
          } catch (error) {
            message = error is LocationIssue
                ? error.message
                : 'Adres aranamadı.';
          }
          if (!mounted) return;
          if (candidates.isEmpty) {
            setState(() {
              _addressLookupFailed = true;
              _locationError =
                  '${message ?? 'Adres bulunamadı.'} '
                  'Girdiğiniz adres saklandı. Teslimat noktasını haritadan seçebilirsiniz.';
            });
            return;
          }
          setState(() => _addressLookupFailed = false);
        }
        final selected = await Navigator.of(context, rootNavigator: true)
            .push<LatLng>(
              MaterialPageRoute(
                builder: (context) => DeliveryMapScreen(
                  candidates: candidates,
                  initialPoint: lookup ? null : _lastMapPoint,
                ),
              ),
            );
        if (!mounted || selected == null || !isDeliveryPoint(selected)) return;
        point = selected;
        final enteredLabel = enteredAddress.label;
        address = useEnteredAddress && enteredLabel.isNotEmpty
            ? enteredLabel
            : await _addressFor(service, point);
      }
      if (!mounted) return;
      setState(() {
        _confirmedLocation = address == null
            ? null
            : (point: point, address: address);
        _pointAwaitingAddress = address == null ? point : null;
        _lastMapPoint = point;
        _addressLookupFailed = false;
        _includeAddressDetails = false;
        _locationError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locationError = error is LocationIssue
            ? error.message
            : 'Konum alınamadı. Tekrar deneyin veya başka bir yöntem seçin.';
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<bool> _confirmResubmission() async {
    _confirmingResubmission = true;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Talep yeniden gönderilsin mi?'),
              content: const Text(
                'İlk gönderim bir kayıt oluşturmuş olabilir. Benim Taleplerim listesini kontrol edin. Yeniden göndermek ikinci bir kayıt oluşturabilir.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Vazgeç'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Yeniden Gönder'),
                ),
              ],
            ),
          ) ==
          true;
    } finally {
      _confirmingResubmission = false;
    }
  }

  Future<void> _advance(List<AidCategory> options) async {
    if (_locating ||
        _confirmingResubmission ||
        ref.read(requestSubmissionProvider)) {
      return;
    }
    FocusScope.of(context).unfocus();
    if (_step == 0) {
      if (!options.any((option) => _quantities.containsKey(option.code))) {
        setState(() => _error = 'En az bir ihtiyaç kalemi ekleyin.');
      } else if (_validateFields()) {
        _goToStep(1);
      }
      return;
    }
    if (_step == 1) {
      final pendingPoint = _pointAwaitingAddress;
      if (_confirmedLocation == null && pendingPoint == null) {
        setState(
          () =>
              _locationError = 'Devam etmek için teslimat noktasını onaylayın.',
        );
        return;
      }
      if (!_validateFields()) return;
      if (pendingPoint != null) {
        final address = _pointAddressDrafts[pendingPoint]?.trim();
        if (address == null || address.isEmpty) return;
        _confirmedLocation = (point: pendingPoint, address: address);
        _pointAwaitingAddress = null;
      }
      _goToStep(2);
      return;
    }
    final location = _confirmedLocation;
    if (location == null || !isDeliveryPoint(location.point)) {
      _goToStep(1);
      return;
    }
    if (!_validateFields()) return;
    final quantities = <String, int>{};
    for (final option in options) {
      if (_quantities[option.code] case final raw?) {
        final quantity = int.tryParse(raw.trim());
        if (quantity == null || quantity < 1) {
          _goToStep(0);
          return;
        }
        quantities[option.code] = quantity;
      }
    }
    if (quantities.isEmpty) {
      _goToStep(0);
      return;
    }
    if (_uncertainSubmission != null) {
      final session = ref.read(authenticatedApiSessionProvider);
      if (session == null ||
          !await _confirmResubmission() ||
          !mounted ||
          !identical(ref.read(authenticatedApiSessionProvider), session)) {
        return;
      }
    }
    setState(() => _error = null);
    try {
      final id = await ref
          .read(requestSubmissionProvider.notifier)
          .submit(
            RequestDraft(
              latitude: location.point.latitude,
              longitude: location.point.longitude,
              quantities: quantities,
              people: int.parse(_people.text.trim()),
              urgency: _urgency,
              address: location.address,
              description: _requestDescription,
              contactName: _value(_contact),
              contactPhone: _value(_phone),
            ),
          );
      if (!mounted || id == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Talep oluşturuldu. Talep no: $id')),
      );
      context.goNamed('requests');
    } on RequestSubmissionUncertain catch (outcome) {
      if (mounted) setState(() => _uncertainSubmission = outcome);
    } catch (error) {
      if (!mounted) return;
      final status = error is DioException ? error.response?.statusCode : null;
      setState(
        () => _error = switch (status) {
          400 ||
          422 => 'Talep bilgileri kabul edilmedi. Alanları kontrol edin.',
          401 => 'Oturum süreniz doldu. Tekrar giriş yapın.',
          403 => 'Talep oluşturma yetkiniz bulunmuyor.',
          _ =>
            'Talep sonucu doğrulanamadı. Yeniden göndermeden önce Benim Taleplerim listesini kontrol edin.',
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(aidCategoriesProvider);
    final options = categories.asData?.value ?? const <AidCategory>[];
    final submitting = ref.watch(requestSubmissionProvider);
    return Column(
      children: [
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(overscroll: false),
            child: SingleChildScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
              padding: const EdgeInsets.fromLTRB(20, AppSpace.lg, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpace.contentWidth,
                  ),
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _stepHeading(),
                        const SizedBox(height: AppSpace.page),
                        KeyedSubtree(
                          key: ValueKey(_step),
                          child: switch (_step) {
                            0 => _needs(categories, options),
                            1 => _location(),
                            _ => _details(submitting),
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppPalette.surface,
            border: Border(top: BorderSide(color: AppPalette.divider)),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpace.contentWidth,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if ((_error ??
                              (_step == 2 && !submitting
                                  ? _uncertainSubmission?.message
                                  : null))
                          case final message?) ...[
                        _message(message),
                        const SizedBox(height: 6),
                      ],
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_step > 0) ...[
                              Expanded(
                                child: OutlinedButton(
                                  style: _bottomActionStyle,
                                  onPressed: submitting || _locating
                                      ? null
                                      : () => _goToStep(_step - 1),
                                  child: const Text(
                                    'Geri',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: FilledButton(
                                style: _bottomActionStyle,
                                onPressed:
                                    submitting ||
                                        _locating ||
                                        (_step == 0 && options.isEmpty)
                                    ? null
                                    : () => _advance(options),
                                child: Text(
                                  submitting
                                      ? 'Gönderiliyor…'
                                      : _step == 2
                                      ? 'Talebi Oluştur'
                                      : 'Devam Et',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepHeading() {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Talep adımı ${_step + 1} / 3: ${_sections[_step]}',
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stepWidth = constraints.maxWidth / _sections.length;
              const circleSize = 30.0;
              return Stack(
                children: [
                  for (var index = 0; index < _sections.length - 1; index++)
                    Positioned(
                      top: (circleSize - 2) / 2,
                      left: stepWidth * (index + 0.5) + circleSize / 2,
                      width: (stepWidth - circleSize).clamp(
                        0.0,
                        double.infinity,
                      ),
                      height: 2,
                      child: ColoredBox(
                        color: index < _step
                            ? AppPalette.progressComplete
                            : AppPalette.divider,
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var index = 0; index < _sections.length; index++)
                        Expanded(child: _stepMarker(index, circleSize, type)),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        Text(
          _titles[_step],
          style: type.titleLarge?.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _subtitles[_step],
          style: type.bodyMedium?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: AppPalette.muted,
          ),
        ),
      ],
    );
  }

  Widget _stepMarker(int index, double circleSize, TextTheme type) {
    final active = index == _step;
    final complete = index < _step;
    return Column(
      children: [
        Container(
          alignment: Alignment.center,
          width: circleSize,
          height: circleSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active
                ? AppPalette.emerald
                : complete
                ? AppPalette.mint
                : AppPalette.canvas,
            border: !active && !complete
                ? Border.all(color: AppPalette.outline)
                : null,
          ),
          child: complete
              ? const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: AppPalette.emerald,
                )
              : Text(
                  '${index + 1}',
                  // The label below can scale and wrap without resizing the marker.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.5),
                  style: type.labelLarge?.copyWith(
                    color: active ? Colors.white : AppPalette.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          _sections[index],
          textAlign: TextAlign.center,
          style: type.bodyMedium?.copyWith(
            fontSize: 14,
            color: active ? AppPalette.emerald : AppPalette.muted,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _needs(
    AsyncValue<List<AidCategory>> categories,
    List<AidCategory> options,
  ) {
    if (categories.isLoading) {
      return const AppStatePanel(
        title: 'Kategoriler yükleniyor',
        loading: true,
      );
    }
    if (categories.hasError || options.isEmpty) {
      return AppStatePanel(
        title: categories.hasError
            ? 'Yardım kategorileri yüklenemedi.'
            : 'Kullanılabilir yardım kategorisi yok.',
        icon: categories.hasError
            ? Icons.cloud_off_outlined
            : Icons.inbox_outlined,
        tone: categories.hasError
            ? AppStatusTone.critical
            : AppStatusTone.neutral,
        action: OutlinedButton.icon(
          onPressed: () => ref.invalidate(aidCategoriesProvider),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Kategorileri Yenile'),
        ),
      );
    }
    final selected = options
        .where((option) => _quantities.containsKey(option.code))
        .toList();
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppPalette.mint,
          borderRadius: BorderRadius.circular(AppRadius.field),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pickCategories(options),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: AppSpace.sm,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      size: 24,
                      color: AppPalette.emerald,
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Text(
                        'İhtiyaç Ekle',
                        style: type.titleMedium?.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.emerald,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppPalette.emerald,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (selected.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Text(
              'Talebi başlatmak için en az bir ihtiyaç ekleyin.',
              style: TextStyle(color: AppPalette.muted),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Text(
              'Eklenen kalemler · ${selected.length}',
              style: type.titleSmall?.copyWith(
                color: AppPalette.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        for (final option in selected)
          Padding(
            key: ValueKey(option.code),
            padding: const EdgeInsets.only(bottom: AppSpace.md),
            child: _aidCard(option),
          ),
      ],
    );
  }

  Widget _aidCard(AidCategory option) => Card(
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
            final value = _quantities[option.code]!;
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
              validator: _positiveInteger,
              onChanged: (value) =>
                  setState(() => _quantities[option.code] = value),
            );
            final remove = SizedBox.square(
              dimension: removeSize,
              child: IconButton(
                tooltip: '${option.name} kalemini kaldır',
                color: AppPalette.muted,
                icon: const Icon(Icons.close_rounded),
                onPressed: () =>
                    setState(() => _quantities.remove(option.code)),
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

  Widget _location() {
    final location = _confirmedLocation;
    final point = location?.point ?? _pointAwaitingAddress;
    if (point != null) {
      final address = location?.address;
      return _panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppIconTile(
                  Icons.check_rounded,
                  background: AppPalette.emerald,
                  foreground: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Teslimat noktası onaylandı',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppPalette.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (address != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppPalette.canvas,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  address,
                  style: const TextStyle(color: AppPalette.ink, height: 1.4),
                ),
              )
            else ...[
              const Text(
                'Bu noktanın adresi bulunamadı. Yalnızca onayladığınız noktaya ait adresi veya teslimat tarifini yazın.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: ObjectKey(point),
                initialValue: _pointAddressDrafts[point],
                decoration: const InputDecoration(
                  labelText: 'Onaylanan Noktanın Adresi veya Tarifi',
                ),
                maxLines: null,
                onChanged: (value) {
                  _pointAddressDrafts[point] = value;
                },
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Bu noktaya ait adresi veya teslimat tarifini girin.'
                    : null,
              ),
            ],
            _additionalDirections(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _locating
                      ? null
                      : () {
                          Navigator.of(context, rootNavigator: true).push<void>(
                            MaterialPageRoute(
                              builder: (context) => DeliveryMapScreen(
                                initialPoint: point,
                                readOnly: true,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Haritada Gör'),
                ),
                TextButton(
                  onPressed: _changeLocation,
                  child: const Text('Konumu Değiştir'),
                ),
              ],
            ),
            TextButton(
              onPressed: () => _changeLocation(editAddress: true),
              child: const Text('Adresi Düzenle ve Yeniden Doğrula'),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _choice(
          title: 'Adresi Gir',
          subtitle: 'Adres bilgilerini yazın ve haritada doğrulayın',
          icon: Icons.edit_location_alt_outlined,
          onTap: _locating
              ? null
              : () => setState(() => _editingAddress = !_editingAddress),
        ),
        if (_editingAddress) ...[
          _panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _input('İl', _province, enabled: !_locating),
                _input('İlçe', _district, enabled: !_locating),
                _input('Mahalle / Köy', _neighborhood, enabled: !_locating),
                _input('Cadde / Sokak / Mevki', _street, enabled: !_locating),
                _input(
                  'Bina / Kapı No (isteğe bağlı)',
                  _door,
                  enabled: !_locating,
                ),
                _input(
                  'Ek adres tarifi (isteğe bağlı)',
                  _landmark,
                  enabled: !_locating,
                  multiline: true,
                ),
                const Text(
                  'Arama için il ve en az bir yer bilgisi yeterli. Arama, yer bilgilerini cihazın adres servisine iletir.',
                  style: TextStyle(color: AppPalette.muted, height: 1.45),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: _locating
                      ? null
                      : () => _chooseLocation(_LocationSource.addressSearch),
                  icon: const Icon(Icons.search),
                  label: const Text('Adresi Ara'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _choice(
          title: 'Haritadan Seç',
          subtitle: _addressLookupFailed
              ? 'Girdiğiniz adresin teslimat noktasını işaretleyin'
              : 'Teslimat noktasına bir işaret bırakın',
          icon: Icons.map_outlined,
          onTap: _locating ? null : () => _chooseLocation(_LocationSource.map),
        ),
        _choice(
          title: 'Bulunduğum Konumu Kullan',
          subtitle: 'Yalnızca teslimat noktasındaysanız kullanın',
          icon: Icons.my_location,
          onTap: _locating
              ? null
              : () => _chooseLocation(_LocationSource.device),
        ),
        if (_locating)
          Semantics(liveRegion: true, child: const Text('Konum hazırlanıyor…')),
        if (_locationError case final message?) _message(message),
      ],
    );
  }

  Widget _additionalDirections() {
    final directions = _value(_landmark);
    if (directions == null) return const SizedBox.shrink();
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _includeAddressDetails,
      title: const Text('Ek adres bilgileri bu noktaya ait'),
      subtitle: Text('Ek adres tarifi: $directions'),
      onChanged: (value) =>
          setState(() => _includeAddressDetails = value ?? false),
    );
  }

  Widget _details(bool submitting) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Öncelik ve kapsam', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpace.md),
      Text('Kişi Sayısı', style: _fieldLabel),
      const SizedBox(height: AppSpace.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: QuantitySelector(
          accessibilityLabel: 'Kişi sayısını',
          fieldKey: const ValueKey('Kişi Sayısı'),
          initialValue: _people.text,
          validator: _positiveInteger,
          onChanged: (value) => _people.text = value,
          enabled: !submitting,
        ),
      ),
      const SizedBox(height: AppSpace.lg),
      Text('Aciliyet', style: _fieldLabel),
      const SizedBox(height: AppSpace.sm),
      DropdownButtonFormField<RequestUrgency>(
        initialValue: _urgency,
        isExpanded: true,
        style: _fieldText,
        decoration: const InputDecoration(
          constraints: BoxConstraints(minHeight: 52),
          prefixIcon: Icon(Icons.flag_outlined, color: AppPalette.emerald),
        ),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          color: AppPalette.muted,
        ),
        borderRadius: BorderRadius.circular(AppRadius.field),
        selectedItemBuilder: (context) => [
          for (final urgency in RequestUrgency.values) Text(urgency.label),
        ],
        itemHeight: null,
        items: [
          for (final urgency in RequestUrgency.values)
            DropdownMenuItem(
              value: urgency,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Text(
                  '${urgency.label} · ${_urgencyDescription(urgency)}',
                ),
              ),
            ),
        ],
        onChanged: submitting
            ? null
            : (value) {
                if (value != null) setState(() => _urgency = value);
              },
      ),
      const SizedBox(height: AppSpace.xs),
      Text(
        _urgencyDescription(_urgency),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppPalette.muted),
      ),
      const SizedBox(height: AppSpace.lg),
      const Divider(height: 1),
      const SizedBox(height: AppSpace.lg),
      Text('Ek bilgiler', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpace.md),
      _input(
        'Açıklama (isteğe bağlı)',
        _description,
        enabled: !submitting,
        multiline: true,
        hint: 'Teslimat ekibinin bilmesi gerekenler',
      ),
      _input(
        'Afetzede Adı Soyadı (isteğe bağlı)',
        _contact,
        enabled: !submitting,
      ),
      _input(
        'Afetzede Telefonu (isteğe bağlı)',
        _phone,
        enabled: !submitting,
        keyboard: TextInputType.phone,
        bottomPadding: 0,
      ),
    ],
  );

  String _urgencyDescription(RequestUrgency urgency) => switch (urgency) {
    RequestUrgency.low => 'Planlı teslimat uygun.',
    RequestUrgency.medium => 'Kısa süre içinde destek gerekiyor.',
    RequestUrgency.high => 'Gecikme temel ihtiyaçları etkiler.',
    RequestUrgency.critical => 'Temel ihtiyaçlara derhal erişim gerekiyor.',
  };

  Widget _message(String value) => AppNotice(
    value,
    icon: Icons.error_outline_rounded,
    tone: AppStatusTone.critical,
  );

  Widget _input(
    String label,
    TextEditingController controller, {
    required bool enabled,
    TextInputType? keyboard,
    bool multiline = false,
    String? hint,
    double bottomPadding = 16,
  }) => Padding(
    padding: EdgeInsets.only(bottom: bottomPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: _fieldLabel),
        const SizedBox(height: AppSpace.sm),
        TextFormField(
          key: ValueKey(label),
          controller: controller,
          enabled: enabled,
          style: _fieldText,
          keyboardType: multiline ? TextInputType.multiline : keyboard,
          maxLines: multiline ? null : 1,
          decoration: InputDecoration(
            constraints: const BoxConstraints(minHeight: 52),
            hintText: hint,
            // Keep the accessible field label even when the visual label is above it.
            label: Semantics(label: label, child: const SizedBox.shrink()),
          ),
        ),
      ],
    ),
  );

  TextStyle? get _fieldLabel =>
      Theme.of(context).textTheme.titleSmall?.copyWith(
        color: AppPalette.ink,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      );

  TextStyle? get _fieldText =>
      Theme.of(context).textTheme.bodyLarge?.copyWith(fontSize: 16);

  Widget _panel({required Widget child}) => Card(
    child: Padding(padding: const EdgeInsets.all(AppSpace.lg), child: child),
  );

  Widget _choice({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Material(
        color: AppPalette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.action),
          side: const BorderSide(color: AppPalette.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: 72,
          minVerticalPadding: AppSpace.md,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          leading: AppIconTile(icon),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: onTap == null ? AppPalette.muted : AppPalette.ink,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(
              color: AppPalette.muted,
              fontSize: 14,
              height: 1.35,
            ),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            color: onTap == null ? AppPalette.muted : AppPalette.emerald,
          ),
          onTap: onTap,
          enabled: onTap != null,
        ),
      ),
    );
  }
}

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({required this.options, required this.selected});

  final List<AidCategory> options;
  final Set<String> selected;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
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
