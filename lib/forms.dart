import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'cloud.dart';
import 'herd.dart';
import 'record.dart';
import 'style.dart';

Uint8List compressPhoto(Uint8List bytes) {
  final input = img.decodeImage(bytes);
  if (input == null) throw const Problem('Select a JPEG or PNG photo.');
  final rotated = img.bakeOrientation(input);
  final resized = rotated.width > 1280 || rotated.height > 1280
      ? (rotated.width > rotated.height
            ? img.copyResize(rotated, width: 1280)
            : img.copyResize(rotated, height: 1280))
      : rotated;
  resized.exif = img.ExifData();
  return img.encodeJpg(resized, quality: 80);
}

class Editor extends StatefulWidget {
  final Herd herd;
  final Entry? animal;
  final bool event, reminder;
  const Editor(
    this.herd, {
    super.key,
    this.animal,
    this.event = false,
    this.reminder = false,
  });
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  late final h = widget.herd;
  late final previous = widget.event ? null : widget.animal;
  late final Fields fields = widget.event
      ? {
          ...eventFields(widget.animal?.id ?? ''),
          if (widget.reminder) 'type': 'Reminder',
        }
      : {...previous?.data ?? animalFields(h.user)};
  Uint8List? photo;
  bool busy = false;
  String get type => fields['type'] ?? '';
  void change(String key, String value) => setState(() => fields[key] = value);
  Widget input(
    String key,
    String label, {
    int lines = 1,
    bool required = false,
    bool weight = false,
  }) => TextFormField(
    key: ValueKey('$key:$weight'),
    initialValue: fields[key],
    maxLines: lines,
    maxLength: lines == 1 ? 80 : 1200,
    decoration: InputDecoration(
      labelText: label,
      counterText: '',
      alignLabelWithHint: lines > 1,
    ),
    keyboardType: weight
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    onChanged: (text) => fields[key] = text.trim(),
    validator: (value) {
      final text = value?.trim() ?? '';
      if (required && text.isEmpty) return 'Enter $label';
      if (weight &&
          (!RegExp(r'^\d{1,5}(\.\d{1,3})?$').hasMatch(text) ||
              double.parse(text) <= 0)) {
        return 'Enter a positive weight in kg';
      }
      return null;
    },
  );
  Future<void> choosePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => busy = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 88,
        requestFullMetadata: false,
      );
      if (picked == null) return;
      photo = await compute(compressPhoto, await picked.readAsBytes());
      fields['photo'] = newId();
    } catch (_) {
      if (mounted) {
        message(context, 'Could not open this photo. Try a JPEG or PNG.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    if (widget.event) {
      if (fields['animal']!.isEmpty) {
        message(context, 'Choose an animal.');
        return;
      }
      if (type == 'Reminder' && fields['due']!.isEmpty) {
        message(context, 'Choose a due date.');
        return;
      }
    } else {
      if (fields['dam'] != '' && fields['dam'] == fields['sire']) {
        message(context, 'Choose different parents.');
        return;
      }
      if (h.cattle.any(
        (a) =>
            a.id != previous?.id &&
            a.label.toLowerCase() == fields['tag']!.toLowerCase(),
      )) {
        if (!await confirm(
          context,
          'Tag already in use',
          'Another animal has this ear tag. Save a separate animal with the same tag?',
          'Save anyway',
        )) {
          return;
        }
      }
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await h.save(
        Entry(
          widget.event ? 'event' : 'animal',
          h.user,
          fields,
          previous: previous,
        ),
        previous: previous,
        photo: photo,
      );
      if (mounted) {
        message(
          context,
          widget.event ? 'Event recorded' : '${fields['tag']} saved',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is Problem ? e.message : 'Could not save to this phone.',
        );
        setState(() => busy = false);
      }
    }
  }

  Widget parent(String key, String label, String sex) =>
      choices(label, fields[key]!, {
        '': 'Unknown',
        for (final a in h.cattle)
          if (a.id != previous?.id &&
              (a['sex'] == sex || a['sex'] == 'Unknown' || a.id == fields[key]))
            a.id:
                '${a.label} · ${h.name(a["owner"])} · ${a.id.substring(0, 4)}',
      }, (v) => change(key, v));

  List<Widget> animalInputs() {
    final ref = fields['photo']!;
    return [
      card([
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: photo != null
              ? Image.memory(photo!, width: 54, fit: BoxFit.cover)
              : ref.isNotEmpty && h.file(ref).existsSync()
              ? Image.file(h.file(ref), width: 54, fit: BoxFit.cover)
              : symbol(Icons.add_a_photo_outlined),
          title: Text(
            ref.isEmpty ? 'Add a photo' : 'Replace photo',
            style: bold,
          ),
          subtitle: const Text('One photo per animal', style: sub),
          trailing: const Icon(Icons.chevron_right),
          onTap: busy ? null : choosePhoto,
        ),
      ]),
      gap,
      input('tag', 'Ear tag', required: true),
      gap,
      choices('Owner', fields['owner']!, {
        ...h.members,
        fields['owner']!: h.name(fields['owner']!),
      }, previous != null ? null : (v) => change('owner', v)),
      gap,
      Row(
        children: [
          Expanded(
            child: choices(
              'Sex',
              fields['sex']!,
              labels(sexes),
              (v) => change('sex', v),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: choices(
              'Status',
              fields['status']!,
              labels(statuses),
              (v) => change('status', v),
            ),
          ),
        ],
      ),
      gap,
      input('breed', 'Breed'),
      gap,
      input('colour', 'Colour & markings'),
      gap,
      CalendarField('Birth date', fields['birth']!, (v) => change('birth', v)),
      if (fields['birth']!.isNotEmpty)
        CheckboxListTile(
          title: const Text('Estimated date'),
          contentPadding: EdgeInsets.zero,
          value: fields['estimated'] == 'yes',
          onChanged: (v) => change('estimated', v! ? 'yes' : 'no'),
        ),
      section('Parentage'),
      parent('dam', 'Dam · mother', 'Female'),
      gap,
      parent('sire', 'Sire · father', 'Male'),
      gap,
      input('notes', 'Notes', lines: 3),
    ];
  }

  List<Widget> eventInputs() => [
    choices('Animal', fields['animal']!, {
      '': 'Choose an animal',
      for (final a in h.cattle)
        a.id: '${a.label} · ${h.name(a["owner"])} · ${a.id.substring(0, 4)}',
    }, widget.animal == null ? (v) => change('animal', v) : null),
    gap,
    choices('Event type', type, labels(eventTypes), (v) {
      if ((type == 'Weight') != (v == 'Weight')) fields['detail'] = '';
      change('type', v);
    }),
    gap,
    CalendarField(
      'Event date',
      fields['date']!,
      (v) => change('date', v),
      optional: false,
    ),
    gap,
    input(
      'detail',
      switch (type) {
        'Weight' => 'Weight (kg)',
        'Health' => 'Condition & treatment',
        'Vaccination' => 'Vaccine & dose',
        'Birth' => 'Calf & birth details',
        'Breeding' => 'Mating & parent details',
        'Reminder' => 'Task',
        _ => 'Notes',
      },
      lines: type == 'Weight' ? 1 : 3,
      weight: type == 'Weight',
      required: true,
    ),
    gap,
    CalendarField(
      type == 'Reminder' ? 'Due date' : 'Follow-up reminder (optional)',
      fields['due']!,
      (v) => change('due', v),
      future: true,
      optional: type != 'Reminder',
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.event
            ? (widget.reminder ? 'New reminder' : 'Record event')
            : previous == null
            ? 'Add cattle'
            : 'Edit animal',
      ),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: PageBody([
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...widget.event ? eventInputs() : animalInputs(),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: busy ? null : save,
                child: Text(
                  busy
                      ? 'Please wait…'
                      : widget.event
                      ? 'Save event'
                      : 'Save animal',
                ),
              ),
            ],
          ),
        ]),
      ),
    ),
  );
}
