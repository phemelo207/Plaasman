import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'forms.dart';
import 'herd.dart';
import 'more.dart';
import 'profile.dart';
import 'record.dart';
import 'style.dart';

class Home extends StatefulWidget {
  final Herd herd;
  final Future<void> Function() signOut;
  const Home(this.herd, this.signOut, {super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late final h = widget.herd;
  int page = 0;
  String owner = '', status = '', query = '';
  bool completed = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(h.sync());
    timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        if (!h.demo) unawaited(h.sync());
        setState(() {});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(h.sync());
      setState(() {});
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void show(int index, {String person = '', String filter = ''}) =>
      setState(() {
        page = index;
        owner = person;
        status = filter;
        query = '';
        completed = false;
      });
  void edit({bool event = false, bool reminder = false}) {
    if (h.members.isEmpty) {
      message(context, 'Sync the family list first.');
      return;
    }
    if (event && h.cattle.isEmpty) {
      message(context, 'Add cattle before recording an event.');
      return;
    }
    go(context, Editor(h, event: event, reminder: reminder));
  }

  Widget hero() => Material(
    borderRadius: curve,
    clipBehavior: Clip.antiAlias,
    color: ink,
    child: InkWell(
      onTap: () => show(1, filter: 'Active'),
      child: Ink(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/pasture.png'),
            fit: BoxFit.cover,
            alignment: Alignment(.47, 0),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xeb0b3325), Color(0x000b3325)],
              stops: [.09, .65],
            ),
          ),
          constraints: const BoxConstraints(minHeight: 158),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'ACTIVE HERD',
                style: TextStyle(
                  color: Color(0xffffe2a1),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  letterSpacing: 1.7,
                ),
              ),
              Text(
                '${h.active()}',
                style: const TextStyle(
                  fontFamily: 'serif',
                  color: Colors.white,
                  fontSize: 57,
                  fontWeight: FontWeight.bold,
                  height: 1.24,
                ),
              ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Text(
                    'View herd',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 7),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget owners() {
    final ids = h.members.keys.toList()..remove(h.user);
    ids.insert(0, h.user);
    return Material(
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: border),
        borderRadius: curve,
      ),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (int i = 0; i < ids.length; i++) ...[
              if (i > 0)
                const VerticalDivider(
                  width: 1,
                  indent: 16,
                  endIndent: 16,
                  color: border,
                ),
              Expanded(
                child: InkWell(
                  onTap: () => show(1, person: ids[i], filter: 'Active'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 3,
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${h.active(ids[i])}',
                          style: bold.copyWith(fontSize: 22),
                        ),
                        Text(
                          i == 0
                              ? 'My cattle'
                              : h.name(ids[i]).split(' ').first,
                          style: sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget task(Entry e) {
    final due = e['due'];
    final late = due.compareTo(today()) < 0;
    final date = due == today()
        ? 'Today'
        : due == today(1)
        ? 'Tomorrow'
        : shortDate(due);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      horizontalTitleGap: 10,
      leading: IconButton(
        tooltip: e.open ? 'Complete task' : 'Completed',
        icon: Icon(
          e.open ? Icons.radio_button_unchecked : Icons.check_circle,
          color: pine,
        ),
        onPressed: !e.open
            ? null
            : () async {
                if (await confirm(
                      context,
                      'Complete task?',
                      '${h.tag(e["animal"])} · ${e.detail}',
                      'Complete',
                    ) &&
                    mounted) {
                  await guarded(
                    context,
                    () => h.save(
                      Entry('event', h.user, {
                        ...e.data,
                        'done': 'yes',
                      }, previous: e),
                      previous: e,
                    ),
                  );
                }
              },
      ),
      title: Text(
        e.detail,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: bold,
      ),
      subtitle: Text(
        '${h.tag(e['animal'])} · ${e.label}${h.pending.contains(e.id) ? " · Pending" : ""}',
        style: sub,
      ),
      trailing: badge(
        e.open ? date : 'Done',
        warning: e.open && (late || date == 'Today'),
      ),
      onTap: () => go(context, Profile(h, e['animal'])),
    );
  }

  Widget overview() {
    final reminders = h.reminders;
    final recent = h.events.take(4);
    return PageBody([
      hero(),
      const SizedBox(height: 10),
      owners(),
      gap,
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: edit,
              icon: const Icon(Icons.add, size: 20),
              label: const Text('Add cattle'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => edit(event: true),
              icon: const Icon(Icons.edit_note_rounded, size: 21),
              label: const Text('Record event'),
            ),
          ),
        ],
      ),
      section(
        'Reminders',
        action: 'View all (${reminders.length})',
        onTap: () => show(2),
      ),
      card([
        if (reminders.isEmpty) empty('No upcoming tasks.'),
        for (final e in reminders.take(2)) task(e),
      ]),
      section(
        'Recent activity',
        action: 'See all',
        onTap: () => go(
          context,
          Scaffold(
            appBar: AppBar(title: const Text('All activity')),
            body: ListenableBuilder(
              listenable: h,
              builder: (ctx, _) => PageBody([
                card([
                  if (h.events.isEmpty) empty('No activity yet.'),
                  for (final e in h.events) activity(ctx, h, e),
                ]),
              ]),
            ),
          ),
        ),
      ),
      card([
        if (recent.isEmpty)
          empty('Record the first event to start your history.'),
        for (final e in recent) activity(context, h, e),
      ]),
    ]);
  }

  Widget registry() {
    final results = h.cattle
        .where(
          (a) =>
              (owner == '' || owner == a['owner']) &&
              (status == '' || a['status'] == status) &&
              '${a.label} ${a["breed"]} ${a["colour"]} ${a.id}'
                  .toLowerCase()
                  .contains(query.toLowerCase()),
        )
        .toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView.builder(
          padding: edge,
          itemCount: results.length + 2,
          itemBuilder: (ctx, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search tag, breed or markings',
                    ),
                    onChanged: (v) => setState(() => query = v.trim()),
                  ),
                  gap,
                  Row(
                    children: [
                      Expanded(
                        child: choices('Owner', owner, {
                          '': 'All cattle',
                          for (final m in h.members.entries)
                            m.key: m.key == h.user ? 'My cattle' : m.value,
                        }, (v) => setState(() => owner = v)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: choices('Status', status, {
                          '': 'All statuses',
                          ...labels(statuses),
                        }, (v) => setState(() => status = v)),
                      ),
                    ],
                  ),
                  gap,
                  Text(
                    '${results.length} ${results.length == 1 ? "animal" : "animals"}',
                    style: sub,
                  ),
                  gap,
                ],
              );
            }
            if (i > results.length) {
              return results.isEmpty
                  ? empty('No cattle match these filters.')
                  : const SizedBox(height: 70);
            }
            final a = results[i - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: card([
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  leading: portrait(h, a),
                  title: Text(a.label, style: bold),
                  subtitle: Text(
                    [
                      a['breed'],
                      a['sex'],
                      h.name(a['owner']),
                    ].where((v) => v != '').join(' · '),
                    style: sub,
                  ),
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      badge(a['status'], warning: a['status'] != 'Active'),
                      if (h.pending.contains(a.id) || h.hasConflict(a.id))
                        Text(
                          h.hasConflict(a.id) ? 'Review' : 'Pending',
                          style: sub,
                        ),
                    ],
                  ),
                  onTap: () => go(context, Profile(h, a.id)),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget tasks() {
    final list = completed
        ? h.events.where((e) => e['due'] != '' && !e.open)
        : h.reminders;
    return PageBody([
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('Upcoming')),
          ButtonSegment(value: true, label: Text('Completed')),
        ],
        selected: {completed},
        onSelectionChanged: (s) => setState(() => completed = s.first),
      ),
      gap,
      card([
        if (list.isEmpty)
          empty(completed ? 'No completed tasks yet.' : 'No reminders due.'),
        for (final e in list) task(e),
      ]),
      gap,
      OutlinedButton.icon(
        onPressed: () => edit(event: true, reminder: true),
        label: const Text('New reminder'),
        icon: const Icon(Icons.add),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: h,
    builder: (ctx, _) {
      final due = h.reminders
          .where((e) => e['due'].compareTo(today()) <= 0)
          .length;
      final waiting =
          h.issue != null || h.pending.isNotEmpty || h.conflicts.isNotEmpty;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          toolbarHeight: 68,
          title: page == 0
              ? const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Brand(),
                )
              : Text(['', 'Cattle', 'Reminders', 'More'][page]),
          actions: [
            if (page == 1)
              IconButton(
                tooltip: 'Add cattle',
                onPressed: edit,
                icon: const Icon(Icons.add_circle_outline),
              ),
            if (page == 0 || page == 3)
              if (h.demo)
                TextButton(onPressed: () => show(3), child: badge('Demo'))
              else
                IconButton(
                  tooltip: 'Sync now',
                  onPressed: h.syncing ? null : h.sync,
                  icon: h.syncing
                      ? const SizedBox.square(
                          dimension: 21,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          waiting
                              ? Icons.cloud_off_outlined
                              : Icons.cloud_done_outlined,
                        ),
                ),
            if (page == 0)
              InkWell(
                onTap: () => show(3),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: const Color(0xfff6e3bc),
                  child: Text(
                    h.name(h.user).characters.first.toUpperCase(),
                    style: bold,
                  ),
                ),
              ),
            const SizedBox(width: 18),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (waiting && page != 3)
                Material(
                  color: peach,
                  child: InkWell(
                    onTap: () => show(3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              h.conflicts.isNotEmpty
                                  ? 'Changes need review'
                                  : h.issue != null
                                  ? 'Sync paused · ${h.pending.length} pending'
                                  : '${h.pending.length} pending sync',
                              style: sub.copyWith(color: rust),
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: switch (page) {
                  0 => overview(),
                  1 => registry(),
                  2 => tasks(),
                  _ => More(h, widget.signOut),
                },
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: page,
          onDestinationSelected: (i) => show(i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const NavigationDestination(
              icon: Icon(Icons.sell_outlined),
              selectedIcon: Icon(Icons.sell_rounded),
              label: 'Cattle',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: due > 0,
                label: Text('$due'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
              label: 'Reminders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.more_horiz_rounded),
              label: 'More',
            ),
          ],
        ),
      );
    },
  );
}
