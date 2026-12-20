import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'backup.dart';
import 'cloud.dart';
import 'herd.dart';
import 'record.dart';
import 'style.dart';

class More extends StatefulWidget {
  final Herd herd;
  final Future<void> Function() signOut;
  const More(this.herd, this.signOut, {super.key});
  @override
  State<More> createState() => _MoreState();
}

class _MoreState extends State<More> {
  late final h = widget.herd;
  bool busy = false;
  Future<String?> askPassword(bool save) async {
    String password = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(save ? 'Protect photos' : 'Unlock photos', style: heading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (save)
              const Text(
                'Use 12 or more characters. Keep this password safe; it cannot be recovered.',
              ),
            gap,
            TextField(
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Archive password'),
              onChanged: (v) => password = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (password.length >= 12) {
                Navigator.pop(ctx, password);
              } else {
                message(ctx, 'Use at least 12 characters.');
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> backup({bool photos = false, bool save = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final password = photos ? await askPassword(save) : '';
      if (password == null || !mounted) return;
      if (save) {
        if (!photos &&
            !await confirm(
              context,
              'Export private records?',
              'This JSON contains the family registry and history in plain text. Choose a secure destination. Photos are saved separately.',
              'Export',
            )) {
          return;
        }
        final bytes = photos
            ? await photoBackup(h, password)
            : recordsBackup(h);
        final result = await FilePicker.platform.saveFile(
          fileName: 'plaasman-${today()}.${photos ? "photos" : "json"}',
          bytes: bytes,
        );
        if (result != null && mounted) message(context, 'Backup saved.');
        return;
      }
      final result = await FilePicker.platform.pickFiles(withData: true);
      final bytes = result?.files.single.bytes;
      if (bytes == null || !mounted) return;
      if (photos) {
        final data = await previewPhotos(h, password, bytes);
        if (!mounted ||
            !await confirm(
              context,
              'Restore photos?',
              '${data.length} missing photos. Existing files will not change.',
              'Restore',
            )) {
          return;
        }
        await restorePhotos(h, data);
      } else {
        final plan = preview(h, bytes);
        if (!mounted ||
            !await confirm(
              context,
              'Restore missing records?',
              '${plan.animals} animals and ${plan.events} events.\n\n${plan.skipped} skipped (existing IDs, duplicate tags or protected history). No overwrites.\n\nRestore the photo archive separately.',
              'Restore',
            )) {
          return;
        }
        await restore(h, plan);
      }
      if (mounted) message(context, 'Restore complete.');
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is Problem
              ? e.message
              : 'Check the selected file, password and free space.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> review(Entry draft) async {
    final shared = h.current[draft.id]!;
    final diff = draft.data.keys
        .where((key) => draft[key] != shared[key])
        .map(
          (key) => '$key\nOn this phone: ${draft[key]}\nShared: ${shared[key]}',
        )
        .join('\n\n');
    if (await confirm(
      context,
      'Review ${draft.label}',
      '${diff.isEmpty ? "Both versions match." : diff}\n\nKeep the shared version and archive the local drafts? Copy any changes you want to reapply first.',
      'Keep shared',
    )) {
      await h.acceptShared(draft.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conflicts = {for (final e in h.conflicts) e.id: e};
    return PageBody([
      card([
        ListTile(
          leading: symbol(Icons.person_outline),
          title: Text(h.name(h.user), style: bold),
          subtitle: Text(
            h.demo
                ? 'Demo · stored only on this phone'
                : 'Private family account',
            style: sub,
          ),
        ),
        if (!h.demo)
          ListTile(
            leading: symbol(Icons.sync),
            title: Text(
              h.syncing ? 'Syncing…' : '${h.pending.length} pending',
              style: bold,
            ),
            subtitle: Text(
              h.issue ??
                  (h.lastSync == null
                      ? 'Not yet synced'
                      : 'Last sync: ${h.lastSync!.substring(0, 16).replaceAll("T", " ")}'),
              style: sub,
            ),
            trailing: TextButton(
              onPressed: h.syncing ? null : h.sync,
              child: const Text('Sync now'),
            ),
          ),
      ]),
      if (conflicts.isNotEmpty) ...[
        section('Needs review'),
        card([
          for (final e in conflicts.values)
            ListTile(
              leading: symbol(
                Icons.warning_amber_rounded,
                color: rust,
                background: peach,
              ),
              title: Text(e.label, style: bold),
              subtitle: const Text('A family member saved a competing change.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => review(e),
            ),
        ]),
      ],
      section('Family members'),
      card([
        for (final m in h.members.entries)
          ListTile(
            title: Text(m.value, style: bold),
            trailing: Text('${h.active(m.key)} active', style: sub),
          ),
      ]),
      section('Backup & recovery'),
      if (busy) const LinearProgressIndicator(),
      card([
        for (final (title, icon, save, photos) in [
          ('Export records · JSON', Icons.file_download_outlined, true, false),
          ('Export protected photos', Icons.lock_outline, true, true),
          ('Restore records', Icons.restore, false, false),
          ('Restore photos', Icons.photo_library_outlined, false, true),
        ])
          ListTile(
            leading: Icon(icon, color: pine),
            title: Text(title, style: bold),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy ? null : () => backup(photos: photos, save: save),
          ),
      ]),
      gap,
      Text(
        h.demo
            ? 'Demo changes never sync to a family account.'
            : 'Sync before recovery. This phone can restore your own missing records. Other members’ history and transfers must be recovered by the administrator.',
        style: sub,
      ),
      if (!h.demo) ...[
        gap,
        OutlinedButton.icon(
          onPressed: h.syncing || busy
              ? null
              : () async {
                  if (await confirm(
                    context,
                    'Sign out?',
                    'Pending changes stay on this phone until the same account signs in again.',
                    'Sign out',
                  )) {
                    await widget.signOut();
                  }
                },
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    ]);
  }
}
