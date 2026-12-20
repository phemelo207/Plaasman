import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plaasman/backup.dart';
import 'package:plaasman/cloud.dart';
import 'package:plaasman/herd.dart';
import 'package:plaasman/record.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class Server implements Remote {
  bool online = true, loseAck = false;
  final Map<String, Entry> log = {};
  final Map<String, Uint8List> photos = {};
  @override
  Future<Json> pull(String? cursor) async {
    if (!online) throw const Problem('Paused');
    final entries = log.values.toList();
    return {
      'members': demoMembers,
      'rows': entries
          .skip(log.keys.toList().indexOf(cursor ?? '') + 1)
          .take(50)
          .map((e) => e.toJson())
          .toList(),
    };
  }

  @override
  Future<Json> commit(Entry e) async {
    if (!online) throw const Problem('Paused');
    if (e['photo'] != '' && !photos.containsKey(e['photo'])) {
      throw const Problem('Photo not uploaded');
    }
    final existing = log.putIfAbsent(e.key, () => e);
    if (loseAck) {
      loseAck = false;
      throw const Problem('Timeout');
    }
    return {
      if (existing.mutation == e.mutation)
        'accepted': existing.toJson()
      else
        'conflict': existing.toJson(),
    };
  }

  @override
  Future<void> upload(String id, Uint8List bytes) async {
    photos[id] = bytes;
  }

  @override
  Future<Uint8List> download(String id) async => photos[id]!;
}

