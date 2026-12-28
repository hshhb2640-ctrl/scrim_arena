import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const orange = Color(0xFFFF5A1F);
const gold = Color(0xFFFFC400);
const bg = Color(0xFF0B0B0F);
const panel = Color(0xFF16161C);
const maxSlots = 12;

// From google-services.json.
const firebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyA1W0Ota1CNIfvXTfqFg5OFBZjGQ1DjTTo',
  appId: '1:398834588925:android:91b743c11928a7875bb294',
  messagingSenderId: '398834588925',
  projectId: 'scrimarena-f3099',
  storageBucket: 'scrimarena-f3099.firebasestorage.app',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: firebaseOptions);
  runApp(const ScrimApp());
}

CollectionReference<Map<String, dynamic>> get matchesRef =>
    FirebaseFirestore.instance.collection('matches');

class ScrimApp extends StatelessWidget {
  const ScrimApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Nepal Scrim Arena',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: const ColorScheme.dark(primary: orange, onPrimary: Colors.black, surface: bg),
          scaffoldBackgroundColor: bg,
          appBarTheme: const AppBarTheme(backgroundColor: bg),
          floatingActionButtonTheme: const FloatingActionButtonThemeData(
              backgroundColor: orange, foregroundColor: Colors.black),
        ),
        home: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) return const Loading();
            final user = snap.data;
            return user == null ? const LoginPage() : Home(user, key: ValueKey(user.uid));
          },
        ),
      );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

/// A dark card with an orange border and a soft glow.
Widget glowCard({required Widget child, VoidCallback? onTap, Color edge = orange}) => Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x33FF5A1F), blurRadius: 18)],
      ),
      child: Material(
        color: panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16), side: BorderSide(color: edge)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );

Widget heading(String text, {double size = 20}) => Text(text.toUpperCase(),
    style: TextStyle(
        fontSize: size, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: 1));

void say(BuildContext context, String text) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

/// Runs a database write and shows the error if it fails.
Future<void> save(BuildContext context, Future<void> Function() write) async {
  try {
    await write();
  } on FirebaseException catch (e) {
    if (context.mounted) say(context, e.message ?? 'Could not save.');
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  Future<void> go({required bool create}) async {
    setState(() => busy = true);
    try {
      final auth = FirebaseAuth.instance;
      if (create) {
        await auth.createUserWithEmailAndPassword(
            email: email.text.trim(), password: password.text);
      } else {
        await auth.signInWithEmailAndPassword(email: email.text.trim(), password: password.text);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) say(context, e.message ?? 'Login failed.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Icon(Icons.local_fire_department, size: 80, color: orange),
              heading('Nepal Scrim Arena', size: 26),
              const SizedBox(height: 24),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email')),
              TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (6 or more)')),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: busy ? null : () => go(create: false),
                child: const Text('LOG IN'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: busy ? null : () => go(create: true),
                child: const Text('Create new account'),
              ),
            ]),
          ),
        ),
      );
}

class Home extends StatefulWidget {
  const Home(this.user, {super.key});
  final User user;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool isHost = false;
  final stream = matchesRef.orderBy('createdAt', descending: true).snapshots();

  @override
  void initState() {
    super.initState();
    checkHost();
  }

  Future<void> checkHost() async {
    try {
      final doc =
          await FirebaseFirestore.instance.collection('hosts').doc(widget.user.uid).get();
      if (mounted) setState(() => isHost = doc.exists);
    } on FirebaseException catch (e) {
      if (mounted) say(context, e.message ?? 'Could not check host.');
    }
  }

  Future<void> addMatch() async {
    final v = await askFields(context, 'New match', ['Title', 'Time', 'Map']);
    if (v == null || !mounted) return;
    await save(
        context,
        () => matchesRef.add({
              'title': v[0],
              'time': v[1],
              'map': v[2],
              'teams': {},
              'results': {},
              'createdAt': FieldValue.serverTimestamp(),
            }));
  }

