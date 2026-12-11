import 'dart:async';

import 'package:adhyay/app/startup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const ready = MaterialApp(home: Scaffold(body: Text('Application ready')));

void main() {
  testWidgets('startup shows visible feedback and keeps one pending attempt', (
    tester,
  ) async {
    final pending = Completer<Widget>();
    var attempts = 0;
    await tester.pumpWidget(
      AppStartup(
        initialize: () {
          attempts++;
          return pending.future;
        },
      ),
    );
    await tester.pump();
    expect(find.text('Starting Adhyay…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.textContaining('taking longer to start'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(attempts, 1);

    pending.complete(ready);
    await tester.pumpAndSettle();
    expect(find.text('Application ready'), findsOneWidget);
  });

  testWidgets('a failed initialization offers a safe retry', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      AppStartup(
        initialize: () async {
          if (++attempts == 1) throw StateError('internal plugin detail');
          return ready;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('couldn’t start'), findsOneWidget);
    expect(find.textContaining('internal plugin detail'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Application ready'), findsOneWidget);
  });
}
