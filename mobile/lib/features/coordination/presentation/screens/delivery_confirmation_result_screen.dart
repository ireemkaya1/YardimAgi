import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../data/delivery_confirmation_repository.dart';
import '../widgets/delivery_qr_page.dart';

class DeliveryConfirmationResultScreen extends StatelessWidget {
  const DeliveryConfirmationResultScreen({
    super.key,
    required this.receipt,
    required this.onBack,
  });

  final DeliveryConfirmationReceipt? receipt;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final data = receipt;
    return DeliveryQrPage(
      title: 'Teslimat Sonucu',
      onBack: onBack,
      children: [
        if (data == null)
          const AppStatePanel(
            title: 'Teslimat sonucu bulunamadı.',
            icon: Icons.info_outline_rounded,
            description:
                'Talep detayına dönerek teslimat durumunu kontrol edin.',
          )
        else ...[
          const AppNotice(
            'Teslimat doğrulandı.',
            icon: Icons.check_circle_outline_rounded,
            tone: AppStatusTone.positive,
          ),
          _ResultSection(
            title: 'Teslimat Bilgileri',
            children: [
              _ResultField('Talep numarası', '#${data.requestId}'),
              _ResultField('Teslimat numarası', '#${data.deliveryId}'),
              _ResultField(
                'Yerel blok numarası',
                data.localBlockNumber?.toString(),
              ),
              _ResultField(
                'Blok karması',
                data.blockHash,
                copyLabel: 'Blok karmasını kopyala',
              ),
            ],
          ),
          _ResultSection(
            title: 'Ethereum Çapalama',
            children: [
              _AnchoringNotice(data.anchoring),
              _ResultField(
                'Ethereum işlem karması',
                data.ethereumTransactionHash,
                copyLabel: 'Ethereum işlem karmasını kopyala',
              ),
            ],
          ),
        ],
        OutlinedButton(
          onPressed: onBack,
          child: const Text('Talep Detayına Dön'),
        ),
      ],
    );
  }
}

class _AnchoringNotice extends StatelessWidget {
  const _AnchoringNotice(this.status);

  final DeliveryAnchoringStatus status;

  @override
  Widget build(BuildContext context) {
    final (message, icon, tone) = switch (status) {
      DeliveryAnchoringStatus.anchored => (
        'Ethereum çapası kaydedildi.',
        Icons.link_rounded,
        AppStatusTone.positive,
      ),
      DeliveryAnchoringStatus.failed => (
        'Ethereum çapası kaydedilemedi. Teslimat kaydı geçerlidir.',
        Icons.info_outline_rounded,
        AppStatusTone.warning,
      ),
      DeliveryAnchoringStatus.disabled => (
        'Ethereum çapalama etkin değil.',
        Icons.info_outline_rounded,
        AppStatusTone.neutral,
      ),
      DeliveryAnchoringStatus.unavailable => (
        'Ethereum çapalama bilgisi bulunamadı.',
        Icons.info_outline_rounded,
        AppStatusTone.neutral,
      ),
    };
    return AppNotice(message, icon: icon, tone: tone);
  }
}

class _ResultSection extends StatelessWidget {
  const _ResultSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.md,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ...children,
        ],
      ),
    ),
  );
}

class _ResultField extends StatelessWidget {
  const _ResultField(this.label, this.value, {this.copyLabel});

  final String label;
  final String? value;
  final String? copyLabel;

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    var copied = false;
    try {
      await Clipboard.setData(ClipboardData(text: text));
      copied = true;
    } on PlatformException {
      // Clipboard access may be unavailable on this device.
    }
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            copied ? 'Panoya kopyalandı.' : 'Panoya kopyalanamadı.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = value;
    final available = text != null && text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: AppPalette.muted),
        ),
        Row(
          children: [
            Expanded(child: Text(available ? text : 'Belirtilmedi')),
            if (copyLabel != null && available)
              IconButton(
                tooltip: copyLabel,
                icon: const Icon(Icons.copy_rounded),
                onPressed: () => _copy(context, text),
              ),
          ],
        ),
      ],
    );
  }
}
