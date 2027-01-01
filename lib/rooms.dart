// Host tools: make many rooms at once, daily rooms, editing, and prizes.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'main.dart';

const allMaps = ['Bermuda', 'Purgatory', 'Kalahari', 'Nextera', 'Solara'];
const typeNames = {'scrim': 'Scrim', 'survival': 'Survival', 'perkill': 'Per Kill'};
const teamNames = {1: 'Solo', 2: 'Duo', 4: 'Squad'};

CollectionReference<Map<String, dynamic>> get schedulesRef => db.collection('schedules');

String typeOf(Map<String, dynamic> d) => (d['type'] ?? 'scrim') as String;
int teamSizeOf(Map<String, dynamic> d) => (d['teamSize'] ?? 4) as int;
int slotsOf(Map<String, dynamic> d) => (d['maxSlots'] ?? maxSlots) as int;

/// A Free Fire room holds 48 players.
int slotsFor(String type, int teamSize) => type == 'scrim' ? 12 : 48 ~/ teamSize;

/// One line that tells players what they can win.
String prizeText(Map<String, dynamic> d) {
  switch (typeOf(d)) {
    case 'perkill':
      return 'Rs ${d['perKill']} for every kill';
    case 'survival':
      final p = (d['prizes'] ?? [0, 0, 0]) as List;
      return '1st Rs ${p[0]}  |  2nd Rs ${p[1]}  |  3rd Rs ${p[2]}';
    default:
      return '';
  }
}

String timeLabel(DateTime t) {
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  return '${t.day}/${t.month} $hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// 3 January 2027 becomes 20270103.
int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

Map<String, dynamic> newMatch(Map<String, dynamic> plan, String map, DateTime start) => {
      'title': '${typeNames[plan['type']]} - $map',
      'time': timeLabel(start),
      'startAt': Timestamp.fromDate(start),
      'map': map,
      'type': plan['type'],
      'teamSize': plan['teamSize'],
      'maxSlots': slotsFor(plan['type'] as String, plan['teamSize'] as int),
      'fee': plan['fee'],
      'perKill': plan['perKill'],
      'prizes': plan['prizes'],
      'note': plan['note'],
      'banner': '',
      'paid': false,
      'teams': {},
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
        for (final minutes in (d['times'] as List).cast<int>()) {
          final start = DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
          if (start.isBefore(now)) continue;
          for (final map in (d['maps'] as List).cast<String>()) {
            tx.set(matchesRef.doc(), newMatch(d, map, start));
          }
        }
        tx.update(plan.reference, {'madeUntil': dayKey(day)});
      });
    }
  }
}

/// Creates many rooms, or edits one room when [match] is given.
class RoomForm extends StatefulWidget {
  const RoomForm({super.key, this.match});
  final DocumentSnapshot<Map<String, dynamic>>? match;
  @override
  State<RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends State<RoomForm> {
  String type = 'scrim';
  int teamSize = 4;
  DateTime date = DateTime.now();
  final times = <int>[];
  final maps = <String>{};
  final title = TextEditingController();
  final fee = TextEditingController(text: '30');
  final perKill = TextEditingController(text: '20');
  final first = TextEditingController(text: '0');
  final second = TextEditingController(text: '0');
  final third = TextEditingController(text: '0');
  final note = TextEditingController();
  bool daily = false;
  bool busy = false;

  Map<String, dynamic>? get old => widget.match?.data();
  bool get editing => widget.match != null;
  // Entry and team size stay fixed once someone has booked.
  bool get booked => editing && (old!['teams'] as Map).isNotEmpty;
  // Prizes stay fixed once results are entered.
  bool get scored => editing && ((old!['results'] as Map).isNotEmpty || old!['paid'] == true);

  @override
  void initState() {
    super.initState();
    final d = old;
    if (d == null) return;
    type = typeOf(d);
    teamSize = teamSizeOf(d);
    final start = (d['startAt'] as Timestamp?)?.toDate() ?? DateTime.now();
    date = start;
    times.add(start.hour * 60 + start.minute);
    maps.add('${d['map']}');
    title.text = '${d['title']}';
    fee.text = '${d['fee'] ?? 0}';
    perKill.text = '${d['perKill'] ?? 0}';
    final prizes = (d['prizes'] ?? [0, 0, 0]) as List;
    first.text = '${prizes[0]}';
    second.text = '${prizes[1]}';
    third.text = '${prizes[2]}';
    note.text = '${d['note'] ?? ''}';
  }

  @override
  void dispose() {
    for (final c in [title, fee, perKill, first, second, third, note]) {
      c.dispose();
    }
    super.dispose();
  }

  int number(TextEditingController c) => int.tryParse(c.text.trim()) ?? -1;

  DateTime at(int minutes) =>
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60);

