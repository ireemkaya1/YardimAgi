import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yardim_agi/features/auth/presentation/auth_controller.dart';
import 'package:yardim_agi/features/coordination/data/request_creation.dart';
import 'package:yardim_agi/features/coordination/presentation/request_creation_providers.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_claim_controller.dart';
import 'package:yardim_agi/features/coordination/presentation/volunteer_leave_controller.dart';
import 'support/fake_yardim_agi_api.dart';
import 'support/volunteer_widget_fixtures.dart';
import 'support/widget_test_harness.dart';

void main() {
  final app = WidgetTestHarness();

  for (final (path, prepare, perform, writes, onSuccess)
      in <
        (
          String,
          VoidCallback,
          Future<Object?> Function(ProviderContainer),
          int Function(FakeYardimAgiApi),
          Map<String, Object>,
        )
      >[
        (
          '/requests',
          () => app.api.role = 'ATTENDANT',
          (container) => container
              .read(requestSubmissionProvider.notifier)
              .submit(
                const RequestDraft(
                  latitude: 36.2,
                  longitude: 36.16,
                  quantities: {'WATER': 1},
                  people: 1,
                  urgency: RequestUrgency.high,
                  address: 'Test adresi',
                  description: null,
                ),
              ),
          (client) => client.submissions.length,
          {'request_id': 42},
        ),
        (
          '/tasks/24/claim',
          () {
            app.api.role = 'VOLUNTEER';
            app.api.feeds['/tasks/available'] = [
              availableTaskFixture(24, 'HIGH'),
            ];
            app.api.feeds['/tasks/mine'] = [];
          },
          (container) =>
              container.read(volunteerClaimProvider.notifier).claim(24),
          (client) => client.claimRequests.length,
          {'delivery_id': 724},
        ),
        (
          '/deliveries/724/cancel',
          () => personalFixture(app.api, 'ASSIGNED'),
          (container) => container
              .read(volunteerLeaveProvider.notifier)
              .leave(724, 'Test nedeni'),
          (client) => client.leaveRequests.length,
          {'ok': true},
        ),
      ]) {
    void respond(FakeYardimAgiApi client, [Future<Object>? pending]) {
      final reply = pending ?? Future<Object>.value(onSuccess);
      client.creationResponse = reply;
      client.onClaim = (_) => reply;
      client.onLeave = (_) => reply;
    }

    testWidgets('oturum değişince bekleyen $path POST isteği gönderilmez', (
      tester,
    ) async {
      prepare();
      final container = await app.start(tester, stored: true);
      final dio = container.read(apiClientProvider);
      final reached = Completer<void>();
      final release = Completer<void>();
      dio.interceptors.insert(
        0,
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.method == 'POST' && options.path == path) {
              reached.complete();
              await release.future;
            }
            handler.next(options);
          },
        ),
      );
      final previous = app.api;
      final old = perform(container);
      await tester.pumpAndSettle();
      expect(reached.isCompleted, isTrue);
      await container.read(authControllerProvider.notifier).logout();
      await tester.pumpAndSettle();
      app.api = FakeYardimAgiApi(UniqueKey().toString())
        ..profileName = 'Sonraki Hesap';
      prepare();
      respond(app.api);
      dio.httpClientAdapter = app.api;
      await app.submit(tester);
      release.complete();
      await tester.pumpAndSettle();
      expect(writes(previous), 0);
      expect(writes(app.api), 0);
      expect(await old, isNull);
      expect(
        container.read(authControllerProvider).user?.name,
        'Sonraki Hesap',
      );
    });

    for (final unauthorized in [false, true]) {
      testWidgets(
        'gönderilmiş $path POST yanıtı çıkıştan sonra yeni oturumu güncellemez (401: $unauthorized)',
        (tester) async {
          prepare();
          final pending = Completer<Object>();
          final previous = app.api;
          respond(previous, pending.future);
          final container = await app.start(tester, stored: true);
          final old = perform(container);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(writes(previous), 1);
          await container.read(authControllerProvider.notifier).logout();
          await tester.pumpAndSettle();
          app.api = FakeYardimAgiApi(UniqueKey().toString())
            ..profileName = 'Sonraki Hesap';
          prepare();
          container.read(apiClientProvider).httpClientAdapter = app.api;
          await app.submit(tester);
          final newReads = app.api.feedCalls.length;
          expect(container.read(requestSubmissionProvider), isFalse);
          pending.complete(
            unauthorized
                ? path == '/requests'
                      ? 401
                      : (401, 'Synthetic expired session')
                : onSuccess,
          );
          await tester.pumpAndSettle();
          expect(await old, isNull);
          expect(app.api.feedCalls, hasLength(newReads));
          expect(writes(app.api), 0);
          expect(
            container.read(authControllerProvider).user?.name,
            'Sonraki Hesap',
          );
        },
      );
    }
  }
}
