import 'dart:math';

typedef Json = Map<String, dynamic>;
typedef Fields = Map<String, String>;

const statuses = ['Active', 'Missing', 'Sold', 'Deceased'];
const sexes = ['Female', 'Male', 'Unknown'];
const eventTypes = [
  'Health',
  'Vaccination',
  'Breeding',
  'Birth',
  'Weight',
  'Note',
  'Reminder',
];
final _random = Random.secure();
String newId() => List.generate(
  12,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String day(DateTime date) => date.toIso8601String().substring(0, 10);
String today([int offset = 0]) =>
    day(DateTime.now().add(Duration(days: offset)));
String shortDate(String iso) {
  final date = DateTime.tryParse(iso)?.toLocal();
  if (date == null) return 'Unknown';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]}${date.year == DateTime.now().year ? "" : " ${date.year}"}';
}

Fields animalFields(String owner) => {
  'tag': '',
  'owner': owner,
  'breed': '',
  'sex': 'Female',
  'status': 'Active',
  'colour': '',
  'birth': '',
  'estimated': 'no',
  'dam': '',
  'sire': '',
  'notes': '',
  'photo': '',
};
Fields eventFields(String animal) => {
  'animal': animal,
  'type': 'Health',
  'detail': '',
  'date': today(),
  'due': '',
  'done': 'no',
};

/// A snapshot is also the durable outbox item. Never mutate a saved revision.
class Entry {
  final String id, mutation, kind, author, time, base;
  final int rev;
  final Fields data;

  Entry(this.kind, this.author, Fields fields, {Entry? previous, String? at})
    : id = previous?.id ?? newId(),
      rev = (previous?.rev ?? 0) + 1,
      base = previous?.mutation ?? '',
      mutation = newId(),
      time = at ?? DateTime.now().toUtc().toIso8601String(),
      data = Map.unmodifiable(fields);

  Entry.fromJson(Json json)
    : id = json['id'],
      mutation = json['mutation'],
      base = json['base'],
      kind = json['kind'],
      author = json['author'],
      time = json['time'],
      rev = json['rev'],
      data = Map<String, String>.unmodifiable(json['data'] as Map);

  Json toJson() => {
    'id': id,
    'mutation': mutation,
    'base': base,
    'kind': kind,
    'author': author,
    'time': time,
    'rev': rev,
    'data': data,
  };
  String operator [](String field) => data[field] ?? '';
  bool get event => kind == 'event';
  bool get open => this['due'].isNotEmpty && this['done'] != 'yes';
  String get key => '$id-$rev';
  String get label => event ? this['type'] : this['tag'];
  String get detail => this['detail'] + (this['type'] == 'Weight' ? ' kg' : '');
}

const demoMembers = {'demo': 'Kago', 'dineo': 'Dineo', 'thabo': 'Thabo'};
List<Entry> samples() {
  final herd = <Entry>[];
  for (var i = 0; i < 26; i++) {
    final owner = i < 12
        ? 'demo'
        : i < 20
        ? 'dineo'
        : 'thabo';
    herd.add(
      Entry(
        'animal',
        owner,
        {
          ...animalFields(owner),
          'tag': 'BW-${104 + i}',
          'breed': ['Tswana', 'Brahman', 'Tuli', 'Nguni'][i % 4],
          'colour': [
            'Red with a white face',
            'Grey',
            'Light brown',
            'White with brown patches',
          ][i % 4],
          'sex': i % 3 == 2 ? 'Male' : 'Female',
          'birth': today(-350 - 53 * i),
          'status': i == 24
              ? 'Sold'
              : i == 25
              ? 'Missing'
              : 'Active',
        },
        at: DateTime.now()
            .subtract(Duration(days: 70 - i))
            .toUtc()
            .toIso8601String(),
      ),
    );
  }
  void add(int index, String type, String detail, int days, [int? due]) {
    final cow = herd[index];
    herd.add(
      Entry(
        'event',
        cow['owner'],
        {
          ...eventFields(cow.id),
          'type': type,
          'detail': detail,
          'date': today(days),
          'due': due == null ? '' : today(due),
        },
        at: DateTime.now().add(Duration(days: days)).toUtc().toIso8601String(),
      ),
    );
  }

  add(4, 'Health', 'Check left hoof', -6, 3);
  add(14, 'Vaccination', 'Booster vaccination', -3, 0);
  add(22, 'Birth', 'Delivered a healthy calf', -2);
  add(2, 'Weight', '384', -1);
  add(0, 'Vaccination', 'Blackleg vaccine', 0, 28);
  return herd;
}