  Future<void> pickDate() async {
    final now = DateTime.now();
    final day = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: date.isBefore(now) ? date : now,
        lastDate: now.add(const Duration(days: 60)));
    if (day != null && mounted) setState(() => date = day);
  }

  Future<void> pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t == null || !mounted) return;
    setState(() {
      final minutes = t.hour * 60 + t.minute;
      if (editing) times.clear();
      if (!times.contains(minutes)) times.add(minutes);
      times.sort();
    });
  }

  Future<void> submit() async {
    final entry = number(fee);
    final kill = type == 'perkill' ? number(perKill) : 0;
    final prizes = type == 'survival'
        ? [number(first), number(second), number(third)]
        : [0, 0, 0];
    if (times.isEmpty || maps.isEmpty) {
      say(context, 'Choose at least one time and one map.');
      return;
    }
    if (entry < 0 || kill < 0 || prizes.any((p) => p < 0)) {
      say(context, 'Enter whole numbers, 0 or more.');
      return;
    }
    if (!editing && times.any((m) => at(m).isBefore(DateTime.now()))) {
      say(context, 'One of the times has already passed. Change the date or time.');
      return;
    }
    if (times.length * maps.length > 60) {
      say(context, 'That is too many rooms at once. The limit is 60.');
      return;
    }
    final plan = <String, dynamic>{
      'type': type,
      'teamSize': teamSize,
      'fee': entry,
      'perKill': kill,
      'prizes': prizes,
      'note': note.text.trim(),
    };
    setState(() => busy = true);
    final saved = await save(context, () async {
      if (editing) {
        final start = at(times.first);
        final batch = db.batch();
        batch.update(widget.match!.reference, {
          ...plan,
          'title': title.text.trim().isEmpty ? old!['title'] : title.text.trim(),
          'time': timeLabel(start),
          'startAt': Timestamp.fromDate(start),
          'map': maps.first,
          'maxSlots': booked ? slotsOf(old!) : slotsFor(type, teamSize),
        });
        // Tell booked players when the time or map changes.
        if ((old!['startAt'] as Timestamp?)?.toDate() != start || old!['map'] != maps.first) {
          for (final uid in (old!['teams'] as Map).keys) {
            batch.set(
                usersRef.doc(uid as String).collection('inbox').doc(),
                message('${old!['title']} changed: ${timeLabel(start)}, ${maps.first}.',
                    warning: true));
          }
        }
        await batch.commit();
        return;
      }
      final batch = db.batch();
      for (final minutes in times) {
        for (final map in maps) {
          batch.set(matchesRef.doc(), newMatch(plan, map, at(minutes)));
        }
      }
      if (daily) {
        batch.set(schedulesRef.doc(),
            {...plan, 'times': times, 'maps': maps.toList(), 'madeUntil': dayKey(date)});
      }
      await batch.commit();
      if (daily) await makeDailyRooms();
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (saved) {
      say(context, editing ? 'Saved.' : 'Rooms created.');
      Navigator.pop(context);
    }
  }

  Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)));

  Widget field(TextEditingController c, String text, {bool locked = false}) => TextField(
      controller: c,
      enabled: !locked,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: text),
      onChanged: (_) => setState(() {}));

  /// Shows what the host collects and pays when the room is full.
  Widget money() {
    final entry = number(fee);
    if (type == 'scrim' || entry < 0) return const SizedBox();
    final slots = slotsFor(type, teamSize);
    final collected = entry * slots;
    final most = type == 'perkill'
        ? number(perKill) * (slots * teamSize - 1)
        : number(first) + number(second) + number(third);
    final safe = collected * 9 ~/ 10;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
          'Full room: you collect $collected.\nKeeping 10%, you can pay up to $safe.\n'
          'Most you may have to pay: ${most < 0 ? 0 : most}.'
          '${most > safe ? '\nWARNING: this is more than 90%.' : ''}\n'
          'If the room is not full, you collect less.',
          style: TextStyle(color: most > safe ? red : green)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = times.length * maps.length;
    return Scaffold(
      appBar: AppBar(title: heading(editing ? 'Edit room' : 'Create rooms', size: 18)),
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
                        })),
        ]),
        if (type != 'scrim') ...[
          label('Team'),
          Wrap(spacing: 8, children: [
            for (final e in teamNames.entries)
              ChoiceChip(
                  label: Text(e.value),
                  selected: teamSize == e.key,
                  onSelected: booked ? null : (_) => setState(() => teamSize = e.key)),
          ]),
        ],
        label('Date'),
        OutlinedButton.icon(
            onPressed: pickDate,
            icon: const Icon(Icons.calendar_month),
            label: Text('${date.day}/${date.month}/${date.year}')),
        label(editing ? 'Time' : 'Times (add as many as you like)'),
        Wrap(spacing: 8, children: [
          for (final m in times)
            InputChip(
                label: Text(TimeOfDay(hour: m ~/ 60, minute: m % 60).format(context)),
                onDeleted: editing ? null : () => setState(() => times.remove(m))),
          ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(editing ? 'Change time' : 'Add time'),
              onPressed: pickTime),
        ]),
        label(editing ? 'Map' : 'Maps (one room for each map)'),
        Wrap(spacing: 8, children: [
          for (final map in allMaps)
            FilterChip(
                label: Text(map),
                selected: maps.contains(map),
                onSelected: (on) => setState(() {
                      if (editing) maps.clear();
                      if (on || editing) {
                        maps.add(map);
                      } else {
                        maps.remove(map);
                      }
                    })),
        ]),
        if (editing)
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
        field(fee, 'Entry points for each booking (0 = free)', locked: booked),
        if (type == 'perkill') field(perKill, 'Rupees for each kill', locked: scored),
        if (type == 'survival') ...[
          field(first, 'Prize for 1st (Booyah)', locked: scored),
          field(second, 'Prize for 2nd', locked: scored),
          field(third, 'Prize for 3rd', locked: scored),
        ],
        money(),
        TextField(
            controller: note,
            minLines: 1,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Note or match rules (optional)')),
        if (!editing)
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Repeat every day'),
              subtitle: const Text('Same times and maps. Open the app once a day.'),
              value: daily,
              onChanged: (on) => setState(() => daily = on)),
        const SizedBox(height: 12),
        bigButton(
            editing ? 'SAVE' : 'CREATE $count ${count == 1 ? 'ROOM' : 'ROOMS'}',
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
              for (final plan in snap.data!.docs)
                glowCard(
                  child: Row(children: [
                    Expanded(
                      child: Text('${typeNames[plan.data()['type']]}  |  entry ${plan.data()['fee']}\n'
                          '${(plan.data()['times'] as List).cast<int>().map((m) => TimeOfDay(hour: m ~/ 60, minute: m % 60).format(context)).join(', ')}\n'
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

/// Host enters one team's result in a Survival or Per Kill room.
Future<void> setPrizeResult(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d, String teamId, String name) async {
  if (d['paid'] == true) {
    say(context, 'Prizes are already paid.');
    return;
  }
  final survival = typeOf(d) == 'survival';
  final v = await askFields(
      context, name, survival ? ['Position (1 = Booyah)', 'Kills'] : ['Kills'],
      numbers: true);
  if (v == null || !context.mounted) return;
  final position = survival ? int.tryParse(v[0]) : null;
  final kills = int.tryParse(v.last);
  if (kills == null || kills < 0 || (survival && (position == null || position < 1))) {
    say(context, 'Enter whole numbers.');
    return;
  }
  var prize = 0;
  if (survival) {
    final taken = (d['results'] as Map).entries.any((e) =>
        e.key != teamId && position! <= 3 && (e.value as Map)['position'] == position);
    if (taken) {
      say(context, 'Another team already has position $position.');
      return;
    }
    if (position! <= 3) prize = (d['prizes'] as List)[position - 1] as int;
  } else {
    prize = kills * ((d['perKill'] ?? 0) as int);
  }
  await save(
      context,
      () => ref.update({
            'results.$teamId': {
              'kills': kills,
              'points': prize,
              if (survival) 'position': position,
            },
          }));
}

/// Adds the prizes to the winners' winnings. It can happen only once.
Future<void> payPrizes(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d) async {
  var total = 0;
  for (final r in (d['results'] as Map).values) {
    total += ((r as Map)['points'] ?? 0) as int;
  }
  if (!await confirm(context,
          'Pay Rs $total to the winners? Check every result first. You cannot undo this.') ||
      !context.mounted) {
    return;
  }
  final done = await save(
      context,
      () => db.runTransaction((tx) async {
            final fresh = (await tx.get(ref)).data();
            if (fresh == null || fresh['paid'] == true) return;
            final teams = fresh['teams'] as Map;
            for (final entry in (fresh['results'] as Map).entries) {
              final prize = ((entry.value as Map)['points'] ?? 0) as int;
              if (prize <= 0 || !teams.containsKey(entry.key)) continue;
              final user = usersRef.doc(entry.key as String);
              tx.update(user, {'winnings': FieldValue.increment(prize)});
              tx.set(user.collection('inbox').doc(),
                  message('You won Rs $prize in ${fresh['title']}.'));
            }
            tx.update(ref, {'paid': true});
          }));
  if (done && context.mounted) say(context, 'Prizes paid.');
}
