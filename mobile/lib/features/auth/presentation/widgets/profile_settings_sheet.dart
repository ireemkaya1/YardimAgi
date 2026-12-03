import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_surfaces.dart';
import '../../domain/auth_user.dart';
import '../auth_controller.dart';

enum ProfileOption {
  account('Hesap Bilgileri', Icons.person_outline_rounded),
  notifications('Bildirim Ayarları', Icons.notifications_none_rounded),
  language('Dil', Icons.translate_rounded),
  about('Hakkında', Icons.info_outline_rounded),
  support('Yardım ve Destek', Icons.help_outline_rounded);

  const ProfileOption(this.title, this.icon);

  final String title;
  final IconData icon;
}

const profileLanguage = 'Türkçe';

class ProfileSettingsSheet extends ConsumerWidget {
  const ProfileSettingsSheet({super.key, required this.option});

  final ProfileOption option;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionUser = authControllerProvider.select((state) => state.user);
    final user = ref.watch(sessionUser);
    final route = ModalRoute.of(context);
    ref.listen(sessionUser, (_, next) {
      if (next != null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && route?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      });
    });
    if (user == null) return const SizedBox.shrink();

    final type = Theme.of(context).textTheme;
    final title = option == ProfileOption.language
        ? 'Uygulama Dili'
        : option.title;
    return SafeArea(
      top: false,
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
            Semantics(header: true, child: Text(title, style: type.titleLarge)),
            const SizedBox(height: AppSpace.md),
            switch (option) {
              ProfileOption.account => _AccountPanel(user: user),
              ProfileOption.notifications => _NotificationsPanel(
                role: user.role,
              ),
              ProfileOption.language => const _LanguagePanel(),
              ProfileOption.about => const _AboutPanel(),
              ProfileOption.support => _HelpPanel(role: user.role),
            },
            const SizedBox(height: AppSpace.xl),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kapat'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountPanel extends StatelessWidget {
  const _AccountPanel({required this.user});

  final AuthUser user;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final center = user.center?.trim();
    final fields = [
      (Icons.person_outline_rounded, 'Ad Soyad', user.name),
      (Icons.mail_outline_rounded, 'E-posta', user.email),
      (Icons.verified_user_outlined, 'Rol', user.role.label),
      if (center != null && center.isNotEmpty)
        (Icons.account_balance_outlined, 'Bağlı Merkez', center),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (icon, label, value)) in fields.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: AppPalette.muted),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: type.bodySmall?.copyWith(color: AppPalette.muted),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(value, style: type.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _NotificationsPanel extends StatelessWidget {
  const _NotificationsPanel({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppNotice(
        'Uygulama içi bildirim hizmeti şu anda etkin değil.',
        icon: Icons.info_outline_rounded,
      ),
      const SizedBox(height: AppSpace.sm),
      for (final label in [
        if (role == UserRole.attendant) 'Talep durumu bildirimleri',
        if (role == UserRole.volunteer) 'Görev bildirimleri',
        'Teslimat bildirimleri',
      ])
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: false,
          onChanged: null,
        ),
    ],
  );
}

class _LanguagePanel extends StatelessWidget {
  const _LanguagePanel();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Uygulama şu anda Türkçe dil desteği sunmaktadır.',
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: AppPalette.muted),
      ),
      const SizedBox(height: AppSpace.sm),
      Semantics(
        selected: true,
        child: const ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(profileLanguage),
          trailing: Icon(Icons.check_rounded, color: AppPalette.emerald),
        ),
      ),
      const Divider(height: 1),
      const ListTile(
        enabled: false,
        contentPadding: EdgeInsets.zero,
        title: Text('English'),
        subtitle: Text('Kullanılamıyor'),
      ),
    ],
  );
}

class _AboutPanel extends StatefulWidget {
  const _AboutPanel();

  @override
  State<_AboutPanel> createState() => _AboutPanelState();
}

class _AboutPanelState extends State<_AboutPanel> {
  late final _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppBrand(),
        const SizedBox(height: AppSpace.sm),
        Text(
          'Afet ve Yardım Koordinasyon Platformu',
          style: type.titleSmall?.copyWith(color: AppPalette.emerald),
        ),
        const SizedBox(height: AppSpace.md),
        Text(
          'YardımAğı, afet bölgelerindeki ihtiyaçların belirlenmesi, yardım taleplerinin oluşturulması ve saha görevlileri ile gönüllüler arasındaki koordinasyonun sağlanması amacıyla geliştirilmiştir.',
          style: type.bodyMedium,
        ),
        const SizedBox(height: AppSpace.lg),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppPalette.canvas,
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.field)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Manisa Celal Bayar Üniversitesi', style: type.titleSmall),
                const SizedBox(height: AppSpace.xs),
                Text('Yazılım Mühendisliği', style: type.bodyMedium),
                Text(
                  'Profesyonel Yazılım Mühendisliği Uygulamaları Projesi',
                  style: type.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        FutureBuilder<PackageInfo>(
          future: _packageInfo,
          builder: (context, snapshot) {
            final version = snapshot.data?.version.trim();
            if (version == null || version.isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: AppSpace.md),
              child: Text(
                'Sürüm $version',
                style: type.bodySmall?.copyWith(color: AppPalette.muted),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _HelpPanel extends StatelessWidget {
  const _HelpPanel({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final questions = [
      if (role == UserRole.attendant) ..._attendantQuestions,
      if (role == UserRole.volunteer) ..._volunteerQuestions,
      (
        'Hesap bilgilerimi nasıl güncellerim?',
        'Hesap bilgilerinizin güncellenmesi için sistem yöneticinize başvurabilirsiniz.',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Sıkça Sorulan Sorular', style: type.titleMedium),
        ),
        const SizedBox(height: AppSpace.sm),
        for (final (index, (question, answer)) in questions.indexed) ...[
          if (index > 0) const Divider(height: 1),
          ExpansionTile(
            key: ValueKey(question),
            title: Text(question),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: AppSpace.md),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            shape: const Border(),
            collapsedShape: const Border(),
            children: [Text(answer, style: type.bodyMedium)],
          ),
        ],
      ],
    );
  }
}

const _attendantQuestions = [
  (
    'Nasıl yardım talebi oluşturabilirim?',
    'Yeni Talep sekmesinden ihtiyaçları, teslimat konumunu ve talep detaylarını girerek yardım talebi oluşturabilirsiniz.',
  ),
  (
    'Taleplerimin durumunu nasıl takip ederim?',
    'Talepler ekranındaki Benim Taleplerim sekmesinden oluşturduğunuz kayıtları inceleyebilirsiniz.',
  ),
  (
    'Teslimat konumu nasıl belirlenir?',
    'Adres araması, haritadan nokta seçimi veya mevcut konumunuzu kullanarak teslimat noktasını belirleyebilirsiniz.',
  ),
];

const _volunteerQuestions = [
  (
    'Uygun görevleri nereden görebilirim?',
    'Görevler ekranındaki Uygun Görevler sekmesinde listelenen görevleri inceleyebilirsiniz.',
  ),
  (
    'Bana atanan görevleri nereden takip ederim?',
    'Görevler ekranındaki Görevlerim sekmesinden size atanmış görevleri inceleyebilirsiniz.',
  ),
];
