// Booking, countdown, next match, earnings, weekly prize, payment settings, brackets.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide sum;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'challenges.dart';
import 'extras.dart';
import 'main.dart';
import 'rooms.dart';

DateTime? startOf(Map<String, dynamic> d) => (d['startAt'] as Timestamp?)?.toDate();

// ---------- Countdown ----------

class Countdown extends StatefulWidget {
  const Countdown(this.start, {super.key, this.size = 20});
  final DateTime start;
  final double size;
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.start.difference(DateTime.now());
    final minutes = (left.inSeconds / 60).ceil();
    final text = left.isNegative
        ? 'STARTED'
        : minutes >= 1440
            ? 'STARTS IN ${minutes ~/ 1440}d ${(minutes % 1440) ~/ 60}h'
            : minutes >= 60
                ? 'STARTS IN ${minutes ~/ 60}h ${minutes % 60}m'
                : 'STARTS IN $minutes min';
    return Text(text,
        style: TextStyle(
            fontSize: widget.size,
            fontWeight: FontWeight.w900,
            color: left.isNegative ? red : green));
  }
}

// ---------- Booking, cancelling and the waiting list ----------

/// Shows the rules. The player must accept them to book.
Future<bool> acceptRules(BuildContext context, Map<String, dynamic> d) async {
  var rules = '';
  try {
    rules = ((await contentRef('rules').get()).data()?['text'] ?? '') as String;
  } on FirebaseException {
    rules = '';
  }
  final text = [rules, (d['note'] ?? '') as String].where((s) => s.isNotEmpty).join('\n\n');
  if (text.isEmpty) return true;
  if (!context.mounted) return false;
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: panel,
      title: const Text('Rules'),
      content: SingleChildScrollView(child: Text(text)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(dialog, true), child: const Text('I accept')),
      ],
    ),
  );
  return accepted ?? false;
}

Future<void> bookRoom(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d, String uid) async {
  if (!await acceptRules(context, d) || !context.mounted) return;
  final teams = d['teams'] as Map;
  final fee = (d['fee'] ?? 0) as int;
  final size = teamSizeOf(d);
  final userRef = usersRef.doc(uid);
  Map? squad;
  try {
    squad = (await userRef.get()).data()?['squad'] as Map?;
  } on FirebaseException {
    squad = null;
  }
  if (!context.mounted) return;
  // The saved squad fills the boxes, so booking again takes one tap.
  final igns = ((squad?['igns'] ?? []) as List).cast<String>();
  String ign(int i) => i < igns.length ? igns[i] : '';
  final entered = await askFields(
      context,
      fee == 0 ? 'Book a slot' : 'Book for $fee points',
      size == 1
          ? ['Your IGN']
          : ['Team name', for (var i = 1; i <= size; i++) 'Player $i IGN'],
      initial: size == 1
          ? [ign(0)]
          : ['${squad?['name'] ?? ''}', for (var i = 0; i < size; i++) ign(i)]);
  if (entered == null || !context.mounted) return;
  // A solo player's team name is their own game name.
  final v = size == 1 ? [entered[0], entered[0]] : entered;
  if (teams.values.any((t) => (t['name'] as String).toLowerCase() == v[0].toLowerCase())) {
    say(context, 'That team name is taken.');
    return;
  }
  if (v.sublist(1).toSet().length != size) {
    say(context, 'Each player needs a different IGN.');
    return;
  }
  var booked = false;
  await save(context, () async {
    final wallet = (await userRef.get()).data();
    // Free points are used first, but not in rooms with money prizes.
    final free = !cashOf(d) && fee > 0 && ((wallet?['bonus'] ?? 0) as int) >= fee;
    final balance = (wallet?[free ? 'bonus' : 'points'] ?? 0) as int;
    if (balance < fee) {
      if (context.mounted) say(context, 'Not enough points. Add points in Account.');
      return;
    }
    final batch = db.batch();
    batch.update(ref, {
      'teams.$uid': {
        'name': v[0],
        'igns': v.sublist(1),
        if (free) 'paid': 'bonus',
      },
    });
    if (fee > 0) {
      batch.update(userRef,
          {(free ? 'bonus' : 'points'): FieldValue.increment(-fee), 'lastMatch': ref.id});
    }
    await batch.commit();
    booked = true;
  });
  if (!booked) return;
  // Keep the biggest squad the player typed. A solo booking does not replace it.
  if (size >= igns.length) {
    try {
      await userRef.update({
        'squad': {'name': v[0], 'igns': v.sublist(1)},
      });
    } on FirebaseException {
      // The booking worked. Only the saved squad did not.
    }
  }
}

