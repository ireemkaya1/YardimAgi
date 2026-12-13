part of 'delivery_qr_screens.dart';

class DropoffQrScreen extends ConsumerStatefulWidget {
  const DropoffQrScreen({
    super.key,
    required this.deliveryId,
    required this.onBack,
  });

  final int deliveryId;
  final VoidCallback onBack;

  @override
  ConsumerState<DropoffQrScreen> createState() => _DropoffQrScreenState();
}

class _DropoffQrScreenState extends ConsumerState<DropoffQrScreen> {
  static const _checkInterval = Duration(seconds: 10);

  late final AppLifecycleListener _lifecycle;
  late bool _foreground;
  bool _visible = false;
  Timer? _timer;
  CancelToken? _check;
  bool _statusUnavailable = false;
  bool _checkFailed = false;
  VolunteerDeliveryStatus? _terminalStatus;

  @override
  void initState() {
    super.initState();
    final appState = WidgetsBinding.instance.lifecycleState;
    _foreground = appState == null || appState == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        if (_foreground) {
          _scheduleCheck(immediate: true);
        } else {
          _stopChecking();
        }
      },
    );
    ref.listenManual(_qrVolunteer, (_, _) {
      _stopChecking();
      setState(() {
        _statusUnavailable = false;
        _checkFailed = false;
        _terminalStatus = null;
      });
      _scheduleCheck();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) == true;
    if (_visible == visible) return;
    _visible = visible;
    if (_visible) {
      _scheduleCheck();
    } else {
      _stopChecking();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _stopChecking();
    super.dispose();
  }

  bool get _canCheck =>
      mounted &&
      _visible &&
      _foreground &&
      _terminalStatus == null &&
      ref.read(_qrVolunteer) != null;

  void _stopChecking() {
    _timer?.cancel();
    _check?.cancel();
  }

  void _scheduleCheck({bool immediate = false}) {
    _timer?.cancel();
    if (_canCheck && _check == null) {
      _timer = Timer(
        immediate ? Duration.zero : _checkInterval,
        _refreshStatus,
      );
    }
  }

  Future<void> _refreshStatus() async {
    if (!_canCheck || _check != null) return;
    if (ref.read(pickupQrProvider).busy) {
      _scheduleCheck();
      return;
    }
    final auth = ref.read(authRepositoryProvider);
    final session = auth.session;
    if (session == null) return;
    final repository = ref.read(workRepositoryProvider);
    final id = widget.deliveryId;
    final cancellation = CancelToken();
    bool isCurrentCheck() =>
        _canCheck &&
        !cancellation.isCancelled &&
        widget.deliveryId == id &&
        identical(auth.session, session);
    _timer?.cancel();
    setState(() => _check = cancellation);
    try {
      final active = ref.read(_active);
      final tasks = await switch (active) {
        _ when active.isLoading => ref.read(_active.future),
        _ when active.hasError => ref.refresh(_active.future),
        _ => repository.volunteerTasks(
          VolunteerTaskFeed.active,
          cancellation,
          session: session,
        ),
      };
      if (!isCurrentCheck()) return;
      final activeStatus = _deliveryStatus(tasks, id);
      var status = activeStatus;
      if (status == null) {
        setState(() => _statusUnavailable = true);
        final history = await repository.volunteerTasks(
          VolunteerTaskFeed.history,
          cancellation,
          session: session,
        );
        if (!isCurrentCheck()) return;
        status = _deliveryStatus(history, id);
      }
      setState(() {
        _checkFailed = false;
        _statusUnavailable = activeStatus != VolunteerDeliveryStatus.inTransit;
        _terminalStatus = switch (status) {
          VolunteerDeliveryStatus.delivered ||
          VolunteerDeliveryStatus.cancelled => status,
          _ => null,
        };
      });
      if (_terminalStatus != null) {
        ref.read(pickupQrProvider.notifier).clearDropoff(id);
        ref.invalidate(_active);
        ref.invalidate(volunteerTasksProvider(VolunteerTaskFeed.history));
      } else if (activeStatus != _deliveryStatus(active.asData?.value, id) &&
          !active.isLoading &&
          !active.hasError) {
        ref.invalidate(_active);
      }
    } catch (_) {
      if (isCurrentCheck()) {
        setState(() => _checkFailed = true);
      }
    } finally {
      if (mounted) {
        setState(() => _check = null);
        _scheduleCheck(immediate: cancellation.isCancelled);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final deliveryId = widget.deliveryId;
    final terminal = _terminalStatus;
    if (terminal != null) {
      final delivered = terminal == VolunteerDeliveryStatus.delivered;
      return DeliveryQrPage(
        title: 'Teslimat QR Kodu',
        onBack: widget.onBack,
        bottomAction: FilledButton(
          onPressed: widget.onBack,
          child: const Text('Görev Detayına Dön'),
        ),
        children: [
          AppNotice(
            delivered ? 'Teslimat tamamlandı.' : 'Teslimat iptal edildi.',
            icon: delivered
                ? Icons.check_circle_outline
                : Icons.cancel_outlined,
            tone: delivered ? AppStatusTone.positive : AppStatusTone.warning,
          ),
        ],
      );
    }
    final active = ref.watch(_active);
    final token = ref.watch(dropoffQrTokenProvider(deliveryId));
    final qr = ref.watch(pickupQrProvider);
    final current = qr.deliveryId == deliveryId ? qr : const PickupQrState();
    final eligible =
        !_statusUnavailable &&
        !active.isLoading &&
        _deliveryStatus(active.asData?.value, deliveryId) ==
            VolunteerDeliveryStatus.inTransit;
    Future<void> reissue() async {
      if (_check != null || _statusUnavailable) return;
      await ref.read(pickupQrProvider.notifier).reissue(deliveryId);
    }

    final busy = qr.busy || _check != null;
    return PopScope(
      canPop: !current.reissuing,
      child: DeliveryQrPage(
        title: 'Teslimat QR Kodu',
        onBack: current.reissuing ? null : widget.onBack,
        onRefresh: active.isLoading || busy ? null : _refreshStatus,
        bottomAction: eligible || current.reissuing
            ? token == null
                  ? FilledButton(
                      onPressed: busy ? null : reissue,
                      child: Text(
                        current.reissuing
                            ? 'QR kodu oluşturuluyor…'
                            : 'Yeni QR Kodu Oluştur',
                      ),
                    )
                  : OutlinedButton(
                      onPressed: busy ? null : reissue,
                      child: const Text('QR Kodunu Yenile'),
                    )
            : null,
        children: [
          if (_checkFailed)
            const AppNotice(
              'Güncel teslimat durumu kontrol edilemedi.',
              icon: Icons.cloud_off_outlined,
              tone: AppStatusTone.warning,
            ),
          if (current.reissuing)
            const AppStatePanel(
              title: 'Yeni teslimat QR kodu oluşturuluyor…',
              loading: true,
            )
          else if (active.isLoading)
            const AppStatePanel(
              title: 'Görev durumu yükleniyor…',
              loading: true,
            )
          else if (active.hasError)
            _statusError(_refreshStatus)
          else if (_statusUnavailable)
            const AppStatePanel(
              title: 'Bu teslimatın güncel durumu doğrulanamadı.',
              icon: Icons.info_outline_rounded,
            )
          else if (!eligible)
            const AppStatePanel(
              title: 'Bu teslimat için QR kodu kullanılamıyor.',
              description:
                  'Teslimat QR kodu yalnız yolda olan görevlerde gösterilir.',
              icon: Icons.qr_code_2_rounded,
            )
          else if (token == null)
            _MissingDropoffQr(issue: current.reissueIssue)
          else ...[
            const AppNotice(
              'Teslimat noktasına ulaştığınızda bu QR kodunu teslimatı doğrulayacak görevliye gösterin.',
              icon: Icons.info_outline_rounded,
              tone: AppStatusTone.info,
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: QrImageView(
                      data: token,
                      backgroundColor: Colors.white,
                      semanticsLabel: 'Teslimat doğrulama QR kodu',
                      errorStateBuilder: (_, _) => const _MissingDropoffQr(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
