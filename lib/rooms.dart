// Rooms: creating, editing, daily plans, results and prizes.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'main.dart';

const allMaps = ['Bermuda', 'Purgatory', 'Kalahari', 'Nextera', 'Solara'];
const typeNames = {'scrim': 'Scrim', 'survival': 'Survival', 'perkill': 'Per Kill'};
const teamNames = {1: 'Solo', 2: 'Duo', 4: 'Squad'};
const places = ['1st', '2nd', '3rd', '4th'];

/// The usual prizes when 480 is collected. The other 100 stays in the app.
const split = [200, 100, 50, 30];

/// Free Fire placement points, used to rank Survival over all maps.
const placement = [12, 9, 8, 7, 6, 5, 4, 3, 2, 1];

CollectionReference<Map<String, dynamic>> get schedulesRef => db.collection('schedules');

String typeOf(Map<String, dynamic> d) => (d['type'] ?? 'scrim') as String;
int teamSizeOf(Map<String, dynamic> d) => (d['teamSize'] ?? 4) as int;
int slotsOf(Map<String, dynamic> d) => (d['maxSlots'] ?? maxSlots) as int;

List<String> mapsOf(Map<String, dynamic> d) =>
    d['maps'] == null ? ['${d['map']}'] : (d['maps'] as List).cast<String>();

/// True when the room pays money, so free points cannot be used.
bool cashOf(Map<String, dynamic> d) => d['cash'] == true;

/// A Free Fire room holds 48 players.
int slotsFor(String type, int teamSize) => type == 'scrim' ? 12 : 48 ~/ teamSize;

List<int> prizesOf(Map<String, dynamic> d) {
  final saved = ((d['prizes'] ?? []) as List).cast<int>();
  return [for (var i = 0; i < 4; i++) i < saved.length ? saved[i] : 0];
}

/// Prizes for the teams that have joined. A room that is not full pays less.
List<int> livePrizes(Map<String, dynamic> d) {
  final fee = (d['fee'] ?? 0) as int;
  final joined = (d['teams'] as Map).length;
  final slots = slotsOf(d);
  return [for (final p in prizesOf(d)) fee > 0 ? p * joined ~/ slots : p];
}

int sum(Iterable<int> numbers) => numbers.fold(0, (a, b) => a + b);

/// The big line on a room card.
String poolTitle(Map<String, dynamic> d) {
  if (typeOf(d) == 'perkill') return 'Rs ${d['perKill']} PER KILL';
  if (sum(prizesOf(d)) == 0) return '';
  return 'PRIZE POOL Rs ${sum(livePrizes(d))}';
}

/// The small lines under it.
String poolDetail(Map<String, dynamic> d) {
  if (typeOf(d) == 'perkill' || sum(prizesOf(d)) == 0) return '';
  final now = livePrizes(d);
  final parts = [
    for (var i = 0; i < 4; i++)
      if (prizesOf(d)[i] > 0) '${places[i]} Rs ${now[i]}'
  ];
  return '${parts.join('  |  ')}\nFull room pool: Rs ${sum(prizesOf(d))}';
}

String timeLabel(DateTime t) {
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  return '${t.day}/${t.month} $hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// 3 January 2027 becomes 20270103.
int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

String clockText(BuildContext context, int minutes) =>
    TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);

/// The settings that a room and a daily plan share, plus the fields made from them.
Map<String, dynamic> roomFields(Map<String, dynamic> plan, List<String> maps, DateTime start) {
  final type = plan['type'] as String;
  final prizes = (plan['prizes'] as List).cast<int>();
  return {
    'title': '${typeNames[type]} - ${maps.length == 1 ? maps.first : '${maps.length} maps'}',
    'time': timeLabel(start),
    'startAt': Timestamp.fromDate(start),
    'map': maps.join(', '),
    'maps': maps,
    'type': type,
    'teamSize': plan['teamSize'],
    'maxSlots': slotsFor(type, plan['teamSize'] as int),
    'fee': plan['fee'],
    'perKill': plan['perKill'],
    'prizes': prizes,
    'cash': (plan['perKill'] as int) > 0 || sum(prizes) > 0,
    'cancelMins': plan['cancelMins'],
    'note': plan['note'],
  };
}

Map<String, dynamic> newMatch(Map<String, dynamic> plan, List<String> maps, DateTime start) => {
      ...roomFields(plan, maps, start),
      'banner': '',
      'paid': false,
      'teams': {},
      'waiting': {},
      'results': {},
      'createdAt': FieldValue.serverTimestamp(),
    };

