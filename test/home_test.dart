import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plaasman/herd.dart';
import 'package:plaasman/home.dart';
import 'package:plaasman/style.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  testWidgets(
    'small phone: overview, owner filter, profile, event and reminders',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late Directory dir;
      late Herd herd;
      await tester.runAsync(() async {
        dir = await Directory.systemTemp.createTemp('plaas_ui');
        herd = await Herd.open('demo', null, directory: dir);
      });
      await tester.pumpWidget(
        MaterialApp(theme: theme(), home: Home(herd, () async {})),
      );
      await tester.pumpAndSettle();
      expect(find.text('24'), findsOneWidget);
      await tester.tap(find.text('My cattle'));
      await tester.pumpAndSettle();
      expect(find.text('12 animals'), findsOneWidget);
      await tester.tap(find.text('BW-104'));
      await tester.pumpAndSettle();
      expect(find.text('Animal profile'), findsOneWidget);
      await tester.tap(find.text('Record event'));
      await tester.pumpAndSettle();
      expect(find.text('Event type'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reminders').last);
      await tester.pumpAndSettle();
      expect(find.text('Booster vaccination'), findsOneWidget);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Family members'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await herd.close();
        await dir.delete(recursive: true);
      });
    },
  );
}
