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
      bottomAction: FilledButton(
        onPressed: onBack,
        child: const Text('Talep Detayına Dön'),
      ),
      children: [
        if (data == null)
          const AppStatePanel(
            title: 'Teslimat sonucu bulunamadı.',
            icon: Icons.info_outline_rounded,
            description:
                'Talep detayına dönerek teslimat durumunu kontrol edin.',
          )
        else ...[
          const _DeliverySuccess(),
          _ResultSection(
            title: 'Teslimat Özeti',
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _ResultField('Talep numarası', '#${data.requestId}'),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: _ResultField(
                      'Teslimat numarası',
                      '#${data.deliveryId}',
                    ),
                  ),
                ],
              ),
            ],
          ),
          _BlockchainRecord(data),
        ],
      ],
    );
  }
}

class _DeliverySuccess extends StatelessWidget {
  const _DeliverySuccess();

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Column(
        spacing: AppSpace.sm,
        children: [
          const CircleAvatar(
            radius: 38,
            backgroundColor: AppPalette.emerald,
            foregroundColor: Colors.white,
            child: Icon(Icons.check_rounded, size: 44),
          ),
          const SizedBox(height: AppSpace.xs),
          Semantics(
            header: true,
            child: Text(
              'Teslimat Tamamlandı',
              style: type.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          Text(
            'Yardım paketi başarıyla doğrulandı.',
            style: type.bodyMedium?.copyWith(color: AppPalette.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _BlockchainRecord extends StatelessWidget {
  const _BlockchainRecord(this.receipt);

  final DeliveryConfirmationReceipt receipt;
  static const _blockHashLabel = 'Blok Hash Değeri';
  static const _transactionHashLabel = 'Ethereum İşlem Kimliği (Tx Hash)';

  @override
  Widget build(BuildContext context) {
    final txHash = receipt.ethereumTransactionHash;
    final status =
        receipt.anchoring == DeliveryAnchoringStatus.anchored &&
            (txHash == null || txHash.trim().isEmpty)
        ? DeliveryAnchoringStatus.unavailable
        : receipt.anchoring;
    final (label, message, icon, tone) = switch (status) {
      DeliveryAnchoringStatus.anchored => (
        'Kaydedildi',
        'Ethereum çapası kaydedildi.',
        Icons.link_rounded,
        AppStatusTone.positive,
      ),
      DeliveryAnchoringStatus.failed => (
        'Başarısız',
        'Ethereum çapası kaydedilemedi. Yerel teslimat kaydı korunuyor.',
        Icons.info_outline_rounded,
        AppStatusTone.warning,
      ),
      DeliveryAnchoringStatus.disabled => (
        'Kapalı',
        'Ethereum çapalama etkin değil.',
        Icons.info_outline_rounded,
        AppStatusTone.neutral,
      ),
      DeliveryAnchoringStatus.unavailable => (
        'Bilgi yok',
        'Ethereum çapalama bilgisi bulunamadı.',
        Icons.info_outline_rounded,
        AppStatusTone.neutral,
      ),
    };
    return _ResultSection(
      title: 'Blockchain Kaydı',
      children: [
        AppNotice(message, icon: icon, tone: tone),
        _ResultField(
          _blockHashLabel,
          receipt.blockHash,
          shorten: true,
          copyLabel: 'Blok hash değerini kopyala',
        ),
        _ResultField(
          _transactionHashLabel,
          txHash,
          shorten: true,
          copyLabel: 'Ethereum işlem kimliğini kopyala',
        ),
        const Divider(height: 1),
        ExpansionTile(
          key: const PageStorageKey('delivery-technical-details'),
          tilePadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: const Text('Teknik detayları görüntüle'),
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpace.md,
              children: [
                _ResultField(_blockHashLabel, receipt.blockHash),
                _ResultField(
                  'Yerel blok numarası',
                  receipt.localBlockNumber?.toString(),
                ),
                _ResultField(_transactionHashLabel, txHash),
                _ResultField('Çapalama durumu', label),
              ],
            ),
          ],
        ),
      ],
    );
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
  const _ResultField(
    this.label,
    this.value, {
    this.copyLabel,
    this.shorten = false,
  });

  final String label;
  final String? value;
  final String? copyLabel;
  final bool shorten;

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
    final display = switch (text) {
      _ when !available => 'Belirtilmedi',
      final hash? when shorten && hash.length > 19 =>
        '${hash.substring(0, 10)}…${hash.substring(hash.length - 8)}',
      final present? => present,
      _ => 'Belirtilmedi',
    };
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
            Expanded(child: Text(display)),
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
