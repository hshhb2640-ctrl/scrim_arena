import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'challenges.dart';
import 'main.dart';

const websiteUrl = 'https://hshhb2640-ctrl.github.io/scrim_arena/';
const checkInPoints = 1;
const referralPoints = 3;

/// True when the player chose Nepali.
bool nepali = false;

const _words = {
  'Matches': 'म्याच',
  'Players': 'खेलाडी',
  'News': 'सूचना',
  'Rules': 'नियम',
  'Account': 'खाता',
  'BOOK SLOT': 'स्लट बुक गर्नुहोस्',
  'SLOT BOOKED': 'स्लट बुक भयो',
  'MATCH FULL': 'म्याच भरियो',
  'CHALLENGES': 'च्यालेन्ज',
  'TOP PLAYERS': 'टप खेलाडी',
  'MY HISTORY': 'मेरो इतिहास',
  'MY PROFILE': 'मेरो प्रोफाइल',
  'FREE POINTS AND REFERRAL': 'फ्री पोइन्ट र रेफरल',
  'Points': 'पोइन्ट',
  'Free points': 'फ्री पोइन्ट',
  'Winnings (Rs)': 'जितेको (रु)',
  'Today\'s matches': 'आजका म्याच',
  'No more matches today.': 'आज अरू म्याच छैन।',
  'Customer service': 'ग्राहक सेवा',
  'Log out': 'लग आउट',
  'HOW TO USE': 'कसरी चलाउने',
};

String tr(String text) => nepali ? (_words[text] ?? text) : text;

void share(BuildContext context, String text) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: panel,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
            leading: const Icon(Icons.chat, color: green),
            title: const Text('Share on WhatsApp'),
            onTap: () async {
              Navigator.pop(sheet);
              try {
                await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
                    mode: LaunchMode.externalApplication);
              } on PlatformException {
                if (context.mounted) say(context, 'Could not open WhatsApp.');
              }
            }),
        ListTile(
            leading: const Icon(Icons.copy, color: blue),
            title: const Text('Copy (for TikTok or Facebook)'),
            onTap: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(sheet);
              say(context, 'Copied.');
            }),
      ]),
    ),
  );
}

// ---------- Stats, worked out from finished challenges and match results ----------

class Stats {
  Stats(this.uid);
  final String uid;
  String name = 'Player';
  int challengeWins = 0;
  int challengesPlayed = 0;
  int matchWins = 0;
  int matchesPlayed = 0;
  int kills = 0;
  int get wins => challengeWins + matchWins;
}

/// Monday 00:00 of this week.
DateTime weekStart() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - (now.weekday - 1));
}

Future<Map<String, Stats>> loadStats({bool week = false}) async {
  final all = <String, Stats>{};
  Stats of(String uid) => all.putIfAbsent(uid, () => Stats(uid));
  bool counts(Map<String, dynamic> d) {
    if (!week) return true;
    final time = timeOf(d, 'startAt') ?? timeOf(d, 'createdAt');
    return time != null && !time.isBefore(weekStart());
  }

  final challenges = await challengesRef.where('status', isEqualTo: 'done').get();
  for (final doc in challenges.docs) {
    final d = doc.data();
    if (!counts(d)) continue;
    for (final uid in (d['players'] as List).cast<String>()) {
      final s = of(uid);
      s.name = (uid == d['makerUid'] ? d['makerName'] : d['joinerName']) ?? s.name;
      s.challengesPlayed++;
      if (uid == d['winnerUid']) s.challengeWins++;
    }
  }
  final matches = await matchesRef.orderBy('createdAt', descending: true).limit(100).get();
  for (final doc in matches.docs) {
    final d = doc.data();
    final results = d['results'] as Map;
    if (!counts(d) || results.isEmpty) continue;
    final teams = d['teams'] as Map;
    int value(String id, String key) => ((results[id] as Map?)?[key] ?? 0) as int;
    final ids = results.keys.cast<String>().where(teams.containsKey).toList()
      ..sort((a, b) {
        final byPoints = value(b, 'points').compareTo(value(a, 'points'));
        return byPoints != 0 ? byPoints : value(b, 'kills').compareTo(value(a, 'kills'));
      });
    for (var i = 0; i < ids.length; i++) {
      final s = of(ids[i]);
      s.name = (teams[ids[i]] as Map)['name'] as String;
      s.matchesPlayed++;
      s.kills += value(ids[i], 'kills');
      if (i == 0) s.matchWins++;
    }
  }
  return all;
}

