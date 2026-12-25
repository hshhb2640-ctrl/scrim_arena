import 'package:flutter/material.dart';

void main() => runApp(const ScrimApp());

const maxSlots = 12;
const placePoints = [12, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 0];

class Team {
  Team(this.name, this.uids);
  final String name;
  final List<String> uids;
  int? place;
  int kills = 0;
  int get points => place == null ? 0 : placePoints[place! - 1] + kills;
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
        title: 'Scrim Arena',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.deepOrange, brightness: Brightness.dark),
        home: const Home(),
      );
}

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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Scrim Arena')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: addMatch, icon: const Icon(Icons.add), label: const Text('Match')),
        body: ListView(children: [
          for (final m in matches)
            Card(
              child: ListTile(
                title: Text(m.title),
                subtitle: Text('${m.time} - ${m.map}'),
                trailing: Text('${m.teams.length}/$maxSlots'),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => MatchPage(m)));
                  setState(() {});
                },
              ),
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
        ['Team name', 'Player 1 UID', 'Player 2 UID', 'Player 3 UID', 'Player 4 UID']);
    if (v == null || !mounted) return;
    if (m.teams.any((t) => t.name.toLowerCase() == v[0].toLowerCase())) {
      say('That team name is taken.');
      return;
    }
    if (v.sublist(1).toSet().length != 4) {
      say('Each player needs a different UID.');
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
    final v = await askFields(context, team.name, ['Place (1-12)', 'Kills'], numbers: true);
    if (v == null || !mounted) return;
    final place = int.tryParse(v[0]);
    final kills = int.tryParse(v[1]);
    if (place == null || place < 1 || place > maxSlots || kills == null || kills < 0) {
      say('Enter a place from 1 to 12 and kills of 0 or more.');
      return;
    }
    if (m.teams.any((t) => t != team && t.place == place)) {
      say('Another team already has that place.');
      return;
    }
    setState(() {
      team.place = place;
      team.kills = kills;
    });
  }

  @override
  Widget build(BuildContext context) {
    final table = [...m.teams]..sort((a, b) => b.points.compareTo(a.points));
    final room = m.mine == null
        ? 'Book a slot to see the room details.'
        : m.roomId.isEmpty
            ? 'Room details are not posted yet.'
            : 'Room ID: ${m.roomId}\nPassword: ${m.password}';
    return Scaffold(
      appBar: AppBar(title: Text(m.title), actions: [
        IconButton(onPressed: setRoom, icon: const Icon(Icons.key), tooltip: 'Set room (host)'),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${m.time} - ${m.map}'),
        const SizedBox(height: 12),
        SelectableText(room),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: m.mine != null || m.teams.length >= maxSlots ? null : book,
          child: Text(m.mine != null
              ? 'Slot booked'
              : m.teams.length >= maxSlots
                  ? 'Match full'
                  : 'Book slot'),
        ),
        const SizedBox(height: 16),
        const Text('Points table (tap a team to enter its result)'),
        for (final t in table)
          ListTile(
            title: Text(t.name),
            subtitle: Text(t.place == null ? 'No result yet' : 'Place ${t.place}, ${t.kills} kills'),
            trailing: Text('${t.points} pts'),
            onTap: () => setResult(t),
          ),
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