bool canCancel(Map<String, dynamic> d, String uid) {
  final start = startOf(d);
  final minutes = (d['cancelMins'] ?? 0) as int;
  return start != null &&
      minutes > 0 &&
      d['paid'] != true &&
      (d['teams'] as Map).containsKey(uid) &&
      !(d['results'] as Map).containsKey(uid) &&
      DateTime.now().isBefore(start.subtract(Duration(minutes: minutes)));
}

Future<void> cancelBooking(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> d, String uid) async {
  if (!await confirm(context, 'Cancel your booking?') || !context.mounted) return;
  final fee = (d['fee'] ?? 0) as int;
  final free = ((d['teams'] as Map)[uid] as Map)['paid'] == 'bonus';
  final batch = db.batch();
  batch.update(ref, {'teams.$uid': FieldValue.delete()});
  if (fee > 0) {
    batch.update(usersRef.doc(uid),
        {(free ? 'bonus' : 'points'): FieldValue.increment(fee), 'lastCancel': ref.id});
  }
  if (await save(context, batch.commit) && context.mounted) {
    say(context, fee > 0 ? 'Cancelled. $fee points returned.' : 'Cancelled.');
  }
}

Future<void> setWaiting(BuildContext context, DocumentReference<Map<String, dynamic>> ref,
        String uid, bool join) =>
    save(context, () => ref.update({'waiting.$uid': join ? 'yes' : FieldValue.delete()}));

/// Host sends one message to the players of one room.
Future<void> messageRoom(BuildContext context, Map teams, String title) async {
  final v = await askFields(context, 'Message to this room', ['Message'], lines: 3);
  if (v == null || !context.mounted) return;
  final batch = db.batch();
  for (final uid in teams.keys) {
    batch.set(usersRef.doc(uid as String).collection('inbox').doc(), message('$title: ${v[0]}'));
  }
  if (await save(context, batch.commit) && context.mounted) say(context, 'Sent.');
}

// ---------- Home screen boxes ----------

/// The player's next booked room, and rooms where a waited-for slot is free.
Widget nextMatch(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, String uid,
    void Function(String id) open) {
  final now = DateTime.now();
  final mine = docs.where((doc) {
    final d = doc.data();
    final start = startOf(d);
    return start != null &&
        d['paid'] != true &&
        (d['teams'] as Map).containsKey(uid) &&
        start.isAfter(now.subtract(const Duration(hours: 1)));
  }).toList()
    ..sort((a, b) => startOf(a.data())!.compareTo(startOf(b.data())!));
  final opened = docs.where((doc) {
    final d = doc.data();
    final start = startOf(d);
    return start != null &&
        start.isAfter(now) &&
        ((d['waiting'] ?? {}) as Map).containsKey(uid) &&
        !(d['teams'] as Map).containsKey(uid) &&
        (d['teams'] as Map).length < slotsOf(d);
  }).toList();
  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final doc in opened)
      glowCard(
        edge: gold,
        onTap: () => open(doc.id),
        child: Text('A slot is free now in ${doc.data()['title']} (${doc.data()['time']}). Tap to book.',
            style: const TextStyle(color: gold, fontWeight: FontWeight.bold)),
      ),
    if (mine.isNotEmpty)
      glowCard(
        key: ValueKey(mine.first.id),
        edge: green,
        onTap: () => open(mine.first.id),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading('Your next match', size: 15),
          const SizedBox(height: 8),
          Text('${mine.first.data()['title']}  -  ${mine.first.data()['time']}'),
          Text('${mine.first.data()['map']}', style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 6),
          Countdown(startOf(mine.first.data())!, size: 24),
          const SizedBox(height: 6),
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            key: ValueKey(mine.first.id),
            stream: matchesRef.doc(mine.first.id).collection('private').doc('room').snapshots(),
            builder: (context, snap) {
              final room = snap.data?.data();
              if (room == null) return const Text('Room ID and password are not posted yet.');
              return SelectableText('Room ID: ${room['roomId']}\nPassword: ${room['password']}',
                  style: const TextStyle(fontSize: 18, color: gold));
            },
          ),
        ]),
      ),
  ]);
}

/// A message the host keeps at the top of the home screen.
Widget pinnedNotice() => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: contentRef('pin').snapshots(),
      builder: (context, snap) {
        final text = (snap.data?.data()?['text'] ?? '') as String;
        if (text.isEmpty) return const SizedBox();
        return glowCard(
          edge: gold,
          child: Row(children: [
            const Icon(Icons.push_pin, color: gold),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold))),
          ]),
        );
      },
    );

