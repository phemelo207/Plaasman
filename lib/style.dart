import 'package:material_ui/material_ui.dart';
import 'cloud.dart';
import 'record.dart';

const ink = Color(0xff173c30),
    pine = Color(0xff16543e),
    paper = Color(0xfff7f7ef),
    muted = Color(0xff617268),
    border = Color(0xffe1e5dc),
    mint = Color(0xffe2efe4),
    gold = Color(0xfff4bf61),
    rust = Color(0xffa74726),
    peach = Color(0xfffce8d8);
const heading = TextStyle(
  fontFamily: 'serif',
  fontSize: 23,
  fontWeight: FontWeight.bold,
  letterSpacing: -.6,
  color: ink,
);
const bold = TextStyle(fontWeight: FontWeight.w700, color: ink, fontSize: 15);
const sub = TextStyle(color: muted, fontSize: 13, height: 1.45);
const gap = SizedBox(height: 14);
const edge = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
const curve = BorderRadius.all(Radius.circular(18));
const frame = BoxDecoration(
  color: Colors.white,
  borderRadius: curve,
  border: Border.fromBorderSide(BorderSide(color: border)),
);
ThemeData theme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: pine,
    primary: pine,
    surface: paper,
    onSurface: ink,
    outline: border,
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: heading,
      foregroundColor: ink,
    ),
    dividerTheme: const DividerThemeData(color: border, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: Colors.white,
      indicatorColor: mint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          color: s.contains(WidgetState.selected) ? pine : muted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: shape,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        side: const BorderSide(color: Color(0xffc4d4c6)),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: shape.borderRadius as BorderRadius,
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: Color(0xffced8cf)),
        borderRadius: shape.borderRadius as BorderRadius,
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox.square(
        dimension: 36,
        child: CustomPaint(painter: Horns()),
      ),
      const SizedBox(width: 9),
      Text(
        'PlaasMan',
        style: heading.copyWith(fontSize: 26, letterSpacing: -1),
      ),
    ],
  );
}

class Horns extends CustomPainter {
  const Horns();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 40);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 40, 40),
        const Radius.circular(13),
      ),
      Paint()..color = pine,
    );
    final horns = Path()
      ..moveTo(5, 8)
      ..quadraticBezierTo(6, 15, 17, 14)
      ..lineTo(23, 14)
      ..quadraticBezierTo(34, 15, 35, 8)
      ..quadraticBezierTo(36, 16, 28, 18)
      ..lineTo(25, 29)
      ..quadraticBezierTo(20, 34, 15, 29)
      ..lineTo(12, 18)
      ..quadraticBezierTo(4, 16, 5, 8);
    c.drawPath(horns, Paint()..color = gold);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(16, 25, 8, 4),
        const Radius.circular(2),
      ),
      Paint()..color = pine,
    );
    for (final x in [15.5, 24.5]) {
      c.drawCircle(Offset(x, 19), 1.2, Paint()..color = pine);
    }
  }

  @override
  bool shouldRepaint(Horns oldDelegate) => false;
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: ListView(
        padding: edge,
        children: [...children, const SizedBox(height: 48)],
      ),
    ),
  );
}

Widget section(String title, {String? action, VoidCallback? onTap}) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 10),
  child: Row(
    children: [
      Expanded(child: Text(title, style: heading.copyWith(fontSize: 20))),
      if (action != null)
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              action,
              style: bold.copyWith(color: pine, fontSize: 13),
            ),
          ),
        ),
    ],
  ),
);
Widget card(List<Widget> children) => Material(
  color: Colors.white,
  shape: const RoundedRectangleBorder(
    borderRadius: curve,
    side: BorderSide(color: border),
  ),
  clipBehavior: Clip.antiAlias,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (int i = 0; i < children.length; i++) ...[
        if (i > 0) const Divider(indent: 16, endIndent: 16),
        children[i],
      ],
    ],
  ),
);
Widget empty(String message) => Padding(
  padding: const EdgeInsets.all(20),
  child: Text(message, style: sub, textAlign: TextAlign.center),
);
Widget badge(String title, {bool warning = false}) => Container(
  decoration: BoxDecoration(
    color: warning ? peach : mint,
    borderRadius: BorderRadius.circular(20),
  ),
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  child: Text(
    title,
    style: TextStyle(
      color: warning ? rust : pine,
      fontWeight: FontWeight.w700,
      fontSize: 12,
    ),
  ),
);
Widget symbol(IconData icon, {Color color = pine, Color background = mint}) =>
    Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: color, size: 21),
    );
Widget eventIcon(String kind) => switch (kind) {
  'Health' => symbol(
    Icons.favorite_border_rounded,
    color: rust,
    background: peach,
  ),
  'Vaccination' => symbol(Icons.vaccines_outlined),
  'Breeding' => symbol(Icons.join_inner_rounded),
  'Birth' => symbol(
    Icons.wb_sunny_outlined,
    color: const Color(0xff896016),
    background: const Color(0xfffff0cc),
  ),
  'Weight' => symbol(
    Icons.monitor_weight_outlined,
    color: const Color(0xff415f86),
    background: const Color(0xffe4edf7),
  ),
  'Reminder' => symbol(Icons.notifications_outlined),
  _ => symbol(Icons.edit_note_rounded),
};
void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: heading),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
Future<void> go(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

Widget choices(
  String label,
  String value,
  Fields options,
  ValueChanged<String>? change,
) => DropdownButtonFormField<String>(
  isExpanded: true,
  initialValue: value,
  key: ValueKey('$label:$value'),
  decoration: InputDecoration(labelText: label),
  items: [
    for (final entry in options.entries)
      DropdownMenuItem(
        value: entry.key,
        child: Text(entry.value, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: change == null
      ? null
      : (v) {
          if (v != null) change(v);
        },
);
Fields labels(Iterable<String> values) => {
  for (final value in values) value: value,
};

class CalendarField extends StatelessWidget {
  final String label, value;
  final bool optional, future;
  final ValueChanged<String> onChange;
  const CalendarField(
    this.label,
    this.value,
    this.onChange, {
    super.key,
    this.optional = true,
    this.future = false,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final selected = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(value) ?? DateTime.now(),
        firstDate: DateTime(1950),
        lastDate: future ? DateTime(2100) : DateTime.now(),
      );
      if (selected != null && context.mounted) onChange(day(selected));
    },
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.calendar_month_outlined),
        suffixIcon: optional && value.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () => onChange(''),
              )
            : null,
      ),
      child: Text(value.isEmpty ? 'Not set' : value),
    ),
  );
}

Future<void> guarded(BuildContext context, Future<void> Function() task) async {
  try {
    await task();
  } catch (e) {
    if (context.mounted) message(context, explain(e));
  }
}