List<String> badges(Stats s) => [
      if (s.matchesPlayed + s.challengesPlayed >= 1) 'First match',
      if (s.wins >= 1) 'First win',
      if (s.wins >= 10) '10 wins',
      if (s.wins >= 50) '50 wins',
      if (s.kills >= 100) '100 kills',
      if (s.matchesPlayed + s.challengesPlayed >= 25) 'Regular (25 games)',
    ];

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});
  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  final week = loadStats(week: true);
  final all = loadStats();

  Widget board(Future<Map<String, Stats>> future) => FutureBuilder<Map<String, Stats>>(
        future: future,
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Could not load.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!.values.toList()
            ..sort((a, b) =>
                a.wins != b.wins ? b.wins.compareTo(a.wins) : b.kills.compareTo(a.kills));
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (list.isEmpty) const Text('No results yet.'),
            for (var i = 0; i < list.length && i < 50; i++)
              glowCard(
                edge: i == 0 ? gold : Colors.white12,
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => ProfilePage(list[i].uid))),
                child: Row(children: [
                  Text('${i + 1}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(width: 14),
                  Expanded(child: Text(list[i].name)),
                  Text('${list[i].wins} wins  |  ${list[i].kills} kills',
                      style: const TextStyle(color: gold)),
                ]),
              ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
              title: heading(tr('TOP PLAYERS'), size: 18),
              bottom: const TabBar(tabs: [Tab(text: 'THIS WEEK'), Tab(text: 'ALL TIME')])),
          body: TabBarView(children: [board(week), board(all)]),
        ),
      );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage(this.uid, {super.key});
  final String uid;

  Future<(Stats, double, int)> load() async {
    final stats = (await loadStats())[uid] ?? Stats(uid);
    final ratings = await db.collection('ratings').where('to', isEqualTo: uid).get();
    final total = ratings.docs.fold<int>(0, (sum, d) => sum + (d.data()['stars'] as int));
    final count = ratings.docs.length;
    return (stats, count == 0 ? 0.0 : total / count, count);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Profile', size: 18)),
        body: FutureBuilder<(Stats, double, int)>(
          future: load(),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final (s, rating, count) = snap.data!;
            return ListView(padding: const EdgeInsets.all(16), children: [
              heading(s.name, size: 24),
              const SizedBox(height: 12),
              glowCard(
                child: Text(
                    'Wins: ${s.wins}\n'
                    'Challenges: ${s.challengeWins} won of ${s.challengesPlayed}\n'
                    'Full map matches: ${s.matchWins} won of ${s.matchesPlayed}\n'
                    'Team kills: ${s.kills}\n'
                    'Rating: ${count == 0 ? 'none yet' : '${rating.toStringAsFixed(1)} / 5 ($count)'}',
                    style: const TextStyle(fontSize: 17, height: 1.6)),
              ),
              heading('Badges', size: 16),
              const SizedBox(height: 8),
              if (badges(s).isEmpty) const Text('No badges yet. Play your first match.'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final b in badges(s)) tag(b, gold),
              ]),
            ]);
          },
        ),
      );
}