/// Makes today's and tomorrow's rooms for every daily plan.
/// It runs when the host opens the app. Each day is made only once.
Future<void> makeDailyRooms() async {
  final now = DateTime.now();
  final plans = await schedulesRef.get();
  for (final plan in plans.docs) {
    for (var ahead = 0; ahead < 2; ahead++) {
      final day = DateTime(now.year, now.month, now.day + ahead);
      await db.runTransaction((tx) async {
        final d = (await tx.get(plan.reference)).data();
        if (d == null || (d['madeUntil'] as int) >= dayKey(day)) return;
        final full = <String, dynamic>{'cancelMins': 30, 'prizes': [0, 0, 0, 0], ...d};
        for (final minutes in (d['times'] as List).cast<int>()) {
          final start = DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
          if (start.isBefore(now)) continue;
          tx.set(matchesRef.doc(), newMatch(full, (d['maps'] as List).cast<String>(), start));
        }
        tx.update(plan.reference, {'madeUntil': dayKey(day)});
      });
    }
  }
}

/// Creates rooms. With [match] it edits one room. With [plan] it edits a daily plan.
class RoomForm extends StatefulWidget {
  const RoomForm({super.key, this.match, this.plan});
  final DocumentSnapshot<Map<String, dynamic>>? match;
  final DocumentSnapshot<Map<String, dynamic>>? plan;
  @override
  State<RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends State<RoomForm> {
  String type = 'scrim';
  int teamSize = 4;
  DateTime date = DateTime.now();
  final times = <int>[];
  final maps = <String>[];
  final title = TextEditingController();
  final fee = TextEditingController(text: '40');
  final perKill = TextEditingController();
  final prizes = List.generate(4, (_) => TextEditingController());
  final cancelMins = TextEditingController(text: '30');
  final note = TextEditingController();
  bool daily = false;
  bool busy = false;

  /// True once the host types a prize. Until then the app fills them in.
  bool typed = false;

  Map<String, dynamic>? get old => widget.match?.data() ?? widget.plan?.data();
  bool get editingRoom => widget.match != null;
  bool get editingPlan => widget.plan != null;
  // Entry, type and team size stay fixed once someone has booked.
  bool get booked => editingRoom && (old!['teams'] as Map).isNotEmpty;
  // Maps and prizes stay fixed once results are entered.
  bool get scored => editingRoom && ((old!['results'] as Map).isNotEmpty || old!['paid'] == true);

  @override
  void initState() {
    super.initState();
    final d = old;
    if (d == null) {
      suggest();
      return;
    }
    typed = true;
    type = typeOf(d);
    teamSize = teamSizeOf(d);
    if (editingPlan) {
      times.addAll((d['times'] as List).cast<int>());
    } else {
      final start = (d['startAt'] as Timestamp?)?.toDate() ?? DateTime.now();
      date = start;
      times.add(start.hour * 60 + start.minute);
      title.text = '${d['title']}';
    }
    maps.addAll(mapsOf(d));
    fee.text = '${d['fee'] ?? 0}';
    perKill.text = '${d['perKill'] ?? 0}';
    final saved = prizesOf(d);
    for (var i = 0; i < 4; i++) {
      prizes[i].text = '${saved[i]}';
    }
    cancelMins.text = '${d['cancelMins'] ?? 30}';
    note.text = '${d['note'] ?? ''}';
  }

  @override
  void dispose() {
    for (final c in [title, fee, perKill, ...prizes, cancelMins, note]) {
      c.dispose();
    }
    super.dispose();
  }

  int number(TextEditingController c) => int.tryParse(c.text.trim()) ?? -1;

  /// Fills the prizes from the entry fee, using the 200 / 100 / 50 / 30 split of 480.
  void suggest() {
    if (typed) return;
    final entry = number(fee) < 0 ? 0 : number(fee);
    final collected = entry * slotsFor(type, teamSize);
    for (var i = 0; i < 4; i++) {
      prizes[i].text = '${collected * split[i] ~/ 480}';
    }
    perKill.text = '${entry * 79 ~/ 100}';
  }

  DateTime at(int minutes) =>
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60);

  Future<void> pickDate() async {
    final now = DateTime.now();
    final last = now.add(const Duration(days: 60));
    final day = await showDatePicker(
        context: context,
        initialDate: date.isAfter(last) ? last : date,
        firstDate: date.isBefore(now) ? date : now,
        lastDate: last);
    if (day != null && mounted) setState(() => date = day);
  }

