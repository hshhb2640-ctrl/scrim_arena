import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'extras.dart';
import 'main.dart';

const minEntry = 5;
const roomMinutes = 7;
const matchMinutes = 40;

/// The winner gets both entry fees minus 10%.
int prizeFor(int fee) => fee * 2 * 9 ~/ 10;

const defaultGuns = [
  'M1887', 'M1014', 'SPAS12', 'MAG-7', 'Charge Buster', 'Trogon', 'MP40', 'MP5', 'UMP', 'P90',
  'Thompson', 'VSS', 'CG15', 'MAC10', 'Bizon', 'AK', 'M4A1', 'Scar', 'Famas', 'Groza', 'XM8',
  'AN94', 'AUG', 'Parafal', 'M14', 'M60', 'M249', 'Gatling', 'SKS', 'SVD', 'Woodpecker', 'AC80',
  'AWM', 'Kar98K', 'M82B', 'Desert Eagle', 'M500', 'USP', 'G18', 'M1873', 'M1917', 'Hand Cannon',
  'M79', 'MGL140', 'Crossbow', 'Pan', 'Katana', 'Machete', 'Bat'
];
// Characters with active skills.
const defaultCharacters = [
  'Alok', 'Chrono', 'K', 'Skyler', 'Wukong', 'Dimitri', 'Tatsuya', 'Homer', 'Iris', 'Santino',
  'Ignis', 'Orion', 'Kassie', 'Ryden', 'Koda', 'Kairos', 'Steffie', 'Xayne', 'Clu', 'A124'
];
// Each kind of proof. The host can add example pictures for every one.
const proofKinds = {
  'win': 'I won the match',
  'nomatch': 'Match did not happen',
  'room': 'Room ID or password is wrong',
  'hack': 'Player used hacks or cheats',
  'banned': 'Player used a banned character skill',
};

CollectionReference<Map<String, dynamic>> get challengesRef => db.collection('challenges');

DateTime? timeOf(Map<String, dynamic> d, String key) => (d[key] as Timestamp?)?.toDate();

/// Time left, counting from a server time. Null while the server time is not known yet.
Duration? timeLeft(Map<String, dynamic> d, String key, int minutes) =>
    timeOf(d, key)?.add(Duration(minutes: minutes)).difference(DateTime.now());

String clock(Duration t) => t.isNegative
    ? '00:00'
    : '${t.inMinutes.toString().padLeft(2, '0')}:${(t.inSeconds % 60).toString().padLeft(2, '0')}';

String statusText(String status) => switch (status) {
      'open' => 'OPEN',
      'joined' => 'WAITING FOR ROOM',
      'playing' => 'PLAYING',
      'claimed' => 'WIN CLAIMED',
      'disputed' => 'HOST CHECKING',
      'done' => 'FINISHED',
      _ => 'CANCELLED',
    };

/// Tells a player when one of their challenges changes, while the app is open.
StreamSubscription<dynamic> watchChallenges(String uid, void Function(String) tell) =>
    challengesRef.where('players', arrayContains: uid).snapshots().listen((s) {
      for (final change in s.docChanges) {
        if (change.type != DocumentChangeType.modified) continue;
        final d = change.doc.data();
        if (d == null || change.doc.metadata.hasPendingWrites) continue;
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.vibrate();
        tell('${d['mode']} challenge: ${statusText(d['status'])}. Open Challenges.');
      }
    }, onError: (_) {});

/// Cancels a challenge and gives the entry fee back to everyone who paid.
Future<void> refundAll(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> d) {
  final batch = db.batch();
  batch.update(ref, {'status': 'cancelled'});
  for (final uid in d['players'] as List) {
    batch.update(usersRef.doc(uid as String),
        {'points': FieldValue.increment(d['fee'] as int), 'lastPay': ref.id});
  }
  return batch.commit();
}

/// Ends a challenge and pays the winner.
Future<void> payWinner(
    DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> d, String winner) {
  final batch = db.batch();
  batch.update(ref, {'status': 'done', 'winnerUid': winner});
  batch.update(usersRef.doc(winner),
      {'winnings': FieldValue.increment(prizeFor(d['fee'] as int)), 'lastPay': ref.id});
  return batch.commit();
}

final _cancelling = <String>{};

