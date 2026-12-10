import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../nearby_tasks_controller.dart';
import '../pickup_qr_controller.dart';
import '../volunteer_leave_controller.dart';
import '../widgets/volunteer_personal_task_details.dart';
import '../widgets/volunteer_task_details.dart';
import '../work_providers.dart';

class VolunteerPersonalTaskDetailScreen extends ConsumerStatefulWidget {
  const VolunteerPersonalTaskDetailScreen({
    super.key,
    required this.deliveryId,
    required this.onBack,
    required this.onLeft,
    required this.onPickup,
    required this.onDropoff,
  });

  final int deliveryId;
  final VoidCallback onBack;
  final VoidCallback onLeft;
  final VoidCallback onPickup;
  final VoidCallback onDropoff;

  @override
  ConsumerState<VolunteerPersonalTaskDetailScreen> createState() =>
      _VolunteerPersonalTaskDetailScreenState();
}

class _VolunteerPersonalTaskDetailScreenState
    extends ConsumerState<VolunteerPersonalTaskDetailScreen> {
  final _activeProvider = volunteerTasksProvider(VolunteerTaskFeed.active);
  final _historyProvider = volunteerTasksProvider(VolunteerTaskFeed.history);
  var _checkingOnOpen = true;
  var _confirming = false;
  var _openingQr = false;

  void _openQr(VoidCallback open) {
    if (_openingQr ||
        _confirming ||
        ref.read(volunteerLeaveProvider).busy ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _openingQr = true;
    try {
      open();
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openingQr = false);
    }
  }

  Future<void> _createDropoffQr() async {
    if (_openingQr || ModalRoute.of(context)?.isCurrent != true) return;
    final created = await ref
        .read(pickupQrProvider.notifier)
        .reissue(widget.deliveryId);
    if (created && mounted) _openQr(widget.onDropoff);
  }

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (!mounted) return;
      if (!ref.read(_activeProvider).isLoading) ref.invalidate(_activeProvider);
      ref.invalidate(_historyProvider);
      setState(() => _checkingOnOpen = false);
    });
  }

  Future<void> _refresh({required bool history, required bool centers}) async {
    final leave = ref.read(volunteerLeaveProvider);
    if (leave.busy) return;
    if (leave.needsVerification) {
      await ref.read(volunteerLeaveProvider.notifier).retryVerification();
      return;
    }
    await Future.wait<void>([
      ref
          .refresh(_activeProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      if (history)
        ref
            .refresh(_historyProvider.future)
            .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      if (centers)
        ref
            .refresh(volunteerCentersProvider.future)
            .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    ]);
  }

  Future<void> _confirmLeave() async {
    if (_confirming ||
        _openingQr ||
        ref.read(volunteerLeaveProvider).busy ||
        ref.read(pickupQrProvider).busy) {
      return;
    }
    setState(() => _confirming = true);
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _LeaveTaskDialog(),
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (reason == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(volunteerLeaveProvider.notifier)
        .leave(widget.deliveryId, reason);
    if (!messenger.mounted) return;
    if (result == VolunteerLeaveResult.sessionExpired) {
      messenger.showSnackBar(
        SnackBar(content: Text(VolunteerLeaveIssue.session.message)),
      );
      return;
    }
    if (!mounted) return;
    if (result == VolunteerLeaveResult.left) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Görev başarıyla bırakıldı.')),
      );
      widget.onLeft();
    } else {
      final leave = ref.read(volunteerLeaveProvider);
      if (leave.deliveryId == widget.deliveryId && leave.issue != null) {
        messenger.showSnackBar(SnackBar(content: Text(leave.issue!.message)));
      }
    }
  }

  VolunteerTask? _findDelivery(List<VolunteerTask>? tasks) =>
      tasks?.where((task) => task.deliveryId == widget.deliveryId).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(_activeProvider);
    final activeTask = _findDelivery(active.value);
    final useHistory = !active.isLoading && activeTask == null;
    final history = useHistory ? ref.watch(_historyProvider) : null;
    final task = activeTask ?? _findDelivery(history?.value);
    final leave = ref.watch(volunteerLeaveProvider);
    final qr = ref.watch(pickupQrProvider);
    final checkPickup =
        qr.deliveryId == widget.deliveryId && qr.needsStatusCheck;
    final fresh = !_checkingOnOpen && !active.isLoading && !active.hasError;
    final canScan =
        fresh && activeTask?.status == VolunteerDeliveryStatus.preparing;
    final inTransit =
        fresh && activeTask?.status == VolunteerDeliveryStatus.inTransit;
    final hasDropoff =
        ref.watch(dropoffQrTokenProvider(widget.deliveryId)) != null;
    final canCreateDropoff = inTransit && !hasDropoff && !checkPickup;
    final creatingDropoff = qr.deliveryId == widget.deliveryId && qr.reissuing;
    final reissueIssue = qr.deliveryId == widget.deliveryId
        ? qr.reissueIssue
        : null;
    final issue = leave.deliveryId == widget.deliveryId ? leave.issue : null;
    final canLeave =
        fresh &&
        activeTask?.status?.canVolunteerLeave == true &&
        !checkPickup &&
        !qr.busy &&
        !leave.busy &&
        !leave.needsVerification &&
        !_confirming &&
        issue != VolunteerLeaveIssue.forbidden &&
        issue != VolunteerLeaveIssue.session;
    final working = leave.busy && leave.deliveryId == widget.deliveryId;
    final centerId = task?.centerId;
    final centers = centerId == null
        ? null
        : ref.watch(volunteerCentersProvider);
    final nearby = centerId == null
        ? null
        : ref.watch(nearbyCenterDistancesProvider)?.asData?.value[centerId];
    final type = Theme.of(context).textTheme;
    return PopScope(
      canPop: !working && !creatingDropoff,
      child: Scaffold(
        backgroundColor: AppPalette.surface,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: AppPalette.emerald,
          systemOverlayStyle: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
          ),
          leading: IconButton(
            tooltip: 'Geri',
            onPressed: working || creatingDropoff ? null : widget.onBack,
            icon: const BackButtonIcon(),
          ),
          title: const Text('Görev Detayı'),
          titleTextStyle: type.titleLarge?.copyWith(color: AppPalette.emerald),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: AppContent(
            child: RefreshIndicator(
              semanticsLabel: 'Görev detayını yenile',
              onRefresh: () =>
                  _refresh(history: useHistory, centers: centerId != null),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.xl,
                ),
                children: [
                  if (canCreateDropoff && !qr.busy) ...[
                    AppNotice(
                      reissueIssue?.message ?? dropoffQrUnavailable,
                      icon: Icons.qr_code_2_rounded,
                      tone: AppStatusTone.warning,
                    ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  if (issue != null) ...[
                    AppNotice(
                      issue.message,
                      icon: Icons.info_outline_rounded,
                      tone: AppStatusTone.warning,
                    ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  if (leave.needsVerification && !leave.busy) ...[
                    OutlinedButton(
                      onPressed: () =>
                          _refresh(history: useHistory, centers: false),
                      child: const Text('Görev durumunu tekrar kontrol et'),
                    ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  if (task != null &&
                      !leave.needsVerification &&
                      !active.isLoading &&
                      (active.hasError || history?.hasError == true)) ...[
                    const AppNotice(
                      'Güncel görev bilgisi yüklenemedi.',
                      icon: Icons.cloud_off_outlined,
                      tone: AppStatusTone.warning,
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          _refresh(history: useHistory, centers: false),
                      child: const Text('Tekrar Dene'),
                    ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  if (task != null)
                    VolunteerPersonalTaskDetails(
                      task: task,
                      location: VolunteerTaskLocation(
                        task: task,
                        center: centers?.value?[centerId],
                        volunteerDistanceKm: nearby,
                        centerLoading: centers?.isLoading ?? false,
                        centerUnavailable: centers?.hasError ?? false,
                        onRetryCenter: () =>
                            ref.invalidate(volunteerCentersProvider),
                      ),
                    )
                  else if (active.isLoading ||
                      history?.isLoading == true ||
                      _checkingOnOpen)
                    const AppStatePanel(
                      title: 'Görev yükleniyor…',
                      loading: true,
                    )
                  else if (active.hasError || history?.hasError == true)
                    AppStatePanel(
                      title: 'Görev yüklenemedi.',
                      icon: Icons.cloud_off_outlined,
                      action: OutlinedButton(
                        onPressed: () =>
                            _refresh(history: useHistory, centers: false),
                        child: const Text('Tekrar Dene'),
                      ),
                    )
                  else
                    const AppStatePanel(
                      title: 'Bu teslimat görevleriniz arasında bulunamadı.',
                      icon: Icons.search_off_rounded,
                    ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar:
            canLeave ||
                working ||
                _confirming ||
                canScan ||
                checkPickup ||
                hasDropoff ||
                canCreateDropoff ||
                creatingDropoff
            ? SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.sm,
                  AppSpace.lg,
                  AppSpace.md,
                ),
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSpace.contentWidth,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpace.sm,
                      children: [
                        if (canCreateDropoff || creatingDropoff)
                          FilledButton.icon(
                            onPressed: qr.busy || leave.busy
                                ? null
                                : _createDropoffQr,
                            icon: creatingDropoff
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.qr_code_2_rounded),
                            label: Text(
                              creatingDropoff
                                  ? 'QR kodu oluşturuluyor…'
                                  : 'Yeni QR Kodu Oluştur',
                            ),
                          ),
                        if (canScan || checkPickup || hasDropoff)
                          FilledButton.icon(
                            onPressed: working || _confirming || qr.busy
                                ? null
                                : () => _openQr(
                                    hasDropoff
                                        ? widget.onDropoff
                                        : widget.onPickup,
                                  ),
                            icon: Icon(
                              hasDropoff
                                  ? Icons.qr_code_2_rounded
                                  : Icons.qr_code_scanner_rounded,
                            ),
                            label: Text(
                              hasDropoff
                                  ? 'Teslimat QR Kodunu Göster'
                                  : checkPickup
                                  ? 'Teslimat Durumunu Kontrol Et'
                                  : 'Paket QR Kodunu Okut',
                            ),
                          ),
                        if (canLeave || working || _confirming)
                          OutlinedButton.icon(
                            style: _leaveButtonStyle(),
                            onPressed: canLeave ? _confirmLeave : null,
                            icon: working
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.exit_to_app_rounded),
                            label: Text(
                              working
                                  ? 'Görev durumu güncelleniyor…'
                                  : 'Görevi Bırak',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

ButtonStyle _leaveButtonStyle() => OutlinedButton.styleFrom(
  foregroundColor: AppPalette.error,
  side: const BorderSide(color: AppPalette.error),
);

class _LeaveTaskDialog extends StatefulWidget {
  const _LeaveTaskDialog();

  @override
  State<_LeaveTaskDialog> createState() => _LeaveTaskDialogState();
}

class _LeaveTaskDialogState extends State<_LeaveTaskDialog> {
  final _form = GlobalKey<FormState>();
  var _reason = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Görevi Bırak'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          const Text('Bu görevi bırakmak istediğinize emin misiniz?'),
          TextFormField(
            decoration: const InputDecoration(
              labelText: 'Görevi bırakma nedeni',
              alignLabelWithHint: true,
            ),
            minLines: 2,
            maxLines: 4,
            validator: validateVolunteerLeaveReason,
            onSaved: (value) => _reason = value!.trim(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      OutlinedButton(
        style: _leaveButtonStyle(),
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          _form.currentState!.save();
          Navigator.pop(context, _reason);
        },
        child: const Text('Görevi Bırak'),
      ),
    ],
  );
}