Future<void> editPin(BuildContext context) async {
  var old = '';
  try {
    old = ((await contentRef('pin').get()).data()?['text'] ?? '') as String;
  } on FirebaseException {
    old = '';
  }
  if (!context.mounted) return;
  final v = await askFields(context, 'Pinned message (empty removes it)', ['Message'],
      lines: 3, initial: [old], optional: {0});
  if (v == null || !context.mounted) return;
  await save(context, () => contentRef('pin').set({'text': v[0]}));
}

// ---------- Payment numbers and deposit bonus ----------

Future<void> editPayment(BuildContext context) async {
  Map<String, dynamic>? old;
  try {
    old = (await contentRef('pay').get()).data();
  } on FirebaseException {
    old = null;
  }
  if (!context.mounted) return;
  final v = await askFields(
      context,
      'Payment settings',
      ['eSewa number', 'Khalti number', 'Bonus when a deposit is at least (Rs)', 'Free points given'],
      initial: [
        '${old?['esewa'] ?? ''}',
        '${old?['khalti'] ?? ''}',
        '${old?['bonusMin'] ?? 0}',
        '${old?['bonusPoints'] ?? 0}',
      ],
      optional: {0, 1});
  if (v == null || !context.mounted) return;
  final min = int.tryParse(v[2]);
  final points = int.tryParse(v[3]);
  if (min == null || points == null || min < 0 || points < 0) {
    say(context, 'Enter whole numbers for the bonus.');
    return;
  }
  final done = await save(
      context,
      () => contentRef('pay')
          .set({'esewa': v[0], 'khalti': v[1], 'bonusMin': min, 'bonusPoints': points}));
  if (done && context.mounted) say(context, 'Saved.');
}

/// The numbers to pay, with copy buttons, and the deposit bonus.
Widget paymentInfo() => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: contentRef('pay').snapshots(),
      builder: (context, snap) {
        final d = snap.data?.data();
        if (d == null) return const SizedBox();
        final min = (d['bonusMin'] ?? 0) as int;
        final points = (d['bonusPoints'] ?? 0) as int;
        return Column(children: [
          for (final e in {'eSewa': d['esewa'], 'Khalti': d['khalti']}.entries)
            if ('${e.value ?? ''}'.isNotEmpty)
              ListTile(
                title: Text('${e.key}: ${e.value}'),
                trailing: const Icon(Icons.copy, color: blue),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: '${e.value}'));
                  say(context, '${e.key} number copied.');
                },
              ),
          if (min > 0 && points > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text('Pay Rs $min or more and get $points free points.',
                  style: const TextStyle(color: green, fontWeight: FontWeight.bold)),
            ),
        ]);
      },
    );

// ---------- Host: daily earnings ----------

class Day {
  int moneyIn = 0;
  int withdrawn = 0;
  int prizes = 0;
  int share = 0;
}

class EarningsPage extends StatelessWidget {
  const EarningsPage({super.key});

