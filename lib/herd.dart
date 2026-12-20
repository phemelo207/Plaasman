import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'cloud.dart';
import 'record.dart';

class Herd extends ChangeNotifier {
  final Database db;
  final Directory photos;
  final Remote? remote;
  final String user;
  Herd._(this.db, this.photos, this.user, this.remote);
  bool get demo => remote == null;
  Fields members = {};
  List<Entry> history = [], conflicts = [];
  Set<String> pending = {};
  Map<String, Entry> current = {};
  bool syncing = false;
  String? issue, lastSync;
  bool _again = false;
  bool _closed = false;

  static Future<Herd> open(
    String user,
    Remote? remote, {
    Directory? directory,
  }) async {
    final root = directory ?? await getApplicationSupportDirectory();
    final scope = remote == null
        ? 'demo'
        : base64Url.encode(
            utf8.encode(
              '${Appwrite.project}:${Appwrite.team}:${Appwrite.function}:$user',
            ),
          );
    final dir = await Directory('${root.path}/$scope').create(recursive: true);
    final db = await openDatabase(
      '${dir.path}/herd.db',
      version: 1,
      singleInstance: false,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA busy_timeout = 5000');
      },
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE records(mutation TEXT PRIMARY KEY, id TEXT, rev INTEGER, state TEXT, body TEXT)',
        );
        await db.execute('CREATE INDEX revisions ON records(id,rev)');
        await db.execute(
          'CREATE TABLE meta(name TEXT PRIMARY KEY, value TEXT)',
        );
        if (remote == null) {
          for (final e in samples()) {
            await _put(db, e, 'ok');
          }
          await _set(db, 'members', jsonEncode(demoMembers));
        }
      },
    );
    final herd = Herd._(db, dir, user, remote);
    await herd.refresh();
    return herd;
  }

  static Future<void> _set(
    DatabaseExecutor db,
    String key,
    String value,
  ) async {
    await db.insert('meta', {
      'name': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> _get(String key) async {
    final rows = await db.query('meta', where: 'name=?', whereArgs: [key]);
    return rows.firstOrNull?['value'] as String?;
  }

  static Future<void> _put(DatabaseExecutor db, Entry e, String state) async {
    await db.insert('records', {
      'id': e.id,
      'rev': e.rev,
      'mutation': e.mutation,
      'state': state,
      'body': jsonEncode(e),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Entry _read(Map<String, Object?> row) =>
      Entry.fromJson(jsonDecode(row['body'] as String));
  Future<void> refresh() async {
    final rows = await db.query(
      'records',
      where: "state!='archived'",
      orderBy: 'rev, rowid',
    );
    final family = await _get('members');
    lastSync = await _get('sync');
    members = family == null
        ? {}
        : Map<String, String>.from(jsonDecode(family));
    pending = {
      for (final r in rows)
        if (r['state'] == 'pending') r['id'] as String,
    };
    history = rows.where((r) => r['state'] != 'conflict').map(_read).toList();
    conflicts = rows.where((r) => r['state'] == 'conflict').map(_read).toList();
    current = {for (final e in history) e.id: e};
    if (!_closed) notifyListeners();
  }

  String name(String id) => members[id] ?? id;
  String tag(String id) => current[id]?['tag'] ?? 'Unknown';
  List<Entry> get cattle =>
      current.values.where((e) => !e.event).toList()
        ..sort((a, b) => a.label.compareTo(b.label));
  List<Entry> get events =>
      current.values.where((e) => e.event).toList()..sort((a, b) {
        final byDay = b['date'].compareTo(a['date']);
        return byDay == 0 ? b.time.compareTo(a.time) : byDay;
      });
  List<Entry> get reminders =>
      events.where((e) => e.open).toList()
        ..sort((a, b) => a['due'].compareTo(b['due']));
  int active([String? owner]) => cattle
      .where(
        (e) =>
            e['status'] == 'Active' && (owner == null || e['owner'] == owner),
      )
      .length;
  bool hasConflict(String id) => conflicts.any((e) => e.id == id);
  File file(String id) {
    if (!RegExp(r'^[a-f0-9]{24}$').hasMatch(id)) {
      throw const Problem('Invalid photo ID.');
    }
    return File('${photos.path}/$id.jpg');
  }

  Future<void> save(Entry entry, {Entry? previous, Uint8List? photo}) async {
    if (entry.kind == 'transfer' || entry.author != user) {
      throw const Problem('Invalid offline change.');
    }
    if (previous != null &&
        !entry.event &&
        previous['owner'] != entry['owner']) {
      throw const Problem('Use an online transfer to change owners.');
    }
    if (photo != null) {
      await file(entry['photo']).writeAsBytes(photo, flush: true);
    }
    await db.transaction((txn) async {
      final latest = await txn.query(
        'records',
        where: "id=? AND state!='archived'",
        whereArgs: [entry.id],
        orderBy: 'rev DESC',
        limit: 1,
      );
      if (latest.firstOrNull?['mutation'] != previous?.mutation ||
          latest.firstOrNull?['state'] == 'conflict') {
        throw const Problem(
          'This record changed. Close and reopen it before editing.',
        );
      }
      await _put(txn, entry, demo ? 'ok' : 'pending');
    });
    await refresh();
    unawaited(sync());
  }

  /// Incoming revisions never overwrite a competing draft, even when several
  /// local edits were queued against that same branch while offline.
  static Future<void> _merge(DatabaseExecutor txn, Entry remote) async {
    final competing = await txn.query(
      'records',
      where: "id=? AND rev=? AND state='pending' AND mutation!=?",
      whereArgs: [remote.id, remote.rev, remote.mutation],
    );
    if (competing.isNotEmpty) {
      await txn.update(
        'records',
        {'state': 'conflict'},
        where: "id=? AND rev>=? AND state='pending'",
        whereArgs: [remote.id, remote.rev],
      );
    }
    await _put(txn, remote, 'ok');
  }

  Future<void> acceptShared(String id) async {
    await db.update(
      'records',
      {'state': 'archived'},
      where: "id=? AND state='conflict'",
      whereArgs: [id],
    );
    await refresh();
  }

  Future<void> _pull() async {
    var cursor = await _get('cursor');
    while (true) {
      final page = await remote!.pull(cursor);
      if (!(page['members'] as Map).containsKey(user)) {
        throw const Problem('Not a family member.');
      }
      final rows = (page['rows'] as List)
          .map((r) => Entry.fromJson(r))
          .toList();
      await db.transaction((txn) async {
        for (final row in rows) {
          await _merge(txn, row);
        }
        if (rows.isNotEmpty) await _set(txn, 'cursor', rows.last.key);
        await _set(txn, 'members', jsonEncode(page['members']));
      });
      if (rows.length < 50) break;
      cursor = rows.last.key;
    }
  }

  Future<void> _push() async {
    final outbox = await db.query(
      'records',
      where: "state='pending'",
      orderBy: 'rowid',
    );
    final blocked = <String>{};
    for (final row in outbox) {
      if (_closed) return;
      final item = _read(row);
      if (blocked.contains(item.id)) continue;
      final photo = item['photo'];
      if (photo.isNotEmpty && await _get('uploaded:$photo') == null) {
        final fileRef = file(photo);
        if (await fileRef.exists()) {
          await remote!.upload(photo, await fileRef.readAsBytes());
          await _set(db, 'uploaded:$photo', 'yes');
        } else {
          throw const Problem(
            'A pending photo is missing. Restore the photo archive.',
          );
        }
      }
      final result = await remote!.commit(item);
      final accepted = result['accepted'];
      if (accepted == null) blocked.add(item.id);
      final response = Entry.fromJson(accepted ?? result['conflict']);
      await db.transaction((txn) => _merge(txn, response));
    }
    if (outbox.isNotEmpty) await _pull();
  }

  Future<void> _downloadPhotos() async {
    for (final animal in cattle) {
      if (_closed) return;
      final id = animal['photo'];
      if (id.isEmpty || pending.contains(animal.id)) continue;
      final target = file(id);
      if (!await target.exists()) {
        final data = await remote!.download(id);
        final temp = File('${target.path}.${newId()}');
        await temp.writeAsBytes(data, flush: true);
        await temp.rename(target.path);
      }
      await _set(db, 'uploaded:$id', 'yes');
    }
  }

  Future<void> sync() async {
    if (demo || _closed) return;
    if (syncing) {
      _again = true;
      return;
    }
    syncing = true;
    issue = null;
    notifyListeners();
    try {
      do {
        _again = false;
        await _pull();
        await _push();
        await refresh();
        await _downloadPhotos();
        await _set(db, 'sync', DateTime.now().toIso8601String());
      } while (_again && !_closed);
    } catch (e) {
      issue = explain(e);
    } finally {
      try {
        await refresh();
      } finally {
        syncing = false;
        if (!_closed) notifyListeners();
      }
    }
  }

  Future<void> transfer(Entry animal, String owner) async {
    if (demo ||
        syncing ||
        pending.contains(animal.id) ||
        hasConflict(animal.id) ||
        animal['owner'] != user) {
      throw const Problem(
        'Only the current owner can transfer a synced animal online.',
      );
    }
    final change = Entry('transfer', user, {
      ...animal.data,
      'owner': owner,
    }, previous: animal);
    final response = await remote!.commit(change);
    if (response['accepted'] == null) {
      await sync();
      throw const Problem(
        'The shared record changed. Review it before transferring.',
      );
    }
    await db.transaction(
      (txn) => _merge(txn, Entry.fromJson(response['accepted'])),
    );
    await refresh();
  }

  Future<void> close() async {
    _closed = true;
    while (syncing) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await db.close();
    dispose();
  }
}