/// If the room maker was too slow, the players' own app cancels the challenge.
void cancelIfLate(DocumentSnapshot<Map<String, dynamic>> doc, String uid) {
  final d = doc.data();
  if (d == null || d['status'] != 'joined' || !(d['players'] as List).contains(uid)) return;
  final left = timeLeft(d, 'joinedAt', roomMinutes);
  // A few extra seconds, in case the phone clock is a little fast.
  if (left == null || left.inSeconds > -5 || !_cancelling.add(doc.id)) return;
  refundAll(doc.reference, d)
      .catchError((Object _) {})
      .whenComplete(() => _cancelling.remove(doc.id));
}

/// Makes sure the player saved a game name and Free Fire UID.
Future<Map<String, String>?> identity(BuildContext context, String uid,
    {bool edit = false}) async {
  final data = (await usersRef.doc(uid).get()).data() ?? {};
  final ign = (data['ign'] ?? '') as String;
  final ff = (data['ffuid'] ?? '') as String;
  if (!edit && ign.isNotEmpty && ff.isNotEmpty) return {'ign': ign, 'ffuid': ff};
  if (!context.mounted) return null;
  final v = await askFields(context, 'Free Fire identity', ['Game name', 'Free Fire UID'],
      initial: [ign, ff]);
  if (v == null || !context.mounted) return null;
  if (int.tryParse(v[1]) == null || v[1].length < 6) {
    say(context, 'The UID is numbers only.');
    return null;
  }
  final saved =
      await save(context, () => usersRef.doc(uid).update({'ign': v[0], 'ffuid': v[1]}));
  return saved ? {'ign': v[0], 'ffuid': v[1]} : null;
}

Future<bool> enoughPoints(BuildContext context, String uid, int fee) async {
  final have = ((await usersRef.doc(uid).get()).data()?['points'] ?? 0) as int;
  if (have >= fee) return true;
  if (context.mounted) say(context, 'Not enough points. Add points in My account.');
  return false;
}

class ChallengesPage extends StatefulWidget {
  const ChallengesPage(this.uid, this.isHost, {super.key});
  final String uid;
  final bool isHost;
  @override
  State<ChallengesPage> createState() => _ChallengesPageState();
}

class _ChallengesPageState extends State<ChallengesPage> {
  late final openStream =
      challengesRef.orderBy('createdAt', descending: true).limit(60).snapshots();
  late final mineStream =
      challengesRef.where('players', arrayContains: widget.uid).snapshots();
  late final reviewStream = challengesRef
      .where('status', whereIn: ['playing', 'claimed', 'disputed']).snapshots();

  Widget list(Stream<QuerySnapshot<Map<String, dynamic>>> stream, String empty,
          bool Function(Map<String, dynamic>) keep) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load challenges.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          for (final doc in snap.data!.docs) {
            cancelIfLate(doc, widget.uid);
          }
          final docs = snap.data!.docs.where((doc) => keep(doc.data())).toList()
            ..sort((a, b) => (timeOf(b.data(), 'createdAt') ?? DateTime.now())
                .compareTo(timeOf(a.data(), 'createdAt') ?? DateTime.now()));
          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 90), children: [
            if (docs.isEmpty) Text(empty),
            for (final doc in docs) card(doc),
          ]);
        },
      );

  Widget card(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final fee = d['fee'] as int;
    return glowCard(
      edge: d['status'] == 'open' ? green : Colors.white12,
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => ChallengePage(doc.id, widget.uid, widget.isHost))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        heading('${d['mode']}  ${d['size']}v${d['size']}', size: 17),
        const SizedBox(height: 4),
        Text('${d['makerName']}  vs  ${d['joinerName'] ?? 'Waiting'}',
            style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          tag(statusText(d['status']), d['status'] == 'open' ? green : blue),
          tag('ENTRY $fee', gold),
          tag('WIN ${prizeFor(fee)}', orange),
          if (d['headshot'] == true) tag('HEADSHOT', red),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: widget.isHost ? 3 : 2,
        child: Scaffold(
          appBar: AppBar(
            title: heading('Challenges', size: 18),
            actions: [
              IconButton(
                  tooltip: 'My Free Fire identity',
                  icon: const Icon(Icons.badge, color: gold),
                  onPressed: () => identity(context, widget.uid, edit: true)),
              if (widget.isHost)
                IconButton(
                    tooltip: 'Challenge settings',
                    icon: const Icon(Icons.settings),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const ChallengeSettings()))),
            ],
            bottom: TabBar(tabs: [
              const Tab(text: 'OPEN'),
              const Tab(text: 'MINE'),
              if (widget.isHost) const Tab(text: 'CHECK'),
            ]),
          ),
          body: TabBarView(children: [
            list(openStream, 'No open challenges. Create one.', (d) => d['status'] == 'open'),
            list(mineStream, 'You have no challenges yet.', (d) => true),
            if (widget.isHost) list(reviewStream, 'Nothing to check.', (d) => true),
          ]),
          floatingActionButton: FloatingActionButton.extended(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => CreateChallenge(widget.uid))),
              icon: const Icon(Icons.add),
              label: const Text('Create')),
        ),
      );
}

