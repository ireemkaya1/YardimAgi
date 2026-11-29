import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth_controller.dart';

class SessionScreen extends ConsumerWidget {
  const SessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    final user = state.user;
    return Scaffold(
      appBar: AppBar(title: const Text('YardımAğı')),
      body: SafeArea(
        child: user == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    user.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text('Rol: ${user.role.label} (${user.role.code})'),
                  if (user.center != null) Text('Merkez: ${user.center}'),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: state.status == AuthStatus.authenticated
                        ? ref.read(authControllerProvider.notifier).logout
                        : null,
                    child: const Text('Çıkış Yap'),
                  ),
                ],
              ),
      ),
    );
  }
}