class HistoryPage extends StatelessWidget {
  const HistoryPage(this.uid, {super.key});
  final String uid;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading(tr('MY HISTORY'), size: 18)),
        body: FutureBuilder<List<QuerySnapshot<Map<String, dynamic>>>>(
          future: Future.wait([
            challengesRef.where('players', arrayContains: uid).get(),
            matchesRef.orderBy('createdAt', descending: true).limit(100).get(),
          ]),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('Could not load.'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final challenges = snap.data![0].docs.toList()
              ..sort((a, b) => (timeOf(b.data(), 'createdAt') ?? DateTime.now())
                  .compareTo(timeOf(a.data(), 'createdAt') ?? DateTime.now()));
            final matches = snap.data![1]
                .docs
                .where((m) => (m.data()['teams'] as Map).containsKey(uid))
                .toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              heading('Challenges', size: 16),
              const SizedBox(height: 8),
              if (challenges.isEmpty) const Text('None yet.'),
              for (final c in challenges)
                glowCard(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => ChallengePage(c.id, uid, false))),
                  child: Text(
                      '${c.data()['mode']} ${c.data()['size']}v${c.data()['size']}  |  entry ${c.data()['fee']}\n'
                      '${c.data()['status'] == 'done' ? (c.data()['winnerUid'] == uid ? 'YOU WON' : 'YOU LOST') : statusText(c.data()['status'])}'),
                ),
              heading('Full map matches', size: 16),
              const SizedBox(height: 8),
              if (matches.isEmpty) const Text('None yet.'),
              for (final m in matches)
                glowCard(
                  child: Text('${m.data()['title']}  |  ${m.data()['time']}\n'
                      '${(m.data()['results'] as Map)[uid] == null ? 'No result yet' : '${(m.data()['results'] as Map)[uid]['points']} points, ${(m.data()['results'] as Map)[uid]['kills']} kills'}'),
                ),
            ]);
          },
        ),
      );
}

// ---------- Daily check-in and referral ----------

String newCode() {
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final random = Random.secure();
  return List.generate(6, (_) => letters[random.nextInt(letters.length)]).join();
}

class RewardsPage extends StatelessWidget {
  const RewardsPage(this.uid, {super.key});
  final String uid;

  Future<void> checkIn(BuildContext context, Map<String, dynamic> me) async {
    final last = timeOf(me, 'lastCheckin');
    if (last != null && DateTime.now().difference(last).inHours < 20) {
      say(context, 'Already claimed. Come back tomorrow.');
      return;
    }
    final done = await save(
        context,
        () => usersRef.doc(uid).update({
              'bonus': FieldValue.increment(checkInPoints),
              'lastCheckin': FieldValue.serverTimestamp(),
            }));
    if (done && context.mounted) say(context, '+$checkInPoints free point.');
  }

  Future<void> makeCode(BuildContext context) async {
    final code = newCode();
    final batch = db.batch();
    batch.set(db.collection('codes').doc(code), {'uid': uid});
    batch.update(usersRef.doc(uid), {'code': code});
    await save(context, batch.commit);
  }