class CreateChallenge extends StatefulWidget {
  const CreateChallenge(this.uid, {super.key});
  final String uid;
  @override
  State<CreateChallenge> createState() => _CreateChallengeState();
}

class _CreateChallengeState extends State<CreateChallenge> {
  String mode = 'Clash Squad';
  int size = 4;
  int rounds = 7;
  bool throwable = true;
  bool skill = true;
  bool gunAttribute = true;
  bool headshot = false;
  bool busy = false;
  String feeText = '$minEntry';
  final guns = <String>{};
  final characters = <String>{};
  List<String> gunList = defaultGuns;
  List<String> characterList = defaultCharacters;

  @override
  void initState() {
    super.initState();
    contentRef('challenge').get().then((s) {
      final g = (s.data()?['guns'] as List?)?.cast<String>();
      final c = (s.data()?['characters'] as List?)?.cast<String>();
      if (!mounted) return;
      setState(() {
        if (g != null && g.isNotEmpty) gunList = g;
        if (c != null && c.isNotEmpty) characterList = c;
      });
    }).catchError((Object _) {});
  }

  Widget choice<T>(String label, List<T> values, T selected, String Function(T) text,
          void Function(T) pick) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 14),
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 8, children: [
          for (final v in values)
            ChoiceChip(
                label: Text(text(v)),
                selected: v == selected,
                onSelected: (_) => setState(() => pick(v))),
        ]),
      ]);

  Widget yesNo(String label, bool value, void Function(bool) pick) =>
      choice<bool>(label, const [true, false], value, (v) => v ? 'Yes' : 'No', pick);

  Widget many(String label, List<String> values, Set<String> picked) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 14),
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        Wrap(spacing: 6, children: [
          for (final v in values)
            FilterChip(
                label: Text(v),
                selected: picked.contains(v),
                onSelected: (yes) => setState(() => yes ? picked.add(v) : picked.remove(v))),
        ]),
      ]);

  Future<void> create() async {
    final fee = int.tryParse(feeText);
    if (fee == null || fee < minEntry || fee > 10000) {
      say(context, 'Entry fee must be from $minEntry to 10000.');
      return;
    }
    setState(() => busy = true);
    await save(context, () async {
      final me = await identity(context, widget.uid);
      if (me == null || !mounted) return;
      if (!await enoughPoints(context, widget.uid, fee) || !mounted) return;
      if (!await confirm(context, 'Create challenge and pay $fee points?')) return;
      final ref = challengesRef.doc();
      final batch = db.batch();
      batch.set(ref, {
        'makerUid': widget.uid,
        'makerName': me['ign'],
        'makerFf': me['ffuid'],
        'joinerUid': '',
        'winnerUid': '',
        'players': [widget.uid],
        'status': 'open',
        'mode': mode,
        'size': size,
        'fee': fee,
        'rounds': rounds,
        'throwable': throwable,
        'skill': skill,
        'gunAttribute': gunAttribute,
        'headshot': headshot,
        'guns': guns.toList(),
        'characters': skill ? characters.toList() : <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.update(usersRef.doc(widget.uid),
          {'points': FieldValue.increment(-fee), 'lastChallenge': ref.id});
      await batch.commit();
      if (mounted) Navigator.pop(context);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final fee = int.tryParse(feeText) ?? 0;
    return Scaffold(
      appBar: AppBar(title: heading('Create challenge', size: 18)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        choice<String>('Room type', const ['Clash Squad', 'Lone Wolf'], mode, (v) => v, (v) {
          mode = v;
          if (mode == 'Lone Wolf' && size > 2) size = 1;
        }),
        choice<int>('Team', mode == 'Lone Wolf' ? const [1, 2] : const [1, 2, 3, 4], size,
            (v) => '${v}v$v', (v) => size = v),
        choice<int>('Rounds', const [7, 13], rounds, (v) => '$v', (v) => rounds = v),
        yesNo('Throwable limit', throwable, (v) => throwable = v),
        yesNo('Gun attribute', gunAttribute, (v) => gunAttribute = v),
        yesNo('Headshot only', headshot, (v) => headshot = v),
        yesNo('Character skill', skill, (v) => skill = v),
        if (skill) many('Allowed characters (choose none = all)', characterList, characters),
        many('Allowed guns (choose none = all)', gunList, guns),
        const SizedBox(height: 14),
        TextFormField(
            initialValue: feeText,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Entry fee (minimum $minEntry)'),
            onChanged: (v) => setState(() => feeText = v.trim())),
        const SizedBox(height: 8),
        Text('Winner gets ${prizeFor(fee)} (both entries minus 10%).',
            style: const TextStyle(color: gold)),
        const SizedBox(height: 16),
        bigButton('CREATE', busy ? null : create, color: green),
      ]),
    );
  }
}

class ChallengePage extends StatefulWidget {
  const ChallengePage(this.id, this.uid, this.isHost, {super.key});
  final String id, uid;
  final bool isHost;
  @override
  State<ChallengePage> createState() => _ChallengePageState();
}

class _ChallengePageState extends State<ChallengePage> {
  late final ref = challengesRef.doc(widget.id);
  late final stream = ref.snapshots(includeMetadataChanges: true);
  DocumentSnapshot<Map<String, dynamic>>? latest;
  late final Timer timer;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (latest != null) cancelIfLate(latest!, widget.uid);
      setState(() {});
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    await save(context, action);
    if (mounted) setState(() => busy = false);
  }

  Future<void> join(Map<String, dynamic> d) async {
    final fee = d['fee'] as int;
    final me = await identity(context, widget.uid);
    if (me == null || !mounted) return;
    if (!await enoughPoints(context, widget.uid, fee) || !mounted) return;
    if (!await confirm(context, 'Join and pay $fee points?')) return;
    final batch = db.batch();
    batch.update(ref, {
      'status': 'joined',
      'joinerUid': widget.uid,
      'joinerName': me['ign'],
      'joinerFf': me['ffuid'],
      'joinedAt': FieldValue.serverTimestamp(),
      'players': [d['makerUid'], widget.uid],
    });
    batch.update(usersRef.doc(widget.uid),
        {'points': FieldValue.increment(-fee), 'lastChallenge': ref.id});
    await batch.commit();
  }

  Future<void> postRoom() async {
    final v = await askFields(context, 'Room details', ['Room ID', 'Password']);
    if (v == null || !mounted) return;
    final batch = db.batch();
    batch.set(ref.collection('private').doc('room'), {'roomId': v[0], 'password': v[1]});
    batch.update(ref, {'status': 'playing', 'roomAt': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  Future<void> lost(Map<String, dynamic> d) async {
    final other = (d['players'] as List).firstWhere((p) => p != widget.uid) as String;
    if (!await confirm(context, 'You lost? The other player will be paid now.')) return;
    await payWinner(ref, d, other);
  }

  void proof(Map<String, dynamic> d, String kind) => Navigator.push(context,
      MaterialPageRoute(builder: (_) => ProofPage(widget.id, widget.uid, kind, d['status'])));

  Future<void> chooseReport(Map<String, dynamic> d) async {
    final kind = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        backgroundColor: panel,
        title: const Text('What is the problem?'),
        children: [
          for (final e in proofKinds.entries)
            if (e.key != 'win')
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialog, e.key), child: Text(e.value)),
        ],
      ),
    );
    if (kind != null && mounted) proof(d, kind);
  }

  Widget player(String role, String? name, String? ff, String? uid) => glowCard(
        onTap: uid == null
            ? null
            : () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ProfilePage(uid))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(role, style: const TextStyle(color: Colors.white60)),
              Text(name ?? 'Waiting',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              if (ff != null) Text('UID: $ff'),
            ]),
          ),
          if (ff != null)
            IconButton(
                icon: const Icon(Icons.copy, color: blue),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ff));
                  say(context, 'UID copied.');
                }),
        ]),
      );

  Widget rules(Map<String, dynamic> d) {
    String yes(String key) => d[key] == true ? 'Yes' : 'No';
    final guns = (d['guns'] as List).join(', ');
    final characters = (d['characters'] as List).join(', ');
    return glowCard(
      child: Text('Rounds: ${d['rounds']}\n'
          'Throwable limit: ${yes('throwable')}\n'
          'Gun attribute: ${yes('gunAttribute')}\n'
          'Headshot only: ${yes('headshot')}\n'
          'Character skill: ${yes('skill')}\n'
          '${d['skill'] == true ? 'Allowed characters: ${characters.isEmpty ? 'All' : characters}\n' : ''}'
          'Allowed guns: ${guns.isEmpty ? 'All' : guns}'),
    );
  }

  Widget room() => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.collection('private').doc('room').snapshots(),
        builder: (context, snap) {
          final r = snap.data?.data();
          if (r == null) return const SizedBox();
          return glowCard(
            edge: blue,
            child: SelectableText('Room ID: ${r['roomId']}\nPassword: ${r['password']}',
                style: const TextStyle(fontSize: 18, color: gold)),
          );
        },
      );

  Widget proofs() => Column(children: [
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: ref.collection('reports').snapshots(),
          builder: (context, snap) => Column(children: [
            for (final r in snap.data?.docs ?? [])
              glowCard(
                edge: red,
                child: Text('${r.data()['name']}: ${proofKinds[r.data()['kind']]}\n'
                    '${r.data()['note']}'),
              ),
          ]),
        ),
        if (widget.isHost)
          OutlinedButton(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => ProofPictures(widget.id))),
              child: const Text('See screenshots')),
      ]);

  Widget hostButtons(Map<String, dynamic> d) {
    Future<void> decide(String question, Future<void> Function() action) async {
      if (!await confirm(context, question)) return;
      await run(action);
    }

    return Column(children: [
      const SizedBox(height: 12),
      heading('Host decision', size: 16),
      const SizedBox(height: 8),
      if ((d['players'] as List).length == 2) ...[
        bigButton('${d['makerName']} WON',
            () => decide('Pay ${d['makerName']}?', () => payWinner(ref, d, d['makerUid'])),
            color: green),
        bigButton('${d['joinerName']} WON',
            () => decide('Pay ${d['joinerName']}?', () => payWinner(ref, d, d['joinerUid'])),
            color: green),
      ],
      bigButton('CANCEL AND REFUND',
          () => decide('Cancel and give entry fees back?', () => refundAll(ref, d)),
          color: red),
    ]);
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          final d = snap.data?.data();
          if (d == null) return const Loading();
          latest = snap.data;
          final status = d['status'] as String;
          final players = d['players'] as List;
          final mine = players.contains(widget.uid);
          final maker = d['makerUid'] == widget.uid;
          final fee = d['fee'] as int;
          final over = status == 'done' || status == 'cancelled';
          final running = ['playing', 'claimed', 'disputed'].contains(status);
          final roomLeft = timeLeft(d, 'joinedAt', roomMinutes);
          final matchLeft = timeLeft(d, 'roomAt', matchMinutes);
          final canSubmit = matchLeft == null || !matchLeft.isNegative;
          // Wait for the server before reading the private room.
          final canSeeRoom =
              (mine || widget.isHost) && running && !snap.data!.metadata.hasPendingWrites;
          return Scaffold(
            appBar: AppBar(
              title: heading('${d['mode']} ${d['size']}v${d['size']}', size: 18),
              actions: [
                IconButton(
                    icon: const Icon(Icons.share, color: blue),
                    onPressed: () => share(context,
                        '${d['makerName']} is waiting for a ${d['mode']} ${d['size']}v${d['size']} challenge on Nepal Scrim Arena. $websiteUrl')),
              ],
            ),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 8, runSpacing: 6, children: [
                tag(statusText(status), blue),
                tag('ENTRY $fee', gold),
                tag('WIN ${prizeFor(fee)}', orange),
              ]),
              const SizedBox(height: 12),
              player('Room maker', d['makerName'], d['makerFf'], d['makerUid']),
              player('Opponent', d['joinerName'], d['joinerFf'],
                  players.length == 2 ? d['joinerUid'] : null),
              rules(d),
              if (status == 'open' && !mine)
                bigButton('JOIN ($fee points)', busy ? null : () => run(() => join(d)),
                    color: green),
              if (status == 'open' && maker) ...[
                const Text('Waiting for a player to join. Keep the app open.'),
                const SizedBox(height: 8),
                bigButton(
                    'CANCEL AND GET POINTS BACK', busy ? null : () => run(() => refundAll(ref, d)),
                    color: red),
              ],
              if (status == 'joined') ...[
                Text('Room must be given in: ${roomLeft == null ? '...' : clock(roomLeft)}',
                    style: const TextStyle(fontSize: 18, color: gold)),
                const SizedBox(height: 8),
                if (maker)
                  bigButton('GIVE ROOM ID AND PASSWORD', busy ? null : () => run(postRoom))
                else if (mine)
                  const Text('If the room is not given in time, your points come back.'),
              ],
              if (canSeeRoom) room(),
              if (running) ...[
                Text(
                    canSubmit
                        ? 'Time to report: ${matchLeft == null ? '...' : clock(matchLeft)}'
                        : 'Time is over. The host will decide.',
                    style: const TextStyle(fontSize: 18, color: gold)),
                const SizedBox(height: 8),
              ],
              if (running && mine) ...[
                if (canSubmit) ...[
                  bigButton('I WON THE MATCH', () => proof(d, 'win'), color: green),
                  bigButton('REPORT A PROBLEM', () => chooseReport(d), color: blue),
                ],
                bigButton('I LOST THE MATCH', busy ? null : () => run(() => lost(d)), color: red),
              ],
              if (status == 'done')
                Text('Winner: ${d['winnerUid'] == d['makerUid'] ? d['makerName'] : d['joinerName']}',
                    style: const TextStyle(fontSize: 18, color: green)),
              if (status == 'done' && mine)
                RateOpponent(widget.id, widget.uid,
                    players.firstWhere((p) => p != widget.uid) as String),
              if (status == 'cancelled') const Text('Cancelled. Entry fees were returned.'),
              if ((mine || widget.isHost) && (running || status == 'done')) proofs(),
              if (widget.isHost && !over) hostButtons(d),
            ]),
          );
        },
      );
}