  Future<List<(DateTime, Day)>> load() async {
    final now = DateTime.now();
    final days = [
      for (var i = 0; i < 14; i++) (DateTime(now.year, now.month, now.day - i), Day())
    ];
    final byKey = {for (final item in days) dayKey(item.$1): item.$2};
    Day? dayOf(Object? time) => time is Timestamp ? byKey[dayKey(time.toDate())] : null;

    final requests = await requestsRef.where('status', isEqualTo: 'approved').get();
    for (final doc in requests.docs) {
      final d = doc.data();
      final day = dayOf(d['doneAt'] ?? d['createdAt']);
      if (day == null) continue;
      if (d['type'] == 'deposit') {
        day.moneyIn += (d['amount'] ?? 0) as int;
      } else {
        day.withdrawn += (d['amount'] ?? 0) as int;
      }
    }
    final since = Timestamp.fromDate(DateTime(now.year, now.month, now.day - 75));
    final matches = await matchesRef.where('startAt', isGreaterThanOrEqualTo: since).get();
    for (final doc in matches.docs) {
      final d = doc.data();
      if (d['paid'] == true) {
        final day = dayOf(d['paidAt']);
        if (day == null) continue;
        final prizes = (d['paidTotal'] ?? 0) as int;
        day.prizes += prizes;
        // Rooms paid before this update did not save the money collected.
        if (d['collected'] != null) day.share += (d['collected'] as int) - prizes;
      } else if (!cashOf(d) &&
          typeOf(d) == 'scrim' &&
          startOf(d)!.isBefore(now)) {
        // A points match: all entry paid with real points is the app's.
        final paid =
            (d['teams'] as Map).values.where((t) => (t as Map)['paid'] != 'bonus').length;
        dayOf(d['startAt'])?.share += paid * ((d['fee'] ?? 0) as int);
      }
    }
    final challenges = await challengesRef.where('status', isEqualTo: 'done').get();
    for (final doc in challenges.docs) {
      final d = doc.data();
      final day = dayOf(d['roomAt'] ?? d['createdAt']);
      if (day == null) continue;
      final fee = (d['fee'] ?? 0) as int;
      final prize = fee * 2 * 9 ~/ 10;
      day.prizes += prize;
      day.share += fee * 2 - prize;
    }
    return days;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Earnings', size: 18)),
        body: FutureBuilder<List<(DateTime, Day)>>(
          future: load(),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final days = snap.data!;
            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('App share in the last 14 days: Rs ${sum([for (final d in days) d.$2.share])}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: gold)),
              const SizedBox(height: 12),
              for (final item in days)
                glowCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    heading('${item.$1.day}/${item.$1.month}', size: 15),
                    const SizedBox(height: 6),
                    Text('Deposits: Rs ${item.$2.moneyIn}\n'
                        'Withdrawals paid: Rs ${item.$2.withdrawn}\n'
                        'Prizes given: Rs ${item.$2.prizes}'),
                    Text('App share: Rs ${item.$2.share}',
                        style: const TextStyle(color: green, fontWeight: FontWeight.bold)),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// ---------- Host: weekly top 3 prize ----------

class WeeklyPrizePage extends StatefulWidget {
  const WeeklyPrizePage({super.key});
  @override
  State<WeeklyPrizePage> createState() => _WeeklyPrizePageState();
}

class _WeeklyPrizePageState extends State<WeeklyPrizePage> {
  final stats = loadStats(week: true);

  Future<void> give(List<Stats> top) async {
    final v = await askFields(context, 'Prize in Rs for each winner',
        [for (var i = 0; i < top.length; i++) '${i + 1}. ${top[i].name}'],
        numbers: true);
    if (v == null || !mounted) return;
    final amounts = [for (final s in v) int.tryParse(s) ?? -1];
    if (amounts.any((a) => a < 0)) {
      say(context, 'Enter whole numbers.');
      return;
    }
    if (!await confirm(context, 'Give these prizes now? Only once each week.') || !mounted) {
      return;
    }
    final week = dayKey(weekStart());
    var already = false;
    final done = await save(
        context,
        () => db.runTransaction((tx) async {
              final ref = contentRef('weekly');
              already = (await tx.get(ref)).data()?['week'] == week;
              if (already) return;
              for (var i = 0; i < top.length; i++) {
                if (amounts[i] == 0) continue;
                final user = usersRef.doc(top[i].uid);
                tx.update(user, {'winnings': FieldValue.increment(amounts[i])});
                tx.set(user.collection('inbox').doc(),
                    message('Weekly top ${i + 1}: you won Rs ${amounts[i]}.'));
              }
              tx.set(ref, {'week': week});
            }));
    if (done && mounted) {
      say(context, already ? 'This week is already paid.' : 'Weekly prizes given.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Weekly prize', size: 18)),
        body: FutureBuilder<Map<String, Stats>>(
          future: stats,
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final list = snap.data!.values.toList()
              ..sort((a, b) =>
                  a.wins != b.wins ? b.wins.compareTo(a.wins) : b.kills.compareTo(a.kills));
            final top = list.take(3).toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('This week starts on Monday. Give the prizes on Sunday night.'),
              const SizedBox(height: 12),
              if (top.isEmpty) const Text('No results this week.'),
              for (var i = 0; i < top.length; i++)
                glowCard(
                  edge: i == 0 ? gold : Colors.white12,
                  child: Text(
                      '${i + 1}. ${top[i].name}  -  ${top[i].wins} wins, ${top[i].kills} kills'),
                ),
              if (top.isNotEmpty) bigButton('GIVE PRIZES', () => give(top), color: green),
            ]);
          },
        ),
      );
}

// ---------- Knockout brackets ----------

CollectionReference<Map<String, dynamic>> get bracketsRef => db.collection('brackets');

/// Makes the list 4, 8, 16 or 32 long. A team next to BYE goes through for free.
List<String> seeded(List<String> teams) {
  var size = 2;
  while (size < teams.length) {
    size *= 2;
  }
  final byes = size - teams.length;
  final out = <String>[];
  var next = 0;
  for (var m = 0; m < size ~/ 2; m++) {
    out.add(teams[next++]);
    out.add(m < byes ? 'BYE' : teams[next++]);
  }
  return out;
}

/// The team on one side of a match, or null if it is not decided yet.
String? sideOf(Map<String, dynamic> d, int round, int match, int side) {
  final names = (d['names'] as List).cast<String>();
  return round == 0 ? names[match * 2 + side] : winnerOf(d, round - 1, match * 2 + side);
}

String? winnerOf(Map<String, dynamic> d, int round, int match) {
  final a = sideOf(d, round, match, 0);
  final b = sideOf(d, round, match, 1);
  if (a == 'BYE') return b;
  if (b == 'BYE') return a;
  final w = (d['winners'] as Map)['${round}_$match'] as String?;
  return w != null && (w == a || w == b) ? w : null;
}

class BracketsPage extends StatelessWidget {
  const BracketsPage(this.isHost, {super.key});
  final bool isHost;