  void account() => showDialog(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: panel,
          title: Text(isHost ? 'Host account' : 'Player account'),
          content: SelectableText('${widget.user.email}\n\nMy ID:\n${widget.user.uid}'),
          actions: [
            TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: widget.user.uid)),
                child: const Text('Copy ID')),
            TextButton(
                onPressed: () {
                  Navigator.pop(dialog);
                  FirebaseAuth.instance.signOut();
                },
                child: const Text('Log out')),
          ],
        ),
      );

  Widget banner() => Container(
        margin: const EdgeInsets.only(bottom: 18),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF5A1F), Color(0xFF7A1500)]),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              heading('Drop in. Take the win.', size: 22),
              const SizedBox(height: 6),
              const Text('Book your squad slot'),
            ]),
          ),
          const Icon(Icons.local_fire_department, size: 64, color: gold),
        ]),
      );

  Widget matchCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final filled = (d['teams'] as Map).length;
    return glowCard(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => MatchPage(doc.id, widget.user.uid, isHost))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        heading(d['title']),
        const SizedBox(height: 4),
        Text('${d['time']}  |  ${d['map']}', style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 14),
        LinearProgressIndicator(
            value: filled / maxSlots, minHeight: 8, backgroundColor: Colors.white12),
        const SizedBox(height: 8),
        Text('$filled/$maxSlots SLOTS FILLED',
            style: const TextStyle(color: orange, fontWeight: FontWeight.bold)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: heading('Nepal Scrim Arena', size: 18),
          actions: [
            IconButton(
                onPressed: account,
                icon: Icon(Icons.account_circle, color: isHost ? gold : Colors.white70)),
          ],
        ),
        floatingActionButton: isHost
            ? FloatingActionButton.extended(
                onPressed: addMatch, icon: const Icon(Icons.add), label: const Text('Match'))
            : null,
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
              banner(),
              if (docs.isEmpty) const Text('No matches yet.'),
              for (final doc in docs) matchCard(doc),
            ]);
          },
        ),
      );
}

class MatchPage extends StatefulWidget {
  const MatchPage(this.id, this.uid, this.isHost, {super.key});
  final String id, uid;
  final bool isHost;
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  late final ref = matchesRef.doc(widget.id);
  late final roomRef = ref.collection('private').doc('room');
  late final stream = ref.snapshots(includeMetadataChanges: true);

  Future<void> book(Map teams) async {
    final v = await askFields(context, 'Book a slot',
        ['Team name', 'Player 1 IGN', 'Player 2 IGN', 'Player 3 IGN', 'Player 4 IGN']);
    if (v == null || !mounted) return;
    if (teams.values.any((t) => (t['name'] as String).toLowerCase() == v[0].toLowerCase())) {
      say(context, 'That team name is taken.');
      return;
    }
    if (v.sublist(1).toSet().length != 4) {
      say(context, 'Each player needs a different IGN.');
      return;
    }
    await save(
        context,
        () => ref.update({
              'teams.${widget.uid}': {'name': v[0], 'igns': v.sublist(1)},
            }));
  }

  Future<void> setRoom() async {
    final v = await askFields(context, 'Room details', ['Room ID', 'Password']);
    if (v == null || !mounted) return;
    await save(context, () => roomRef.set({'roomId': v[0], 'password': v[1]}));
  }

  Future<void> setResult(String teamId, String name) async {
    final v = await askFields(context, name, ['Kills', 'Points'], numbers: true);
    if (v == null || !mounted) return;
    final kills = int.tryParse(v[0]);
    final points = int.tryParse(v[1]);
    if (kills == null || kills < 0 || points == null || points < 0) {
      say(context, 'Enter whole numbers, 0 or more.');
      return;
    }
    await save(
        context,
        () => ref.update({
              'results.$teamId': {'kills': kills, 'points': points},
            }));
  }