/// Sends a win claim or a report, with the screenshots the host asked for.
class ProofPage extends StatefulWidget {
  const ProofPage(this.id, this.uid, this.kind, this.status, {super.key});
  final String id, uid, kind, status;
  @override
  State<ProofPage> createState() => _ProofPageState();
}

class _ProofPageState extends State<ProofPage> {
  List<String>? examples;
  final pictures = <int, String>{};
  String note = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    loadExamples(widget.kind).then((list) {
      if (mounted) setState(() => examples = list);
    }).catchError((Object _) {
      if (mounted) say(context, 'Could not load. Go back and try again.');
    });
  }

  Future<void> send(int needed) async {
    if (pictures.length < needed) {
      say(context, 'Add all $needed screenshots.');
      return;
    }
    setState(() => busy = true);
    final ref = challengesRef.doc(widget.id);
    await save(context, () async {
      final report = ref.collection('reports').doc(widget.uid);
      if ((await report.get()).exists) {
        if (mounted) say(context, 'You already sent one. The host will check it.');
        return;
      }
      for (var i = 0; i < needed; i++) {
        await ref.collection('proofs').doc('${widget.uid}_$i').set(
            {'uid': widget.uid, 'kind': widget.kind, 'n': i, 'image': pictures[i]});
      }
      final me = (await usersRef.doc(widget.uid).get()).data();
      final fresh = (await ref.get()).data()?['status'];
      final batch = db.batch();
      batch.set(report, {
        'name': me?['ign'] ?? 'Player',
        'kind': widget.kind,
        'note': note,
        'createdAt': FieldValue.serverTimestamp(),
      });
      // A first win claim waits for the other player. Anything else goes to the host.
      batch.update(ref,
          {'status': widget.kind == 'win' && fresh == 'playing' ? 'claimed' : 'disputed'});
      await batch.commit();
      if (mounted) {
        say(context, 'Sent.');
        Navigator.pop(context);
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final list = examples;
    if (list == null) return const Loading();
    final needed = list.isEmpty ? 1 : list.length;
    return Scaffold(
      appBar: AppBar(title: heading(proofKinds[widget.kind]!, size: 16)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (var i = 0; i < needed; i++) ...[
          heading('Screenshot ${i + 1}', size: 15),
          const SizedBox(height: 6),
          if (i < list.length) ...[
            const Text('Example (send one like this):', style: TextStyle(color: Colors.white60)),
            Image.memory(base64Decode(list[i]), height: 200, gaplessPlayback: true),
          ],
          if (pictures[i] != null) ...[
            const Text('Yours:', style: TextStyle(color: green)),
            Image.memory(base64Decode(pictures[i]!), height: 200, gaplessPlayback: true),
          ],
          OutlinedButton.icon(
              icon: const Icon(Icons.image),
              label: const Text('Choose screenshot'),
              onPressed: () async {
                final image = await pickImage(context);
                if (image != null && mounted) setState(() => pictures[i] = image);
              }),
          const SizedBox(height: 16),
        ],
        TextField(
            decoration: const InputDecoration(labelText: 'Note (optional)'),
            maxLength: 200,
            onChanged: (v) => note = v.trim()),
        bigButton('SEND', busy ? null : () => send(needed), color: green),
      ]),
    );
  }
}

/// Example pictures the host added for one kind of proof.
Future<List<String>> loadExamples(String kind) async {
  final count =
      ((await contentRef('examples_$kind').get()).data()?['count'] ?? 0) as int;
  return [
    for (var i = 0; i < count; i++)
      ((await contentRef('example_${kind}_$i').get()).data()?['image'] ?? '') as String
  ];
}

class ProofPictures extends StatelessWidget {
  const ProofPictures(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Screenshots', size: 18)),
        body: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            challengesRef.doc(id).get(),
            challengesRef.doc(id).collection('proofs').get(),
          ]),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final d = (snap.data![0] as DocumentSnapshot<Map<String, dynamic>>).data()!;
            final docs = (snap.data![1] as QuerySnapshot<Map<String, dynamic>>).docs;
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (docs.isEmpty) const Text('No screenshots.'),
              for (final doc in docs) ...[
                Text('${doc.data()['uid'] == d['makerUid'] ? d['makerName'] : d['joinerName']}'
                    ' - ${proofKinds[doc.data()['kind']]}'),
                Image.memory(base64Decode(doc.data()['image']), height: 420),
                const SizedBox(height: 16),
              ],
            ]);
          },
        ),
      );
}