  Future<void> useCode(BuildContext context) async {
    final v = await askFields(context, 'Friend\'s referral code', ['Code']);
    if (v == null || !context.mounted) return;
    final code = v[0].toUpperCase();
    await save(context, () async {
      final owner = RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)
          ? ((await db.collection('codes').doc(code).get()).data()?['uid'] as String?)
          : null;
      if (owner == null || owner == uid) {
        if (context.mounted) say(context, 'That code is not valid.');
        return;
      }
      final batch = db.batch();
      batch.update(usersRef.doc(uid),
          {'bonus': FieldValue.increment(referralPoints), 'usedCode': code});
      batch.update(usersRef.doc(owner),
          {'bonus': FieldValue.increment(referralPoints), 'lastRef': uid});
      await batch.commit();
      if (context.mounted) say(context, 'You both got $referralPoints free points.');
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Free points', size: 18)),
        body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: usersRef.doc(uid).snapshots(),
          builder: (context, snap) {
            final me = snap.data?.data();
            if (me == null) return const Center(child: CircularProgressIndicator());
            final code = me['code'] as String?;
            return ListView(padding: const EdgeInsets.all(16), children: [
              heading('${me['bonus'] ?? 0} free points', size: 24),
              const SizedBox(height: 8),
              const Text('Free points book full map matches. They cannot be withdrawn and '
                  'cannot be used in challenges.'),
              const SizedBox(height: 20),
              bigButton('DAILY CHECK-IN (+$checkInPoints)', () => checkIn(context, me),
                  color: green),
              const SizedBox(height: 12),
              heading('Invite friends', size: 16),
              const SizedBox(height: 8),
              const Text('When a friend types your code, you both get $referralPoints free points.'),
              const SizedBox(height: 12),
              if (code == null)
                bigButton('GET MY CODE', () => makeCode(context))
              else ...[
                SelectableText(code,
                    style: const TextStyle(fontSize: 32, color: gold, letterSpacing: 6)),
                const SizedBox(height: 8),
                bigButton(
                    'SHARE MY CODE',
                    () => share(context,
                        'Play Free Fire scrims on Nepal Scrim Arena. Download: $websiteUrl and use my code $code'),
                    color: blue),
              ],
              if (me['usedCode'] == null)
                bigButton('I HAVE A FRIEND\'S CODE', () => useCode(context))
              else
                const Text('You already used a friend\'s code.'),
            ]);
          },
        ),
      );
}

// ---------- Today's schedule ----------

Widget schedule(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
  final now = DateTime.now();
  final today = docs.where((doc) {
    final time = timeOf(doc.data(), 'startAt');
    return time != null &&
        time.year == now.year &&
        time.month == now.month &&
        time.day == now.day &&
        time.isAfter(now.subtract(const Duration(minutes: 30)));
  }).toList()
    ..sort((a, b) => timeOf(a.data(), 'startAt')!.compareTo(timeOf(b.data(), 'startAt')!));
  return glowCard(
    edge: blue,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      heading(tr('Today\'s matches'), size: 15),
      const SizedBox(height: 6),
      if (today.isEmpty) Text(tr('No more matches today.')),
      for (final doc in today)
        Text('${doc.data()['time']}  -  ${doc.data()['title']} (${doc.data()['map']})'),
    ]),
  );
}

// ---------- Rate opponent ----------

class RateOpponent extends StatelessWidget {
  const RateOpponent(this.challenge, this.from, this.to, {super.key});
  final String challenge, from, to;

  @override
  Widget build(BuildContext context) {
    final ref = db.collection('ratings').doc('${challenge}_$from');
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: ref.snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox();
        final given = snap.data!.data()?['stars'] as int?;
        return Column(children: [
          Text(given == null ? 'Rate your opponent' : 'You rated your opponent'),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                icon: Icon(given != null && i <= given ? Icons.star : Icons.star_border,
                    color: gold),
                onPressed: given != null
                    ? null
                    : () => save(
                        context,
                        () => ref
                            .set({'challenge': challenge, 'from': from, 'to': to, 'stars': i})),
              ),
          ]),
        ]);
      },
    );
  }
}

// ---------- Host ----------

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  Future<Map<String, int>> load() async {
    final now = DateTime.now();
    final today = Timestamp.fromDate(DateTime(now.year, now.month, now.day));
    final results = await Future.wait([
      usersRef.get(),
      matchesRef.where('createdAt', isGreaterThanOrEqualTo: today).get(),
      challengesRef.where('createdAt', isGreaterThanOrEqualTo: today).get(),
      requestsRef.where('status', isEqualTo: 'pending').get(),
    ]);
    final users = results[0].docs;
    var teams = 0;
    for (final m in results[1].docs) {
      teams += (m.data()['teams'] as Map).length;
    }
    return {
      'All players': users.length,
      'New players today': users.where((u) {
        final t = u.data()['createdAt'] as Timestamp?;
        return t != null && t.compareTo(today) >= 0;
      }).length,
      'Matches made today': results[1].docs.length,
      'Teams booked in them': teams,
      'Challenges today': results[2].docs.length,
      'Payment requests waiting': results[3].docs.length,
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Host dashboard', size: 18)),
        body: FutureBuilder<Map<String, int>>(
          future: load(),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Could not load: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final e in snap.data!.entries)
                glowCard(
                  child: Row(children: [
                    Expanded(child: Text(e.key)),
                    Text('${e.value}',
                        style: const TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w900, color: gold)),
                  ]),
                ),
            ]);
          },
        ),
      );
}