  Future<void> pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null || !mounted) return;
    setState(() {
      final minutes = t.hour * 60 + t.minute;
      if (editingRoom) times.clear();
      if (!times.contains(minutes)) times.add(minutes);
      times.sort();
    });
  }

  Future<void> submit() async {
    final entry = number(fee);
    final kill = type == 'perkill' ? number(perKill) : 0;
    final list = type == 'perkill' ? [0, 0, 0, 0] : [for (final c in prizes) number(c)];
    final cutoff = number(cancelMins);
    if (times.isEmpty || maps.isEmpty) {
      say(context, 'Choose at least one time and one map.');
      return;
    }
    if (entry < 0 || kill < 0 || cutoff < 0 || list.any((p) => p < 0)) {
      say(context, 'Enter whole numbers, 0 or more.');
      return;
    }
    if (old == null && times.any((m) => at(m).isBefore(DateTime.now()))) {
      say(context, 'One of the times has already passed. Change the date or time.');
      return;
    }
    if (times.length > 30) {
      say(context, 'The limit is 30 rooms at once.');
      return;
    }
    final plan = <String, dynamic>{
      'type': type,
      'teamSize': teamSize,
      'fee': entry,
      'perKill': kill,
      'prizes': list,
      'cancelMins': cutoff,
      'note': note.text.trim(),
    };
    setState(() => busy = true);
    final saved = await save(context, () async {
      if (editingPlan) {
        await widget.plan!.reference.update({...plan, 'times': times, 'maps': maps});
        return;
      }
      final batch = db.batch();
      if (editingRoom) {
        final start = at(times.first);
        final fields = roomFields(plan, maps, start);
        if (title.text.trim().isNotEmpty) fields['title'] = title.text.trim();
        if (booked) fields['maxSlots'] = slotsOf(old!);
        batch.update(widget.match!.reference, fields);
        // Tell booked players when the time or map changes.
        if ((old!['startAt'] as Timestamp?)?.toDate() != start ||
            old!['map'] != maps.join(', ')) {
          for (final uid in (old!['teams'] as Map).keys) {
            batch.set(
                usersRef.doc(uid as String).collection('inbox').doc(),
                message('${old!['title']} changed: ${timeLabel(start)}, ${maps.join(', ')}.',
                    warning: true));
          }
        }
      } else {
        for (final minutes in times) {
          batch.set(matchesRef.doc(), newMatch(plan, maps, at(minutes)));
        }
        if (daily) {
          batch.set(schedulesRef.doc(),
              {...plan, 'times': times, 'maps': maps, 'madeUntil': dayKey(date)});
        }
      }
      await batch.commit();
      if (daily) await makeDailyRooms();
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (saved) {
      say(context, old == null ? 'Rooms created.' : 'Saved.');
      Navigator.pop(context);
    }
  }

  Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)));

  Widget field(TextEditingController c, String text,
          {bool locked = false, void Function(String)? onChanged}) =>
      TextField(
          controller: c,
          enabled: !locked,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: text),
          onChanged: (s) => setState(() => onChanged?.call(s)));

  /// Shows the host what is collected and paid when the room is full.
  Widget money() {
    final entry = number(fee);
    if (entry < 0) return const SizedBox();
    final slots = slotsFor(type, teamSize);
    final collected = entry * slots;
    final pay = type == 'perkill'
        ? number(perKill) * (slots * teamSize - 1)
        : sum([for (final c in prizes) number(c) < 0 ? 0 : number(c)]);
    final most = pay < 0 ? 0 : pay;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
          'Full room: you collect $collected.\nMost you pay: $most.\n'
          'You keep at least: ${collected - most}.'
          '${most > collected ? '\nWARNING: you would lose money.' : ''}',
          style: TextStyle(color: most > collected ? red : green)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = times.length;
    return Scaffold(
      appBar: AppBar(
          title: heading(
              editingRoom ? 'Edit room' : editingPlan ? 'Edit daily plan' : 'Create rooms',
              size: 18)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        label('Type'),
        Wrap(spacing: 8, children: [
          for (final e in typeNames.entries)
            ChoiceChip(
                label: Text(e.value),
                selected: type == e.key,
                onSelected: booked
                    ? null
                    : (_) => setState(() {
                          type = e.key;
                          if (type == 'scrim') teamSize = 4;
                          suggest();
                        })),
        ]),
        if (type != 'scrim') ...[
          label('Team'),
          Wrap(spacing: 8, children: [
            for (final e in teamNames.entries)
              ChoiceChip(
                  label: Text(e.value),
                  selected: teamSize == e.key,
                  onSelected: booked
                      ? null
                      : (_) => setState(() {
                            teamSize = e.key;
                            suggest();
                          })),
          ]),
        ],
        if (!editingPlan) ...[
          label('Date'),
          OutlinedButton.icon(
              onPressed: pickDate,
              icon: const Icon(Icons.calendar_month),
              label: Text('${date.day}/${date.month}/${date.year}')),
        ],
        label(editingRoom ? 'Time' : 'Times (one room for each time)'),
        Wrap(spacing: 8, children: [
          for (final m in times)
            InputChip(
                label: Text(clockText(context, m)),
                onDeleted: editingRoom ? null : () => setState(() => times.remove(m))),
          ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(editingRoom ? 'Change time' : 'Add time'),
              onPressed: pickTime),
        ]),
        label('Maps (played in the order you tap, in one room)'),
        Wrap(spacing: 8, children: [
          for (final map in allMaps)
            FilterChip(
                label: Text(maps.contains(map) ? '${maps.indexOf(map) + 1}. $map' : map),
                selected: maps.contains(map),
                onSelected: scored
                    ? null
                    : (on) => setState(() {
                          if (on) {
                            maps.add(map);
                          } else {
                            maps.remove(map);
                          }
                        })),
        ]),
        if (editingRoom)
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
        field(fee, 'Entry points for each booking (0 = free)',
            locked: booked, onChanged: (_) => suggest()),
        if (type == 'perkill')
          field(perKill, 'Rupees for each kill', locked: scored, onChanged: (_) => typed = true)
        else ...[
          label('Prizes when the room is full'),
          for (var i = 0; i < 4; i++)
            field(prizes[i], 'Prize for ${places[i]} (Rs)',
                locked: scored, onChanged: (_) => typed = true),
        ],
        money(),
        field(cancelMins, 'Players can cancel until this many minutes before (0 = no cancel)'),
        TextField(
            controller: note,
            minLines: 1,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Note or match rules (optional)')),
        if (old == null)
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Repeat every day'),
              subtitle: const Text('Same times and maps. Open the app once a day.'),
              value: daily,
              onChanged: (on) => setState(() => daily = on)),
        const SizedBox(height: 12),
        bigButton(
            old != null ? 'SAVE' : 'CREATE $count ${count == 1 ? 'ROOM' : 'ROOMS'}',
            busy ? null : submit,
            color: green),
      ]),
    );
  }
}

