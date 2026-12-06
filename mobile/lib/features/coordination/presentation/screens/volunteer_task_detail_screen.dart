import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../nearby_tasks_controller.dart';
import '../volunteer_claim_controller.dart';
import '../widgets/volunteer_task_details.dart';
import '../work_providers.dart';

class VolunteerTaskDetailScreen extends ConsumerStatefulWidget {
  const VolunteerTaskDetailScreen({
    super.key,
    required this.requestId,
    required this.onClaimed,
    required this.onBack,
  });

  final int requestId;
  final VoidCallback onClaimed;
  final VoidCallback onBack;

  @override
  ConsumerState<VolunteerTaskDetailScreen> createState() =>
      _VolunteerTaskDetailScreenState();
}

class _VolunteerTaskDetailScreenState
    extends ConsumerState<VolunteerTaskDetailScreen> {
  final _availableProvider = volunteerTasksProvider(
    VolunteerTaskFeed.available,
  );
  final _activeProvider = volunteerTasksProvider(VolunteerTaskFeed.active);
  var _checkingOnOpen = true;
  var _confirming = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (!mounted) return;
      if (!ref.read(_availableProvider).isLoading) {
        ref.invalidate(_availableProvider);
      }
      if (!ref.read(_activeProvider).isLoading) ref.invalidate(_activeProvider);
      setState(() => _checkingOnOpen = false);
    });
  }

  Future<void> _confirm() async {
    if (_confirming || ref.read(volunteerClaimProvider).busy) return;
    setState(() => _confirming = true);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Görevi Üstlen'),
        content: const Text(
          'Bu görevi üstlenmek istediğinizden emin misiniz? Yardım paketini '
          'belirtilen merkezden alarak teslimat noktasına ulaştırmanız gerekecektir.',
        ),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Görevi Üstlen'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (accepted == true) {
      await _finishClaim(
        ref.read(volunteerClaimProvider.notifier).claim(widget.requestId),
      );
    }
  }

  Future<void> _verify() => _finishClaim(
    ref.read(volunteerClaimProvider.notifier).retryVerification(),
  );

  Future<void> _finishClaim(Future<VolunteerClaimResult?> pending) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await pending;
    if (!messenger.mounted || result == null) return;
    if (result.sessionExpired) {
      messenger.showSnackBar(
        SnackBar(content: Text(VolunteerClaimIssue.session.message)),
      );
      return;
    }
    if (!mounted || result.deliveryId == null) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Görev başarıyla üstlenildi.')),
    );
    widget.onClaimed();
  }

  Future<void> _refresh({required bool hasCenter}) async {
    final claim = ref.read(volunteerClaimProvider);
    if (claim.busy) return;
    if (claim.needsVerification) return _verify();
    await Future.wait<void>([
      ref
          .refresh(_availableProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      ref
          .refresh(_activeProvider.future)
          .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      if (hasCenter)
        ref
            .refresh(volunteerCentersProvider.future)
            .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final available = ref.watch(_availableProvider);
    final active = ref.watch(_activeProvider);
    final claim = ref.watch(volunteerClaimProvider);
    final task = available.value
        ?.where((task) => task.requestId == widget.requestId)
        .firstOrNull;
    final centerId = task?.centerId;
    final centers = centerId == null
        ? null
        : ref.watch(volunteerCentersProvider);
    final volunteerCenterDistance = centerId == null
        ? null
        : ref.watch(nearbyCenterDistancesProvider)?.asData?.value[centerId];
    final activeTasks = currentVolunteerTasks(active);
    final hasActive =
        activeTasks?.any((task) => task.status?.isActive == true) ?? false;
    final claimIssue =
        claim.requestId == widget.requestId || claim.needsVerification
        ? claim.issue
        : null;
    final notice = _claimNotice(claim, claimIssue, active, hasActive);
    final canClaim =
        !_checkingOnOpen &&
        task != null &&
        !available.hasError &&
        !available.isLoading &&
        activeTasks != null &&
        !hasActive &&
        !claim.busy &&
        !claim.needsVerification &&
        !_confirming &&
        claimIssue != VolunteerClaimIssue.forbidden &&
        claimIssue != VolunteerClaimIssue.session;
    final theme = Theme.of(context);

    return PopScope(
      canPop: !claim.busy,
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
            onPressed: claim.busy ? null : widget.onBack,
            icon: const BackButtonIcon(),
          ),
          title: const Text('Görev Detayı'),
          titleTextStyle: theme.textTheme.titleLarge?.copyWith(
            color: AppPalette.emerald,
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: AppContent(
            child: RefreshIndicator(
              semanticsLabel: 'Görev detayını yenile',
              onRefresh: () => _refresh(hasCenter: centerId != null),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.xl,
                ),
                children: [
                  if (task != null && !available.hasError)
                    VolunteerTaskDetails(
                      task: task,
                      center: centers?.value?[centerId],
                      volunteerDistanceKm: volunteerCenterDistance,
                      centerLoading: centers?.isLoading ?? false,
                      centerUnavailable: centers?.hasError ?? false,
                      onRetryCenter: () =>
                          ref.invalidate(volunteerCentersProvider),
                      claimNotice: notice,
                    )
                  else ...[
                    if (notice != null) ...[
                      notice,
                      const SizedBox(height: AppSpace.md),
                    ],
                    _taskState(available),
                  ],
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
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
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: canClaim ? _confirm : null,
                  child: claim.busy
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Flexible(
                              child: Text(
                                claim.needsVerification
                                    ? 'Görev durumu kontrol ediliyor…'
                                    : 'Görev üstleniliyor…',
                              ),
                            ),
                          ],
                        )
                      : const Text('Görevi Üstlen'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _claimNotice(
    VolunteerClaimState claim,
    VolunteerClaimIssue? issue,
    AsyncValue<List<VolunteerTask>> active,
    bool hasActive,
  ) {
    final notices = [
      if (issue != null && (issue != VolunteerClaimIssue.active || !hasActive))
        AppNotice(
          issue.message,
          icon: Icons.info_outline_rounded,
          tone: AppStatusTone.warning,
        ),
      if (claim.needsVerification && !claim.busy)
        _retryNotice(
          'Güncel görev durumu doğrulanamadı.',
          'Görev durumunu yeniden kontrol et',
          _verify,
        ),
      if (hasActive)
        const AppNotice(
          activeVolunteerTaskMessage,
          icon: Icons.info_outline_rounded,
          tone: AppStatusTone.info,
        )
      else if (active.hasError && !claim.needsVerification)
        _retryNotice(
          'Aktif görev bilgisi yüklenemedi.',
          'Aktif görevleri tekrar yükle',
          () => ref.invalidate(_activeProvider),
        )
      else if (active.isLoading && !claim.busy)
        const AppNotice(
          'Aktif görev durumu kontrol ediliyor…',
          icon: Icons.schedule_rounded,
        ),
    ];
    return notices.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpace.sm,
            children: notices,
          );
  }

  Widget _retryNotice(String message, String retry, VoidCallback onRetry) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppNotice(
            message,
            icon: Icons.cloud_off_outlined,
            tone: AppStatusTone.warning,
          ),
          TextButton(onPressed: onRetry, child: Text(retry)),
        ],
      );

  Widget _taskState(AsyncValue<List<VolunteerTask>> available) {
    if (available.isLoading || _checkingOnOpen) {
      return const AppStatePanel(title: 'Görev yükleniyor…', loading: true);
    }
    if (available.hasError) {
      final error = available.error;
      if (error is DioException && error.response?.statusCode == 403) {
        return const AppStatePanel(
          title: 'Bu görevi görüntüleme yetkiniz yok.',
          icon: Icons.lock_outline_rounded,
        );
      }
      return AppStatePanel(
        title: 'Görev yüklenemedi.',
        icon: Icons.cloud_off_outlined,
        tone: AppStatusTone.critical,
        action: OutlinedButton(
          onPressed: () => ref.invalidate(_availableProvider),
          child: const Text('Tekrar Dene'),
        ),
      );
    }
    return const AppStatePanel(
      title: 'Bu görev artık uygun görevler arasında değil.',
      icon: Icons.search_off_rounded,
    );
  }
}
