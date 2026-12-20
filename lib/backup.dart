import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'cloud.dart';
import 'herd.dart';
import 'record.dart';

String scope(Herd h) => h.demo
    ? 'local-demo'
    : '${Appwrite.project}/${Appwrite.team}/${Appwrite.function}';

Uint8List recordsBackup(Herd h) => utf8.encode(
  jsonEncode({
    'format': 'plaasman-1',
    'scope': scope(h),
    'created': DateTime.now().toUtc().toIso8601String(),
    'members': h.members,
    'history': h.history,
    'conflicts': h.conflicts,
    'pending': h.pending.toList(),
  }),
);

class RestorePlan {
  final List<Entry> rows;
  final int skipped;
  RestorePlan(this.rows, this.skipped);
  int get animals =>
      rows.where((e) => !e.event).map((e) => e.id).toSet().length;
  int get events => rows.where((e) => e.event).map((e) => e.id).toSet().length;
}

RestorePlan preview(Herd h, Uint8List bytes) {
  final json = jsonDecode(utf8.decode(bytes));
  if (json['format'] != 'plaasman-1' || json['scope'] != scope(h)) {
    throw const Problem('Backup belongs to another herd.');
  }
  final groups = <String, List<Entry>>{};
  final validId = RegExp(r'^[a-f0-9]{24}$');
  for (final r in json['history']) {
    final e = Entry.fromJson(r);
    if (!validId.hasMatch(e.id) ||
        !validId.hasMatch(e.mutation) ||
        e.rev < 1 ||
        !['event', 'animal', 'transfer'].contains(e.kind) ||
        e.label.trim().isEmpty ||
        (e['photo'] != '' && !validId.hasMatch(e['photo'])) ||
        (e.event
            ? !eventTypes.contains(e.label)
            : (!statuses.contains(e['status']) || !sexes.contains(e['sex'])))) {
      throw const Problem('Invalid backup entry.');
    }
    (groups[e.id] ??= []).add(e);
  }
  final tags = h.cattle.map((e) => e.label.trim().toLowerCase()).toSet();
  final animals = h.cattle.map((e) => e.id).toSet();
  final rows = <Entry>[];
  var skipped = 0;
  for (final event in [false, true]) {
    for (final group in groups.values) {
      group.sort((a, b) => a.rev.compareTo(b.rev));
      final e = group.last;
      if (e.event != event) continue;
      // Never forge someone else's signed history. Other accounts' records
      // come from Appwrite; admin recovery uses the original JSON separately.
      if (h.current.containsKey(e.id) ||
          (!h.demo &&
              group.any((r) => r.author != h.user || r.kind == 'transfer')) ||
          (event
              ? !animals.contains(e['animal'])
              : !tags.add(e.label.trim().toLowerCase()))) {
        skipped++;
        continue;
      }
      for (int i = 0; i < group.length; i++) {
        if (group[i].rev != i + 1 || group[i].event != event) {
          throw const Problem('Incomplete history.');
        }
      }
      if (!event) animals.add(e.id);
      rows.addAll(group);
    }
  }
  return RestorePlan(rows, skipped);
}

Future<void> restore(Herd h, RestorePlan plan) async {
  if (h.syncing) throw const Problem('Wait for sync to finish.');
  await h.db.transaction((txn) async {
    for (final e in plan.rows) {
      if (e.rev == 1 &&
          (await txn.query(
            'records',
            where: 'id=?',
            whereArgs: [e.id],
          )).isNotEmpty) {
        throw const Problem('A record changed. Preview the backup again.');
      }
      await txn.insert('records', {
        'mutation': e.mutation,
        'id': e.id,
        'rev': e.rev,
        'state': h.demo ? 'ok' : 'pending',
        'body': jsonEncode(e),
      }, conflictAlgorithm: ConflictAlgorithm.abort);
    }
  });
  await h.refresh();
  await h.sync();
}

Future<SecretKey> _derive(String phrase, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
).deriveKeyFromPassword(password: phrase, nonce: salt);

Future<Uint8List> seal((String, Fields) args) async {
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final box = await AesGcm.with256bits().encrypt(
    utf8.encode(jsonEncode(args.$2)),
    secretKey: await _derive(args.$1, salt),
  );
  return Uint8List.fromList([...salt, ...box.concatenation()]);
}

Future<Fields> unseal((String, Uint8List) args) async {
  final box = SecretBox.fromConcatenation(
    args.$2.sublist(16),
    nonceLength: 12,
    macLength: 16,
  );
  final data = await AesGcm.with256bits().decrypt(
    box,
    secretKey: await _derive(args.$1, args.$2.sublist(0, 16)),
  );
  return Map<String, String>.from(jsonDecode(utf8.decode(data)));
}

Future<Uint8List> photoBackup(Herd h, String password) async {
  final data = {'scope': scope(h)};
  for (final id
      in h.history.map((e) => e['photo']).where((id) => id != '').toSet()) {
    if (await h.file(id).exists()) {
      data[id] = base64Encode(await h.file(id).readAsBytes());
    }
  }
  if (data.length == 1) throw const Problem('No photos saved on this device.');
  return compute(seal, (password, data));
}

Future<Fields> previewPhotos(Herd h, String password, Uint8List bytes) async {
  final data = await compute(unseal, (password, bytes));
  if (data.remove('scope') != scope(h)) {
    throw const Problem('Archive belongs to another herd.');
  }
  data.removeWhere((id, _) => h.file(id).existsSync());
  return data;
}

Future<void> restorePhotos(Herd h, Fields data) async {
  for (final entry in data.entries) {
    final file = h.file(entry.key);
    if (!await file.exists()) {
      await file.writeAsBytes(base64Decode(entry.value), flush: true);
    }
  }
  await h.refresh();
}