/// The host's daily plans. Deleting one stops new rooms. Rooms already made stay.
class DailyPlansPage extends StatelessWidget {
  const DailyPlansPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Daily rooms', size: 18)),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: schedulesRef.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (snap.data!.docs.isEmpty)
                const Text('No daily rooms. Turn on "Repeat every day" when creating rooms.'),
              if (snap.data!.docs.isNotEmpty) const Text('Tap a plan to edit it.'),
              const SizedBox(height: 12),
              for (final plan in snap.data!.docs)
                glowCard(
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => RoomForm(plan: plan))),
                  child: Row(children: [
                    Expanded(
                      child: Text('${typeNames[plan.data()['type']]}  |  entry ${plan.data()['fee']}\n'
                          '${(plan.data()['times'] as List).cast<int>().map((m) => clockText(context, m)).join(', ')}\n'
                          '${(plan.data()['maps'] as List).join(', ')}'),
                    ),
                    IconButton(
                        icon: const Icon(Icons.delete_outline, color: red),
                        onPressed: () async {
                          if (await confirm(context, 'Stop these daily rooms?') &&
                              context.mounted) {
                            await save(context, plan.reference.delete);
                          }
                        }),
                  ]),
                ),
            ]);
          },
        ),
      );
}

/// Host enters one team's result. A room with many maps asks which map first.
Future<void> enterResult(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d, String teamId, String name) async {
  if (d['paid'] == true) {
    say(context, 'Prizes are already paid.');
    return;
  }
  final type = typeOf(d);
  final maps = mapsOf(d);
  final saved = (d['results'] as Map)[teamId] as Map?;
  final perMap = <String, dynamic>{...((saved?['maps'] ?? {}) as Map).cast<String, dynamic>()};
  var index = 0;
  if (maps.length > 1) {
    final chosen = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        backgroundColor: panel,
        title: Text('$name: which map?'),
        children: [
          for (var i = 0; i < maps.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, i),
              child: Text('${i + 1}. ${maps[i]}${perMap.containsKey('$i') ? '  (done)' : ''}'),
            ),
        ],
      ),
    );
    if (chosen == null || !context.mounted) return;
    index = chosen;
  }
  final labels = type == 'survival'
      ? ['Position (1 = Booyah)', 'Kills']
      : type == 'scrim'
          ? ['Kills', 'Points']
          : ['Kills'];
  final v = await askFields(context, '$name - ${maps[index]}', labels, numbers: true);
  if (v == null || !context.mounted) return;
  final numbers = [for (final s in v) int.tryParse(s) ?? -1];
  if (numbers.any((n) => n < 0) || (type == 'survival' && numbers[0] < 1)) {
    say(context, 'Enter whole numbers.');
    return;
  }
  if (type == 'survival') {
    final position = numbers[0];
    for (final e in (d['results'] as Map).entries) {
      final other = ((e.value as Map)['maps'] as Map?)?['$index'] as Map?;
      if (e.key != teamId && other?['position'] == position) {
        say(context, 'Another team already has position $position on this map.');
        return;
      }
    }
    perMap['$index'] = {
      'position': position,
      'kills': numbers[1],
      'points': position <= placement.length ? placement[position - 1] : 0,
    };
  } else if (type == 'scrim') {
    perMap['$index'] = {'kills': numbers[0], 'points': numbers[1]};
  } else {
    perMap['$index'] = {'kills': numbers[0], 'points': 0};
  }
  final kills = sum([for (final m in perMap.values) (m as Map)['kills'] as int]);
  final points = type == 'perkill'
      ? kills * ((d['perKill'] ?? 0) as int)
      : sum([for (final m in perMap.values) (m as Map)['points'] as int]);
  await save(
      context,
      () => ref.update({
            'results.$teamId': {'kills': kills, 'points': points, 'maps': perMap},
          }));
}