class ChatReportsPage extends StatelessWidget {
  const ChatReportsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Chat reports', size: 18)),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db.collection('chatReports').snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (snap.data!.docs.isEmpty) const Text('No reports.'),
              for (final r in snap.data!.docs)
                glowCard(
                  edge: red,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r.data()['name']}: ${r.data()['text']}'),
                    SelectableText('Player ID: ${r.data()['uid']}',
                        style: const TextStyle(color: Colors.white60)),
                    Wrap(children: [
                      TextButton(
                          onPressed: () =>
                              save(context, postsRef.doc(r.data()['post']).delete),
                          child: const Text('Delete message')),
                      TextButton(
                          onPressed: () async {
                            final sent = await save(
                                context,
                                () => usersRef.doc(r.data()['uid']).collection('inbox').add(message(
                                    'Warning: your chat message was reported.',
                                    warning: true)));
                            if (sent && context.mounted) say(context, 'Warning sent.');
                          },
                          child: const Text('Warn player')),
                      TextButton(
                          onPressed: () => save(context, r.reference.delete),
                          child: const Text('Done')),
                    ]),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// ---------- First-open tutorial ----------

class TutorialPage extends StatefulWidget {
  const TutorialPage({super.key});
  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialPageState extends State<TutorialPage> {
  final pages = PageController();
  int page = 0;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  List<(IconData, String, String)> get slides => [
        (
          Icons.account_balance_wallet,
          nepali ? 'पोइन्ट थप्नुहोस्' : 'Add points',
          nepali
              ? 'खाता ट्याबमा QR बाट पैसा तिर्नुहोस् र स्क्रिनसट पठाउनुहोस्।'
              : 'In Account, pay with the QR and send the screenshot.'
        ),
        (
          Icons.sports_esports,
          nepali ? 'स्लट बुक गर्नुहोस्' : 'Book a slot',
          nepali
              ? 'म्याच खोल्नुहोस् र आफ्नो टिमको नाम लेख्नुहोस्। रुम आईडी त्यहीँ आउँछ।'
              : 'Open a match and enter your team. The room ID appears there.'
        ),
        (
          Icons.emoji_events,
          nepali ? 'च्यालेन्ज खेल्नुहोस्' : 'Play challenges',
          nepali
              ? 'आफ्नो च्यालेन्ज बनाउनुहोस् वा अरूको जोइन गर्नुहोस्।'
              : 'Create your own challenge or join someone else\'s.'
        ),
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Expanded(
                child: PageView(
                  controller: pages,
                  onPageChanged: (i) => setState(() => page = i),
                  children: [
                    for (final s in slides)
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(s.$1, size: 90, color: orange),
                        const SizedBox(height: 20),
                        heading(s.$2, size: 24),
                        const SizedBox(height: 12),
                        Text(s.$3,
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
                      ]),
                  ],
                ),
              ),
              Text('${page + 1} / 3'),
              const SizedBox(height: 12),
              bigButton(page == 2 ? 'START' : 'NEXT', () {
                if (page == 2) {
                  Navigator.pop(context);
                } else {
                  pages.nextPage(
                      duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                }
              }),
            ]),
          ),
        ),
      );
}