  Future<void> create(BuildContext context) async {
    final v = await askFields(
        context, 'New tournament', ['Name', 'Team names, one on each line'],
        lines: 8);
    if (v == null || !context.mounted) return;
    final teams =
        v[1].split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (teams.length < 2 || teams.length > 32 || teams.toSet().length != teams.length) {
      say(context, 'Enter 2 to 32 different team names.');
      return;
    }
    await save(
        context,
        () => bracketsRef.add({
              'title': v[0],
              'names': seeded(teams),
              'winners': {},
              'createdAt': FieldValue.serverTimestamp(),
            }));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Tournaments', size: 18)),
        floatingActionButton: isHost
            ? FloatingActionButton.extended(
                onPressed: () => create(context),
                icon: const Icon(Icons.add),
                label: const Text('Tournament'))
            : null,
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: bracketsRef.orderBy('createdAt', descending: true).limit(30).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (snap.data!.docs.isEmpty) const Text('No tournaments yet.'),
              for (final doc in snap.data!.docs)
                glowCard(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => BracketPage(doc.id, isHost))),
                  child: Row(children: [
                    const Icon(Icons.account_tree, color: gold),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${doc.data()['title']}')),
                    if (isHost)
                      IconButton(
                          icon: const Icon(Icons.delete_outline, color: red),
                          onPressed: () async {
                            if (await confirm(context, 'Delete this tournament?') &&
                                context.mounted) {
                              await save(context, doc.reference.delete);
                            }
                          }),
                  ]),
                ),
            ]);
          },
        ),
      );
}

class BracketPage extends StatelessWidget {
  const BracketPage(this.id, this.isHost, {super.key});
  final String id;
  final bool isHost;

  Future<void> choose(
      BuildContext context, int round, int match, String a, String b) async {
    final winner = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        backgroundColor: panel,
        title: const Text('Who won?'),
        children: [
          for (final name in [a, b])
            SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, name), child: Text(name)),
        ],
      ),
    );
    if (winner == null || !context.mounted) return;
    await save(
        context, () => bracketsRef.doc(id).update({'winners.${round}_$match': winner}));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Tournament', size: 18)),
        body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: bracketsRef.doc(id).snapshots(),
          builder: (context, snap) {
            final d = snap.data?.data();
            if (d == null) return const Center(child: CircularProgressIndicator());
            final size = (d['names'] as List).length;
            final rounds = size.bitLength - 1;
            final champion = winnerOf(d, rounds - 1, 0);
            final children = <Widget>[heading('${d['title']}'), const SizedBox(height: 12)];
            if (champion != null) {
              children.add(glowCard(
                  edge: gold,
                  child: Text('Champion: $champion',
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w900, color: gold))));
            }
            for (var r = 0; r < rounds; r++) {
              children.add(Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(r == rounds - 1 ? 'FINAL' : 'ROUND ${r + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold))));
              for (var m = 0; m < size >> (r + 1); m++) {
                final a = sideOf(d, r, m, 0);
                final b = sideOf(d, r, m, 1);
                final won = winnerOf(d, r, m);
                final playable = a != null && b != null && a != 'BYE' && b != 'BYE';
                children.add(glowCard(
                  onTap: isHost && playable ? () => choose(context, r, m, a!, b!) : null,
                  child: Text('${a ?? '?'}  vs  ${b ?? '?'}'
                      '${won == null ? '' : '\nWinner: $won'}'),
                ));
              }
            }
            return ListView(padding: const EdgeInsets.all(16), children: children);
          },
        ),
      );
}