/// Team ids with results, best first.
List<String> ranking(Map<String, dynamic> d) {
  final results = d['results'] as Map;
  int value(String id, String key) => ((results[id] as Map)[key] ?? 0) as int;
  return results.keys.cast<String>().where((d['teams'] as Map).containsKey).toList()
    ..sort((a, b) {
      final byPoints = value(b, 'points').compareTo(value(a, 'points'));
      return byPoints != 0 ? byPoints : value(b, 'kills').compareTo(value(a, 'kills'));
    });
}

/// Who gets how much.
Map<String, int> payouts(Map<String, dynamic> d) {
  final ids = ranking(d);
  final out = <String, int>{};
  if (typeOf(d) == 'perkill') {
    for (final id in ids) {
      out[id] = ((d['results'] as Map)[id] as Map)['points'] as int;
    }
  } else {
    final prizes = livePrizes(d);
    for (var i = 0; i < ids.length && i < prizes.length; i++) {
      out[ids[i]] = prizes[i];
    }
  }
  out.removeWhere((id, amount) => amount <= 0);
  return out;
}

/// Adds the prizes to the winners' winnings. It can happen only once.
Future<void> payPrizes(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d) async {
  final list = payouts(d);
  final teams = d['teams'] as Map;
  final lines = [
    for (final e in list.entries) '${(teams[e.key] as Map)['name']}: Rs ${e.value}'
  ].join('\n');
  final missing = teams.length - (d['results'] as Map).length;
  if (!await confirm(
          context,
          'Pay these prizes? You cannot undo this.\n\n$lines'
          '${missing > 0 ? '\n\n$missing team(s) have no result yet.' : ''}') ||
      !context.mounted) {
    return;
  }
  final done = await save(
      context,
      () => db.runTransaction((tx) async {
            final fresh = (await tx.get(ref)).data();
            if (fresh == null || fresh['paid'] == true) return;
            final now = payouts(fresh);
            for (final e in now.entries) {
              final user = usersRef.doc(e.key);
              tx.update(user, {'winnings': FieldValue.increment(e.value)});
              tx.set(user.collection('inbox').doc(),
                  message('You won Rs ${e.value} in ${fresh['title']}.'));
            }
            tx.update(ref, {
              'paid': true,
              'paidAt': FieldValue.serverTimestamp(),
              'paidTotal': sum(now.values),
              'collected': ((fresh['fee'] ?? 0) as int) * (fresh['teams'] as Map).length,
            });
          }));
  if (done && context.mounted) say(context, 'Prizes paid.');
}
