import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniserve_app/core/backend/reconciled_feed.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all consumers receive confirmed read without a Realtime echo',
    () async {
      var unread = 3;
      final events = StreamController<Object?>.broadcast();
      final feed = ReconciledFeed<int>(
        fetch: () async => unread,
        changes: () => events.stream,
        isCurrentAccount: () => true,
      );
      final home = <int>[];
      final services = <int>[];
      final a = feed.stream.listen(home.add);
      final b = feed.stream.listen(services.add);
      await feed.refresh();
      await Future<void>.delayed(Duration.zero);
      unread = 0;
      await feed.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(home.last, 0);
      expect(services.last, 0);
      final inbox = <int>[];
      final c = feed.stream.listen(inbox.add);
      await Future<void>.delayed(Duration.zero);
      expect(inbox, [0]);
      await a.cancel();
      await b.cancel();
      await c.cancel();
      feed.dispose();
      await events.close();
    },
  );

  test(
    'old in-flight response and delayed WS echo cannot resurrect a badge',
    () async {
      final stale = Completer<int>();
      var calls = 0;
      final events = StreamController<Object?>.broadcast();
      final feed = ReconciledFeed<int>(
        fetch: () => ++calls == 1 ? stale.future : Future.value(0),
        changes: () => events.stream,
        isCurrentAccount: () => true,
      );
      final values = <int>[];
      final sub = feed.stream.listen(values.add);
      final refresh = feed.refresh();
      stale.complete(5);
      await refresh;
      await Future<void>.delayed(Duration.zero);
      expect(values, [0]);
      events.add('delayed old unread rows');
      await Future<void>.delayed(Duration.zero);
      expect(values.every((value) => value == 0), isTrue);
      await sub.cancel();
      feed.dispose();
      await events.close();
    },
  );

  test('failure retains confirmed state and next refresh recovers', () async {
    var fail = false;
    var unread = 2;
    final feed = ReconciledFeed<int>(
      fetch: () async {
        if (fail) throw StateError('offline');
        return unread;
      },
      changes: () => const Stream.empty(),
      isCurrentAccount: () => true,
    );
    final values = <int>[];
    final sub = feed.stream.listen(values.add);
    await feed.refresh();
    await Future<void>.delayed(Duration.zero);
    fail = true;
    await expectLater(feed.refresh(), throwsStateError);
    expect(values.last, 2);
    fail = false;
    unread = 0;
    await feed.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(values.last, 0);
    await sub.cancel();
    feed.dispose();
  });

  test(
    'account replacement discards late response and cached replay',
    () async {
      var current = true;
      final response = Completer<int>();
      final feed = ReconciledFeed<int>(
        fetch: () => response.future,
        changes: () => const Stream.empty(),
        isCurrentAccount: () => current,
      );
      final values = <int>[];
      final sub = feed.stream.listen(values.add);
      final request = feed.refresh();
      current = false;
      response.complete(8);
      await request;
      await Future<void>.delayed(Duration.zero);
      expect(values, isEmpty);
      await sub.cancel();
      feed.dispose();
    },
  );

  testWidgets('poll pauses in background and resume reconciles immediately', (
    tester,
  ) async {
    var calls = 0;
    final feed = ReconciledFeed<int>(
      interval: const Duration(seconds: 1),
      fetch: () async => ++calls,
      changes: () => const Stream.empty(),
      isCurrentAccount: () => true,
    );
    final sub = feed.stream.listen((_) {});
    await tester.pump();
    final initial = calls;
    feed.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 3));
    expect(calls, initial);
    feed.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, initial + 1);
    feed.dispose();
    await tester.pump();
    unawaited(sub.cancel());
    expect(calls, initial + 1);
  });
}
