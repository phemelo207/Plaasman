import 'package:material_ui/material_ui.dart';
import 'cloud.dart';
import 'forms.dart';
import 'herd.dart';
import 'record.dart';
import 'style.dart';

Widget portrait(Herd h, Entry a, {double size = 48}) {
  final ref = a['photo'];
  Widget fallback() => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    color: a['sex'] == 'Female' ? mint : const Color(0xffffefca),
    child: Icon(Icons.sell_outlined, size: size > 60 ? 36 : 22, color: pine),
  );
  return ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: ref.isEmpty || !h.file(ref).existsSync()
        ? fallback()
        : Image.file(
            h.file(ref),
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * 3).round(),
            errorBuilder: (_, _, _) => fallback(),
          ),
  );
}

Widget activity(BuildContext context, Herd h, Entry e, {bool profile = false}) {
  final original = h.history.firstWhere((v) => v.id == e.id);
  return ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    leading: eventIcon(e['type']),
    title: Text(
      profile ? e['type'] : '${h.tag(e['animal'])}  ·  ${e['type']}',
      style: bold,
    ),
    subtitle: Text(
      profile
          ? '${e.detail}\n${h.name(original.author)} · ${e["date"]}${e["due"].isEmpty
                ? ""
                : e.open
                ? " · Due ${e["due"]}"
                : " · Completed"}${h.pending.contains(e.id) ? " · Pending" : ""}'
          : e.detail,
      style: sub,
      maxLines: profile ? null : 2,
      overflow: profile ? null : TextOverflow.ellipsis,
    ),
    trailing: profile ? null : Text(shortDate(e['date']), style: sub),
    onTap: profile ? null : () => go(context, Profile(h, e['animal'])),
  );
}

class Profile extends StatelessWidget {
  final Herd h;
  final String id;
  const Profile(this.h, this.id, {super.key});
  Future<void> transfer(BuildContext context, Entry a) async {
    final person = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Transfer to', style: heading),
            gap,
            for (final m in h.members.entries)
              if (m.key != h.user)
                ListTile(
                  leading: symbol(Icons.person_outline),
                  title: Text(m.value),
                  onTap: () => Navigator.pop(ctx, m.key),
                ),
          ],
        ),
      ),
    );
    if (person == null || !context.mounted) return;
    if (!await confirm(
      context,
      'Transfer ${a.label}?',
      '${h.name(person)} will become the owner. Only they can transfer it back. This requires an internet connection.',
      'Transfer',
    )) {
      return;
    }
    try {
      await h.transfer(a, person);
      if (context.mounted) message(context, 'Ownership transferred.');
    } catch (e) {
      if (context.mounted) {
        message(
          context,
          e is Problem
              ? e.message
              : 'Transfer not confirmed. Sync to verify the owner.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: h,
    builder: (ctx, _) {
      final a = h.current[id]!;
      final events = h.events.where((e) => e['animal'] == id);
      final revisions = h.history.where((r) => r.id == id).toList();
      final photo = a['photo'];
      final details = {
        'Owner': h.name(a['owner']),
        'Sex': a['sex'],
        'Breed': a['breed'],
        'Markings': a['colour'],
        'Born':
            '${a["birth"]}${a["estimated"] == "yes" && a["birth"].isNotEmpty ? " (estimated)" : ""}',
        'Dam': a['dam'] == '' ? '' : h.tag(a['dam']),
        'Sire': a['sire'] == '' ? '' : h.tag(a['sire']),
        'Notes': a['notes'],
        'Record ID': a.id,
      };
      return Scaffold(
        appBar: AppBar(
          title: const Text('Animal profile'),
          actions: [
            IconButton(
              tooltip: 'Edit animal',
              onPressed: h.hasConflict(id)
                  ? null
                  : () => go(context, Editor(h, animal: a)),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: PageBody([
            if (photo.isNotEmpty && h.file(photo).existsSync()) ...[
              ClipRRect(
                borderRadius: curve,
                child: Image.file(
                  h.file(photo),
                  height: 230,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => empty('Photo unavailable'),
                ),
              ),
              gap,
            ],
            Row(
              children: [
                Expanded(
                  child: Text(a.label, style: heading.copyWith(fontSize: 30)),
                ),
                badge(a['status'], warning: a['status'] != 'Active'),
              ],
            ),
            if (h.pending.contains(id) || h.hasConflict(id) || photo.isNotEmpty)
              Text(
                h.hasConflict(id)
                    ? 'Needs review in More'
                    : h.pending.contains(id)
                    ? 'Pending sync'
                    : h.demo
                    ? 'Photo on this device'
                    : h.file(photo).existsSync()
                    ? 'Shared photo'
                    : 'Photo waiting to download',
                style: sub,
              ),
            gap,
            FilledButton.icon(
              onPressed: () => go(context, Editor(h, animal: a, event: true)),
              icon: const Icon(Icons.add),
              label: const Text('Record event'),
            ),
            gap,
            card([
              for (final field in details.entries)
                if (field.value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 92, child: Text(field.key, style: sub)),
                        Expanded(
                          child: SelectableText(
                            field.value,
                            style: bold.copyWith(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
            ]),
            section('Animal history'),
            card([
              if (events.isEmpty) empty('No events recorded yet.'),
              for (final e in events) activity(context, h, e, profile: true),
            ]),
            section('Registry history'),
            card([
              for (int i = revisions.length - 1; i >= 0; i--)
                ListTile(
                  title: Text(
                    i == 0
                        ? 'Registered to ${h.name(revisions[i]['owner'])}'
                        : revisions[i].kind == 'transfer'
                        ? '${h.name(revisions[i - 1]['owner'])} → ${h.name(revisions[i]['owner'])}'
                        : revisions[i]['status'] != revisions[i - 1]['status']
                        ? '${revisions[i - 1]["status"]} → ${revisions[i]["status"]}'
                        : 'Profile updated',
                    style: bold,
                  ),
                  subtitle: Text(
                    '${h.name(revisions[i].author)} · ${shortDate(revisions[i].time)}',
                    style: sub,
                  ),
                ),
            ]),
            if (a['owner'] == h.user) ...[
              gap,
              OutlinedButton.icon(
                onPressed:
                    h.demo ||
                        h.syncing ||
                        h.pending.contains(id) ||
                        h.hasConflict(id) ||
                        h.members.length < 2
                    ? null
                    : () => transfer(context, a),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Transfer ownership'),
              ),
              if (h.demo)
                const Text(
                  'Transfers require a connected family account.',
                  style: sub,
                  textAlign: TextAlign.center,
                ),
            ],
          ]),
        ),
      );
    },
  );
}