/// Host: example screenshots, and the gun and character lists.
class ChallengeSettings extends StatefulWidget {
  const ChallengeSettings({super.key});
  @override
  State<ChallengeSettings> createState() => _ChallengeSettingsState();
}

class _ChallengeSettingsState extends State<ChallengeSettings> {
  Future<void> addExample(String kind, int count) async {
    final image = await pickImage(context);
    if (image == null || !mounted) return;
    final batch = db.batch();
    batch.set(contentRef('example_${kind}_$count'), {'image': image});
    batch.set(contentRef('examples_$kind'), {'count': count + 1});
    await save(context, batch.commit);
  }

  Future<void> editList(String field, String title, List<String> fallback) async {
    await save(context, () async {
      final data = (await contentRef('challenge').get()).data();
      final old = (data?[field] as List?)?.cast<String>() ?? fallback;
      if (!mounted) return;
      final v = await askFields(context, title, ['Names, separated by commas'],
          lines: 8, initial: [old.join(', ')]);
      if (v == null) return;
      final list =
          v[0].split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      await contentRef('challenge').set({field: list}, SetOptions(merge: true));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Challenge settings', size: 16)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          bigButton('EDIT GUN LIST', () => editList('guns', 'Guns', defaultGuns)),
          bigButton('EDIT CHARACTER LIST',
              () => editList('characters', 'Characters', defaultCharacters)),
          const SizedBox(height: 8),
          const Text('Example screenshots. Players must send the same number (at least 1).'),
          const SizedBox(height: 12),
          for (final e in proofKinds.entries)
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: contentRef('examples_${e.key}').snapshots(),
              builder: (context, snap) {
                final count = (snap.data?.data()?['count'] ?? 0) as int;
                return glowCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.value, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text('$count examples'),
                    Wrap(children: [
                      TextButton(
                          onPressed: count >= 4 ? null : () => addExample(e.key, count),
                          child: const Text('Add example')),
                      if (count > 0)
                        TextButton(
                            style: TextButton.styleFrom(foregroundColor: red),
                            onPressed: () => save(context,
                                () => contentRef('examples_${e.key}').set({'count': 0})),
                            child: const Text('Remove all')),
                    ]),
                  ]),
                );
              },
            ),
        ]),
      );
}
