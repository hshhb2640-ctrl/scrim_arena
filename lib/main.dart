import 'package:flutter/material.dart';

void main() => runApp(const ScrimApp());

// Change this to your own host password.
const hostPassword = '1234';

const orange = Color(0xFFFF5A1F);
const gold = Color(0xFFFFC400);
const bg = Color(0xFF0B0B0F);
const panel = Color(0xFF16161C);
const maxSlots = 12;

/// True after the host password is entered.
bool isHost = false;

class Team {
  Team(this.name, this.igns);
  final String name;
  final List<String> igns;
  int? points;
  int kills = 0;
}

class ScrimMatch {
  ScrimMatch(this.title, this.time, this.map);
  final String title, time, map;
  String roomId = '';
  String password = '';
  final List<Team> teams = [];
  Team? mine;
}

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
        home: const Home(),
      );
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

/// Lock button: asks for the password to turn host mode on, or turns it off.
Widget hostButton(BuildContext context, VoidCallback refresh) => IconButton(
      tooltip: isHost ? 'Leave host mode' : 'Host login',
      icon: Icon(isHost ? Icons.lock_open : Icons.lock, color: isHost ? gold : Colors.white54),
      onPressed: () async {
        if (isHost) {
          isHost = false;
          refresh();
          return;
        }
        final v = await askFields(context, 'Host login', ['Password'], secret: true);
        if (v == null || !context.mounted) return;
        if (v[0] == hostPassword) {
          isHost = true;
          refresh();
        } else {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Wrong password.')));
        }
      },
    );

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final matches = <ScrimMatch>[ScrimMatch('Evening Scrim', '8:00 PM', 'Bermuda')];

  Future<void> addMatch() async {
    final v = await askFields(context, 'New match', ['Title', 'Time', 'Map']);
    if (v != null) setState(() => matches.add(ScrimMatch(v[0], v[1], v[2])));
  }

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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: heading('Nepal Scrim Arena', size: 18),
          actions: [hostButton(context, () => setState(() {}))],
        ),
        floatingActionButton: isHost
            ? FloatingActionButton.extended(
                onPressed: addMatch, icon: const Icon(Icons.add), label: const Text('Match'))
            : null,
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
          banner(),
          for (final m in matches)
            glowCard(
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => MatchPage(m)));
                setState(() {});
              },
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                heading(m.title),
                const SizedBox(height: 4),
                Text('${m.time}  |  ${m.map}', style: const TextStyle(color: Colors.white60)),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                    value: m.teams.length / maxSlots,
                    minHeight: 8,
                    backgroundColor: Colors.white12),
                const SizedBox(height: 8),
                Text('${m.teams.length}/$maxSlots SLOTS FILLED',
                    style: const TextStyle(color: orange, fontWeight: FontWeight.bold)),
              ]),
            ),
        ]),
      );
}

class MatchPage extends StatefulWidget {
  const MatchPage(this.match, {super.key});
  final ScrimMatch match;
  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  ScrimMatch get m => widget.match;

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> book() async {
    final v = await askFields(context, 'Book a slot',
        ['Team name', 'Player 1 IGN', 'Player 2 IGN', 'Player 3 IGN', 'Player 4 IGN']);
    if (v == null || !mounted) return;
    if (m.teams.any((t) => t.name.toLowerCase() == v[0].toLowerCase())) {
      say('That team name is taken.');
      return;
    }
    if (v.sublist(1).toSet().length != 4) {
      say('Each player needs a different IGN.');
      return;
    }
    setState(() {
      m.mine = Team(v[0], v.sublist(1));
      m.teams.add(m.mine!);
    });
  }

  Future<void> setRoom() async {
    final v = await askFields(context, 'Room details', ['Room ID', 'Password']);
    if (v != null) {
      setState(() {
        m.roomId = v[0];
        m.password = v[1];
      });
    }
  }

  Future<void> setResult(Team team) async {
    final v = await askFields(context, team.name, ['Kills', 'Points'], numbers: true);
    if (v == null || !mounted) return;
    final kills = int.tryParse(v[0]);
    final points = int.tryParse(v[1]);
    if (kills == null || kills < 0 || points == null || points < 0) {
      say('Enter whole numbers, 0 or more.');
      return;
    }
    setState(() {
      team.kills = kills;
      team.points = points;
    });
  }

  Widget roomCard() {
    final canSee = isHost || m.mine != null;
    return glowCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        heading('Room', size: 16),
        const SizedBox(height: 8),
        if (!canSee)
          const Text('Book a slot to see the room details.')
        else if (m.roomId.isEmpty)
          const Text('The host has not posted the room yet.')
        else
          SelectableText('Room ID: ${m.roomId}\nPassword: ${m.password}',
              style: const TextStyle(fontSize: 18, color: gold)),
        if (isHost) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
              onPressed: setRoom, icon: const Icon(Icons.key), label: const Text('Set room')),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final table = [...m.teams]..sort((a, b) {
        final byPoints = (b.points ?? -1).compareTo(a.points ?? -1);
        return byPoints != 0 ? byPoints : b.kills.compareTo(a.kills);
      });
    final full = m.teams.length >= maxSlots;
    return Scaffold(
      appBar: AppBar(
        title: heading(m.title, size: 18),
        actions: [hostButton(context, () => setState(() {}))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${m.time}  |  ${m.map}', style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 14),
        roomCard(),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: m.mine != null || full ? null : book,
          child: Text(m.mine != null ? 'SLOT BOOKED' : full ? 'MATCH FULL' : 'BOOK SLOT'),
        ),
        const SizedBox(height: 24),
        heading('Leaderboard'),
        const SizedBox(height: 4),
        Text(isHost ? 'Tap a team to set kills and points.' : 'Results are added by the host.',
            style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 12),
        if (table.isEmpty) const Text('No teams yet.'),
        for (var i = 0; i < table.length; i++)
          glowCard(
            edge: i == 0 && table[i].points != null ? gold : Colors.white12,
            onTap: isHost ? () => setResult(table[i]) : null,
            child: Row(children: [
              CircleAvatar(
                backgroundColor: i == 0 && table[i].points != null ? gold : Colors.white12,
                foregroundColor: i == 0 && table[i].points != null ? Colors.black : Colors.white,
                child: Text('${i + 1}'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(table[i].name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(table[i].igns.join(', '), style: const TextStyle(color: Colors.white60)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${table[i].points ?? '-'} PTS',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900, color: orange)),
                Text('${table[i].kills} kills', style: const TextStyle(color: Colors.white60)),
              ]),
            ]),
          ),
      ]),
    );
  }
}

/// Shows a dialog with one box per label. Returns null if cancelled.
Future<List<String>?> askFields(BuildContext context, String title, List<String> labels,
    {bool numbers = false, bool secret = false}) {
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
              obscureText: secret,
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