Future<void> waitForSave(Herd herd) async {
  while (herd.syncing) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late Server server;
  late Directory dir;
  late Herd a, b;
  late Entry cow;
  setUp(() async {
    server = Server();
    dir = await Directory.systemTemp.createTemp('plaas_test');
    a = await Herd.open('demo', server, directory: dir);
    b = await Herd.open('dineo', server, directory: dir);
    cow = Entry('animal', 'demo', {...animalFields('demo'), 'tag': 'A-1'});
  });
  tearDown(() async {
    await a.close();
    await b.close();
    await dir.delete(recursive: true);
  });
  test(
    'offline registration survives restart and a lost acknowledgement',
    () async {
      server.online = false;
      await a.save(cow);
      await waitForSave(a);
      expect(a.pending, contains(cow.id));
      expect(b.current, isEmpty);
      await a.close();
      a = await Herd.open('demo', server, directory: dir);
      expect(a.active('demo'), 1);
      server
        ..online = true
        ..loseAck = true;
      await a.sync();
      expect(a.pending, isNotEmpty);
      await a.sync();
      await b.sync();
      expect(server.log.length, 1);
      expect(a.pending, isEmpty);
      expect(b.active(), 1);
      expect(b.active(b.user), 0);
      expect(b.active('demo'), 1);
    },
  );
  test('competing edits preserve local drafts and the shared winner', () async {
    await a.save(cow);
    await waitForSave(a);
    await b.sync();
    server.online = false;
    final draft = Entry('animal', a.user, {
      ...cow.data,
      'status': 'Sold',
    }, previous: cow);
    await a.save(draft, previous: cow);
    await waitForSave(a);
    final another = Entry('animal', a.user, {
      ...draft.data,
      'tag': 'B-3',
    }, previous: draft);
    await a.save(another, previous: draft);
    await waitForSave(a);
    server.online = true;
    final rival = Entry('animal', b.user, {
      ...cow.data,
      'status': 'Missing',
    }, previous: cow);
    await b.save(rival, previous: cow);
    await waitForSave(b);
    await a.sync();
    expect(a.conflicts.length, 2);
    expect(a.current[cow.id]!['status'], 'Missing');
    expect(a.active(), 0);
    expect(server.log.length, 2);
    await a.acceptShared(cow.id);
    expect(a.conflicts, isEmpty);
    expect(a.cattle.single.label, 'A-1');
  });
  test('transfer must be online and leaves an ownership trail', () async {
    await a.save(cow);
    await waitForSave(a);
    await b.sync();
    server.online = false;
    await expectLater(a.transfer(cow, b.user), throwsA(isA<Problem>()));
    expect(a.pending, isEmpty);
    expect(a.active(a.user), 1);
    server.online = true;
    await a.transfer(cow, b.user);
    await b.sync();
    expect(b.active(b.user), 1);
    expect(b.history.map((r) => r['owner']), [a.user, b.user]);
    await expectLater(a.transfer(cow, 'thabo'), throwsA(isA<Problem>()));
    expect(a.active(b.user), 1);
  });
  test('photo is sent before record and is cached by another phone', () async {
    final entry = Entry('animal', a.user, {...cow.data, 'photo': newId()});
    final bytes = Uint8List.fromList([1, 2, 3]);
    await a.save(entry, photo: bytes);
    await waitForSave(a);
    await b.sync();
    expect(await b.file(entry['photo']).readAsBytes(), bytes);
    expect(a.pending, isEmpty);
  });
  test(
    'backup preview skips duplicate IDs and does not roll back status',
    () async {
      await a.save(cow);
      await waitForSave(a);
      final snapshot = recordsBackup(a);
      final sold = Entry('animal', a.user, {
        ...cow.data,
        'status': 'Sold',
      }, previous: cow);
      await a.save(sold, previous: cow);
      await waitForSave(a);
      final plan = preview(a, snapshot);
      expect(plan.skipped, 1);
      expect(plan.rows, isEmpty);
      expect(a.active(), 0);
      expect(a.cattle.single['status'], 'Sold');
    },
  );
  test(
    'a relative can complete a reminder without changing its author',
    () async {
      await a.save(cow);
      await waitForSave(a);
      final task = Entry('event', a.user, {
        ...eventFields(cow.id),
        'type': 'Reminder',
        'detail': 'Check fence',
        'due': today(),
      });
      await a.save(task);
      await waitForSave(a);
      await b.sync();
      expect(b.reminders.single.id, task.id);
      await b.save(
        Entry('event', b.user, {...task.data, 'done': 'yes'}, previous: task),
        previous: task,
      );
      await waitForSave(b);
      await a.sync();
      expect(a.reminders, isEmpty);
      expect(a.history.where((r) => r.id == task.id).map((r) => r.author), [
        a.user,
        b.user,
      ]);
      expect(a.events.single['done'], 'yes');
    },
  );
  test(
    'restore missing records and photos to a fresh phone, then skip duplicates',
    () async {
      final photo = newId();
      final entry = Entry('animal', a.user, {...cow.data, 'photo': photo});
      final bytes = Uint8List.fromList([255, 216, 255, 217]);
      await a.save(entry, photo: bytes);
      await waitForSave(a);
      final snapshot = recordsBackup(a);
      const password = 'a test passphrase';
      final archive = await photoBackup(a, password);
      final newPhone = await Herd.open(
        a.user,
        Server(),
        directory: Directory('${dir.path}/new'),
      );
      try {
        final pictures = await previewPhotos(newPhone, password, archive);
        expect(pictures.keys, contains(photo));
        await restorePhotos(newPhone, pictures);
        final plan = preview(newPhone, snapshot);
        expect(plan.animals, 1);
        await restore(newPhone, plan);
        expect(newPhone.cattle.single.id, entry.id);
        expect(await newPhone.file(photo).readAsBytes(), bytes);
        expect(newPhone.pending, isEmpty);
        expect(preview(newPhone, snapshot).skipped, 1);
      } finally {
        await newPhone.close();
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test('demo has separate data and correct counts', () async {
    final demo = await Herd.open('demo', null, directory: dir);
    expect(demo.active(), 24);
    expect(demo.active('demo'), 12);
    expect(demo.reminders.length, 3);
    expect(a.current, isEmpty);
    expect(() => preview(a, recordsBackup(demo)), throwsA(isA<Problem>()));
    await demo.close();
  });
}
