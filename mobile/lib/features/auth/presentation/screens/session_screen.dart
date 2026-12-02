import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_controller.dart';

class SessionScreen extends ConsumerWidget {
  const SessionScreen({super.key, this.admin = false});

  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final user = state.user;
    final content = user == null
        ? const Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Oturum doğrulanıyor',
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(user.name, style: Theme.of(context).textTheme.headlineSmall),
              Text(user.email),
              Text('Rol: ${user.role.label}'),
              if (user.center != null) Text('Merkez: ${user.center}'),
              if (admin) ...[
                const SizedBox(height: 16),
                const Text(
                  'Yönetim işlemlerini web panelinden yapabilirsiniz.',
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: state.status == AuthStatus.authenticated
                    ? ref.read(authControllerProvider.notifier).logout
                    : null,
                child: const Text('Çıkış Yap'),
              ),
            ],
          );
    if (!admin && user != null) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('YardımAğı')),
      body: SafeArea(child: content),
    );
  }
}
