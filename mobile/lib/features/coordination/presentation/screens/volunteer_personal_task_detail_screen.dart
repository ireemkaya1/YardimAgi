import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/volunteer_task.dart';
import '../../data/work_repository.dart';
import '../nearby_tasks_controller.dart';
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
  });

  final int deliveryId;
  final VoidCallback onBack;
  final VoidCallback onLeft;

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
    if (_confirming || ref.read(volunteerLeaveProvider).busy) return;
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
    final issue = leave.deliveryId == widget.deliveryId ? leave.issue : null;
    final canLeave =
        !_checkingOnOpen &&
        !active.isLoading &&
        !active.hasError &&
        activeTask?.status?.canVolunteerLeave == true &&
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
      canPop: !working,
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
            onPressed: working ? null : widget.onBack,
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
        bottomNavigationBar: canLeave || working || _confirming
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
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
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