  Future<void> deleteMatch() async {
    final v = await askFields(context, 'Delete match? Type yes', ['yes']);
    if (v == null || v[0].toLowerCase() != 'yes' || !mounted) return;
    Navigator.pop(context);
    await roomRef.delete();
    await ref.delete();
  }

  Widget roomCard(bool canSee) => glowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          heading('Room', size: 16),
          const SizedBox(height: 8),
          if (!canSee)
            const Text('Book a slot to see the room details.')
          else
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: roomRef.snapshots(),
              builder: (context, snap) {
                if (snap.hasError) return const Text('Could not load the room.');
                final room = snap.data?.data();
                if (room == null) return const Text('The host has not posted the room yet.');
                return SelectableText(
                    'Room ID: ${room['roomId']}\nPassword: ${room['password']}',
                    style: const TextStyle(fontSize: 18, color: gold));
              },
            ),
          if (widget.isHost) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: setRoom, icon: const Icon(Icons.key), label: const Text('Set room')),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          final d = snap.data?.data();
          if (d == null) return const Loading();
          final teams = d['teams'] as Map;
          final results = d['results'] as Map;
          final booked = teams.containsKey(widget.uid);
          final full = teams.length >= maxSlots;
          // Wait for the server to accept a booking before asking for the room.
          final canSee = widget.isHost || (booked && !snap.data!.metadata.hasPendingWrites);
          int score(String id, String key) => (results[id]?[key] ?? -1) as int;
          final ids = teams.keys.cast<String>().toList()
            ..sort((a, b) {
              final byPoints = score(b, 'points').compareTo(score(a, 'points'));
              return byPoints != 0 ? byPoints : score(b, 'kills').compareTo(score(a, 'kills'));
            });
          return Scaffold(
            appBar: AppBar(
              title: heading(d['title'], size: 18),
              actions: [
                if (widget.isHost)
                  IconButton(onPressed: deleteMatch, icon: const Icon(Icons.delete_outline)),
              ],
            ),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Text('${d['time']}  |  ${d['map']}', style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 14),
              roomCard(canSee),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: booked || full ? null : () => book(teams),
                child: Text(booked ? 'SLOT BOOKED' : full ? 'MATCH FULL' : 'BOOK SLOT'),
              ),
              const SizedBox(height: 24),
              heading('Leaderboard'),
              const SizedBox(height: 4),
              Text(
                  widget.isHost
                      ? 'Tap a team to set kills and points.'
                      : 'Results are added by the host.',
                  style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 12),
              if (ids.isEmpty) const Text('No teams yet.'),
              for (var i = 0; i < ids.length; i++)
                teamCard(i, ids[i], teams[ids[i]] as Map, results[ids[i]] as Map?),
            ]),
          );
        },
      );

  Widget teamCard(int i, String id, Map team, Map? result) {
    final winner = i == 0 && result != null;
    return glowCard(
      edge: winner ? gold : Colors.white12,
      onTap: widget.isHost ? () => setResult(id, team['name']) : null,
      child: Row(children: [
        CircleAvatar(
          backgroundColor: winner ? gold : Colors.white12,
          foregroundColor: winner ? Colors.black : Colors.white,
          child: Text('${i + 1}'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(team['name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text((team['igns'] as List).join(', '),
                style: const TextStyle(color: Colors.white60)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${result?['points'] ?? '-'} PTS',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: orange)),
          Text('${result?['kills'] ?? 0} kills', style: const TextStyle(color: Colors.white60)),
        ]),
      ]),
    );
  }
}

/// Shows a dialog with one box per label. Returns null if cancelled.
Future<List<String>?> askFields(BuildContext context, String title, List<String> labels,
    {bool numbers = false}) {
  final values = List.filled(labels.length, '');
  return showDialog<List<String>>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: panel,
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < labels.length; i++)
            TextField(
              decoration: InputDecoration(labelText: labels[i]),
              keyboardType: numbers ? TextInputType.number : TextInputType.text,
              onChanged: (s) => values[i] = s.trim(),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (values.every((s) => s.isNotEmpty)) Navigator.pop(dialog, values);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
