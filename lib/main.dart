import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'challenges.dart';
import 'extras.dart';
import 'more.dart';
import 'rooms.dart';

const orange = Color(0xFFFF5A1F);
const gold = Color(0xFFFFC400);
const green = Color(0xFF22C55E);
const red = Color(0xFFEF4444);
const blue = Color(0xFF3B82F6);
const bg = Color(0xFF0A0B14);
const panel = Color(0xFF151827);
const violet = Color(0xFF8B5CF6);
const maxSlots = 12;
// Set by the build. Each new build gets a bigger number.
const buildNumber = int.fromEnvironment('BUILD');
const downloadUrl =
    'https://github.com/hshhb2640-ctrl/scrim_arena/releases/latest/download/nepal-scrim-arena.apk';
const minDeposit = 20;
const minWithdraw = 50;
const supportWhatsApp = '9763916534';
const supportEmail = 'hshhb2640@gmail.com';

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

FirebaseFirestore get db => FirebaseFirestore.instance;
CollectionReference<Map<String, dynamic>> get matchesRef => db.collection('matches');
CollectionReference<Map<String, dynamic>> get usersRef => db.collection('users');
CollectionReference<Map<String, dynamic>> get newsRef => db.collection('announcements');
CollectionReference<Map<String, dynamic>> get requestsRef => db.collection('requests');
CollectionReference<Map<String, dynamic>> get postsRef => db.collection('posts');
DocumentReference<Map<String, dynamic>> contentRef(String id) => db.collection('content').doc(id);

Map<String, dynamic> message(String text, {bool warning = false}) =>
    {'text': text, 'warning': warning, 'createdAt': FieldValue.serverTimestamp()};

class ScrimApp extends StatelessWidget {
  const ScrimApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Nepal Scrim Arena',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: const ColorScheme.dark(
              primary: orange, onPrimary: Colors.black, secondary: violet, surface: bg),
          scaffoldBackgroundColor: bg,
          appBarTheme: const AppBarTheme(
              backgroundColor: bg, surfaceTintColor: Colors.transparent, centerTitle: true),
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

/// A dark card with a soft gradient and shadow.
Widget glowCard(
        {Key? key,
        required Widget child,
        VoidCallback? onTap,
        VoidCallback? onLongPress,
        Color edge = const Color(0x1FFFFFFF)}) =>
    Container(
      key: key,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: edge),
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C2036), Color(0xFF11131F)]),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 16, offset: Offset(0, 8))],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: const EdgeInsets.all(14), child: child),
        ),
      ),
    );

/// A title with a small coloured bar in front.
Widget heading(String text, {double size = 20}) => Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 4,
        height: size,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [gold, orange])),
      ),
      Flexible(
        child: Text(text.toUpperCase(),
            style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: 1)),
      ),
    ]);

Widget bigButton(String text, VoidCallback? onPressed, {Color color = orange}) {
  final light = color == blue || color == red;
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: onPressed == null ? Colors.white12 : null,
        gradient: onPressed == null
            ? null
            : LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.25)!]),
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: light ? Colors.white : Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        onPressed: onPressed,
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.5)),
      ),
    ),
  );
}

/// One colourful square button on the home screen.
Widget modeCard(IconData icon, String label, String info, Color color, bool selected,
        VoidCallback onTap) =>
    Expanded(
      child: Container(
        height: 112,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? gold : Colors.white12, width: 2),
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? [color, Color.lerp(color, Colors.black, 0.6)!]
                  : const [Color(0xFF1C2036), Color(0xFF11131F)]),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 32, color: selected ? Colors.white : color),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
              Text(info, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
        ),
      ),
    );

/// A small round button with a name under it.
Widget roundButton(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(children: [
            CircleAvatar(
                radius: 26,
                backgroundColor: Color.lerp(color, Colors.black, 0.65),
                child: Icon(icon, color: color, size: 28)),
            const SizedBox(height: 6),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ]),
        ),
      ),
    );

void say(BuildContext context, String text) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

/// Runs a database write and shows the error if it fails.
Future<bool> save(BuildContext context, Future<void> Function() write) async {
  try {
    await write();
    return true;
  } on FirebaseException catch (e) {
    if (context.mounted) say(context, e.message ?? 'Could not save.');
    return false;
  }
}

/// Picks a small picture from the gallery and returns it as text.
Future<String?> pickImage(BuildContext context, {int limit = 900000}) async {
  final file = await ImagePicker()
      .pickImage(source: ImageSource.gallery, maxWidth: 800, maxHeight: 1400, imageQuality: 50);
  if (file == null) return null;
  final data = base64Encode(await file.readAsBytes());
  if (data.length > limit) {
    if (context.mounted) say(context, 'That picture is too big. Take a screenshot of it.');
    return null;
  }
  return data;
}

Widget tag(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          border: Border.all(color: color), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
    );

/// Draws a time like 1:45 as big digital clock numbers.
class ClockPainter extends CustomPainter {
  ClockPainter(this.text);
  final String text;
  // The bars that light up for each number, 0 to 9.
  static const bars = [
    'abcdef', 'bc', 'abged', 'abgcd', 'fgbc', 'afgcd', 'afgedc', 'abc', 'abcdefg', 'abcdfg'
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final w = h * 0.54;
    final t = h * 0.13;
    final gap = h * 0.14;
    double widthOf(String c) => c == ':' ? t : w;
    final total = text.split('').fold<double>(0, (sum, c) => sum + widthOf(c) + gap) - gap;
    final scale = total > size.width ? size.width / total : 1.0;
    canvas.translate((size.width - total * scale) / 2, (h - h * scale) / 2);
    canvas.scale(scale);
    final paint = Paint()..color = Colors.white;

    void across(double x, double y) => canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(x + t * 0.12, y),
            Offset(x + t * 0.62, y - t / 2),
            Offset(x + w - t * 0.62, y - t / 2),
            Offset(x + w - t * 0.12, y),
            Offset(x + w - t * 0.62, y + t / 2),
            Offset(x + t * 0.62, y + t / 2),
          ], true),
        paint);
    void down(double x, double top, double bottom) => canvas.drawPath(
        Path()
          ..addPolygon([
            Offset(x, top + t * 0.12),
            Offset(x + t / 2, top + t * 0.62),
            Offset(x + t / 2, bottom - t * 0.62),
            Offset(x, bottom - t * 0.12),
            Offset(x - t / 2, bottom - t * 0.62),
            Offset(x - t / 2, top + t * 0.62),
          ], true),
        paint);

    var x = 0.0;
    for (final c in text.split('')) {
      if (c == ':') {
        canvas.drawCircle(Offset(x + t / 2, h * 0.32), t / 2, paint);
        canvas.drawCircle(Offset(x + t / 2, h * 0.68), t / 2, paint);
      } else {
        final on = bars[int.parse(c)];
        if (on.contains('a')) across(x, t / 2);
        if (on.contains('g')) across(x, h / 2);
        if (on.contains('d')) across(x, h - t / 2);
        if (on.contains('f')) down(x + t / 2, t / 2, h / 2);
        if (on.contains('b')) down(x + w - t / 2, t / 2, h / 2);
        if (on.contains('e')) down(x + t / 2, h / 2, h - t / 2);
        if (on.contains('c')) down(x + w - t / 2, h / 2, h - t / 2);
      }
      x += widthOf(c) + gap;
    }
  }

  @override
  bool shouldRepaint(ClockPainter old) => old.text != text;
}

/// Black banner with the match time and SCRIM, made from the time the host set.
Widget timeBanner(DateTime start, double height, String label) {
  final hour = start.hour % 12 == 0 ? 12 : start.hour % 12;
  final time = '$hour:${start.minute.toString().padLeft(2, '0')}';
  return Container(
    height: height,
    width: double.infinity,
    color: Colors.black,
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: height * 0.08),
    child: Column(children: [
      Expanded(child: CustomPaint(size: Size.infinite, painter: ClockPainter(time))),
      SizedBox(height: height * 0.04),
      Text(label,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
              color: Colors.white,
              fontSize: height * 0.2,
              height: 1.1,
              fontWeight: FontWeight.w900)),
    ]),
  );
}

/// The match banner. If the host added none, it shows the match time.
Widget matchBanner(String? image,
        {double height = 130, DateTime? start, String label = 'SCRIM'}) =>
    ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: image == null || image.isEmpty
          ? start != null
              ? timeBanner(start, height, label)
              : Container(
              height: height,
              width: double.infinity,
              decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFF2A1208), Color(0xFF16161C)])),
              child: const Icon(Icons.local_fire_department, size: 48, color: orange),
            )
          : Image.memory(base64Decode(image),
              height: height, width: double.infinity, fit: BoxFit.cover, gaplessPlayback: true),
    );

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool hidden = true;

  InputDecoration box(String label, IconData icon, {Widget? end}) => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: orange),
      suffixIcon: end,
      filled: true,
      fillColor: panel,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none));

  Future<void> go({required bool create}) async {
    FocusScope.of(context).unfocus();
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

  Future<void> forgot() async {
    final address = email.text.trim();
    if (address.isEmpty) {
      say(context, 'Type your email in the Email box first.');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: address);
      if (mounted) {
        say(context, 'If this email has an account, a reset link was sent. Check Spam too.');
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) say(context, e.message ?? 'Could not send the email.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFF5A1F), Color(0xFFB0135A)]),
                  boxShadow: [BoxShadow(color: Color(0x66FF5A1F), blurRadius: 30)],
                ),
                child: const Icon(Icons.local_fire_department, size: 56, color: Colors.white),
              ),
              const SizedBox(height: 20),
              heading('Nepal Scrim Arena', size: 24),
              const SizedBox(height: 6),
              const Text('Drop in. Take the win.', style: TextStyle(color: Colors.white60)),
              const SizedBox(height: 28),
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: box('Email', Icons.email)),
              const SizedBox(height: 12),
              TextField(
                  controller: password,
                  obscureText: hidden,
                  decoration: box('Password (6 or more)', Icons.lock,
                      end: IconButton(
                          icon: Icon(hidden ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => hidden = !hidden)))),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: blue),
                  onPressed: busy ? null : forgot,
                  child: const Text('Forgot password?'),
                ),
              ),
              const SizedBox(height: 8),
              if (busy)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Column(children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 10),
                    Text('Please wait...'),
                  ]),
                )
              else
                bigButton('LOG IN', () => go(create: false)),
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
  int tab = 0;
  int points = 0;
  int winnings = 0;
  int bonus = 0;
  Set<String> blocked = {};
  bool greeted = false;
  bool showPast = false;
  String mode = 'scrim';
  int minBuild = 0;
  int latestBuild = 0;
  String search = '';
  Map<String, dynamic>? replyTo;
  final chatText = TextEditingController();
  DateTime seenAt = DateTime(2000);
  final startedAt = DateTime.now();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> news = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> inbox = [];
  final subs = <StreamSubscription<dynamic>>[];
  final matchStream = matchesRef.orderBy('createdAt', descending: true).limit(150).snapshots();

  late final myRef = usersRef.doc(widget.user.uid);
  final postStream = postsRef.orderBy('createdAt', descending: true).limit(100).snapshots();

  @override
  void initState() {
    super.initState();
    setUp();
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    chatText.dispose();
    super.dispose();
  }

  Future<void> setUp() async {
    try {
      final host = await db.collection('hosts').doc(widget.user.uid).get();
      if (!mounted) return;
      setState(() => isHost = host.exists);
      if (host.exists) {
        makeDailyRooms().catchError((Object _) {
          if (mounted) say(context, 'Could not make the daily rooms.');
        });
      }
      final mine = await myRef.get();
      if (!mine.exists) {
        await myRef.set({
          'email': widget.user.email,
          'points': 0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      if (!mounted) return;
      subs.add(contentRef('update').snapshots().listen((s) {
        if (!mounted) return;
        setState(() {
          minBuild = (s.data()?['min'] ?? 0) as int;
          latestBuild = (s.data()?['latest'] ?? 0) as int;
        });
      }));
      subs.add(myRef.snapshots().listen((s) {
        final d = s.data();
        if (d == null || !mounted) return;
        setState(() {
          points = (d['points'] ?? 0) as int;
          winnings = (d['winnings'] ?? 0) as int;
          seenAt = (d['seenAt'] as Timestamp?)?.toDate() ?? seenAt;
          bonus = (d['bonus'] ?? 0) as int;
          blocked = {...((d['blocked'] ?? []) as List).cast<String>()};
          nepali = d['lang'] == 'ne';
        });
        // Show the tutorial the first time only.
        if (!greeted && d['seenTutorial'] != true) {
          myRef.update({'seenTutorial': true}).catchError((Object _) {});
          openPage(const TutorialPage());
        }
        greeted = true;
      }));
      subs.add(newsRef
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots()
          .listen((s) => received(s, (docs) => news = docs, 'Announcement')));
      subs.add(myRef
          .collection('inbox')
          .orderBy('createdAt', descending: true)
          .limit(30)
          .snapshots()
          .listen((s) => received(s, (docs) => inbox = docs, 'For you')));
      subs.add(watchChallenges(widget.user.uid, (text) {
        if (mounted) say(context, text);
      }));
      await FirebaseMessaging.instance.requestPermission();
      // Topics let notifications arrive while the app is closed.
      try {
        final messaging = FirebaseMessaging.instance;
        await messaging.subscribeToTopic('all');
        await messaging.subscribeToTopic('user_${widget.user.uid}');
        if (host.exists) await messaging.subscribeToTopic('hosts');
      } catch (_) {
        // No internet: it subscribes next time the app opens.
      }
    } on FirebaseException catch (e) {
      if (mounted) say(context, e.message ?? 'Could not load your account.');
    }
  }

  /// Stores the list and shows a popup for anything that arrived just now.
  void received(QuerySnapshot<Map<String, dynamic>> s,
      void Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>) store, String title) {
    if (!mounted) return;
    setState(() => store(s.docs));
    for (final change in s.docChanges) {
      final d = change.doc.data();
      final time = (d?['createdAt'] as Timestamp?)?.toDate();
      if (change.type == DocumentChangeType.added && time != null && time.isAfter(startedAt)) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.vibrate();
        say(context, '$title: ${d!['text']}');
      }
    }
  }

  int get unread => [...news, ...inbox].where((doc) {
        final time = (doc.data()['createdAt'] as Timestamp?)?.toDate();
        return time != null && time.isAfter(seenAt);
      }).length;

  Future<void> sendChat() async {
    final text = chatText.text.trim();
    if (text.isEmpty) return;
    // Ask for the game name once, then remember it on the account.
    var name = FirebaseAuth.instance.currentUser?.displayName ?? '';
    if (name.isEmpty) {
      final v = await askFields(context, 'Your game name', ['IGN']);
      if (v == null || !mounted) return;
      name = v[0];
      try {
        await FirebaseAuth.instance.currentUser?.updateDisplayName(name);
      } on FirebaseAuthException catch (e) {
        if (mounted) say(context, e.message ?? 'Could not save your name.');
        return;
      }
    }
    if (!mounted) return;
    final reply = replyTo;
    chatText.clear();
    setState(() => replyTo = null);
    await save(
        context,
        () => postsRef.add({
              'uid': widget.user.uid,
              'name': name,
              'text': text,
              if (reply != null) 'replyName': reply['name'],
              if (reply != null) 'replyText': reply['text'],
              'createdAt': FieldValue.serverTimestamp(),
            }));
  }

  void openPage(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> chatMenu(String postId, Map<String, dynamic> d) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(backgroundColor: panel, title: Text('${d['name']}'), children: [
        for (final option in ['Profile', 'Report message', 'Block player'])
          SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, option), child: Text(option)),
      ]),
    );
    if (!mounted || choice == null) return;
    if (choice == 'Profile') {
      openPage(ProfilePage(d['uid']));
    } else if (choice == 'Report message') {
      final sent = await save(
          context,
          () => db.collection('chatReports').doc('${postId}_${widget.user.uid}').set({
                'from': widget.user.uid,
                'uid': d['uid'],
                'name': d['name'],
                'text': d['text'],
                'post': postId,
              }));
      if (sent && mounted) say(context, 'Reported to the host.');
    } else if (await confirm(context, 'Block ${d['name']}? Their messages will be hidden.') &&
        mounted) {
      await save(
          context,
          () => myRef.update({
                'blocked': FieldValue.arrayUnion([d['uid']])
              }));
    }
  }

  Widget bubble(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final mine = d['uid'] == widget.user.uid;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        decoration: BoxDecoration(
            color: mine ? const Color(0xFF1D3A6E) : panel,
            borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${d['name']}',
              style: TextStyle(fontWeight: FontWeight.bold, color: mine ? gold : green)),
          if (d['replyText'] != null)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: Colors.black26, borderRadius: BorderRadius.circular(8)),
              child: Text('${d['replyName']}: ${d['replyText']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60)),
            ),
          const SizedBox(height: 4),
          Text('${d['text']}', style: const TextStyle(fontSize: 16)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.reply, size: 18, color: Colors.white70),
                onPressed: () => setState(() => replyTo = d)),
            if (!mine)
              IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.more_horiz, size: 18, color: Colors.white70),
                  onPressed: () => chatMenu(doc.id, d)),
            if (isHost || mine)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline, size: 18, color: red),
                onPressed: () async {
                  if (await confirm(context, 'Delete this message?') && mounted) {
                    await save(context, doc.reference.delete);
                  }
                },
              ),
          ]),
        ]),
      ),
    );
  }

  Future<void> announce() async {
    final v = await askFields(context, 'New announcement', ['Message'], lines: 4);
    if (v == null || !mounted) return;
    await save(context, () => newsRef.add(message(v[0])));
  }

  Future<void> editRules(String old) async {
    final v = await askFields(context, 'Rules', ['Write the rules'], lines: 10, initial: [old]);
    if (v == null || !mounted) return;
    await save(context, () => contentRef('rules').set({'text': v[0]}));
  }

  Widget chip(IconData icon, String label, int value) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
              color: const Color(0x55000000), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Icon(icon, color: gold, size: 18),
            Text('$value',
                style: const TextStyle(
                    color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );

  Widget banner() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFF5A1F), Color(0xFFB0135A), Color(0xFF3B1670)]),
          boxShadow: const [
            BoxShadow(color: Color(0x55FF5A1F), blurRadius: 20, offset: Offset(0, 8))
          ],
        ),
        child: Column(children: [
          Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.white,
              child: Text('${widget.user.email ?? 'P'}'.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                      color: Color(0xFFB0135A), fontSize: 22, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${widget.user.email ?? 'Player'}'.split('@').first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                const Text('Drop in. Take the win.',
                    style: TextStyle(color: Colors.white70)),
              ]),
            ),
            const Icon(Icons.local_fire_department, size: 40, color: gold),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            chip(Icons.toll, tr('Points'), points),
            chip(Icons.card_giftcard, tr('Free points'), bonus),
            chip(Icons.emoji_events, tr('Winnings (Rs)'), winnings),
          ]),
        ]),
      );

  Widget detail(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: Colors.white54),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Colors.white70)),
      ]);

  Widget matchCard(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final filled = (d['teams'] as Map).length;
    final fee = (d['fee'] ?? 0) as int;
    final slots = slotsOf(d);
    final full = filled >= slots;
    final booked = (d['teams'] as Map).containsKey(widget.user.uid);
    return glowCard(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => MatchPage(doc.id, widget.user.uid, isHost))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          matchBanner(d['banner'] as String?,
              height: 150, start: (d['startAt'] as Timestamp?)?.toDate(),
              label: typeNames[typeOf(d)]!.toUpperCase()),
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                  color: fee == 0 ? blue : gold, borderRadius: BorderRadius.circular(20)),
              child: Text(fee == 0 ? 'FREE' : '$fee POINTS',
                  style: TextStyle(
                      color: fee == 0 ? Colors.white : Colors.black,
                      fontSize: 12,
                      fontWeight: FontWeight.w900)),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        heading(d['title']),
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 4, children: [
          detail(Icons.schedule, '${d['time']}'),
          detail(Icons.map, '${d['map']}'),
          if (typeOf(d) != 'scrim')
            detail(Icons.groups, teamNames[teamSizeOf(d)]!),
        ]),
        if (d['startAt'] != null) ...[
          const SizedBox(height: 10),
          Countdown(startOf(d)!, size: 22),
        ],
        if (poolTitle(d).isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(poolTitle(d),
              style: const TextStyle(color: gold, fontSize: 22, fontWeight: FontWeight.w900)),
          if (poolDetail(d).isNotEmpty)
            Text(poolDetail(d), style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
              value: filled / slots,
              minHeight: 8,
              color: full ? red : green,
              backgroundColor: Colors.white12),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text('$filled/$slots SLOTS FILLED',
                style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                    colors: booked
                        ? const [blue, violet]
                        : full
                            ? const [red, Color(0xFF7F1D1D)]
                            : const [green, Color(0xFF15803D)])),
            child: Text(booked ? 'BOOKED' : full ? 'FULL' : 'JOIN NOW',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          ),
        ]),
      ]),
    );
  }

  Future<void> publishUpdate({required bool force}) async {
    final question = force
        ? 'Force everyone to update to version $buildNumber?'
        : 'Show players that version $buildNumber is available?';
    if (!await confirm(context, question) || !mounted) return;
    final data = {'latest': buildNumber, if (force) 'min': buildNumber};
    final saved = await save(
        context, () => contentRef('update').set(data, SetOptions(merge: true)));
    if (saved && mounted) say(context, 'Done.');
  }

  /// Shown when this version is too old to use.
  Widget updateScreen() => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.system_update, size: 80, color: orange),
              heading('Please update'),
              const SizedBox(height: 12),
              const Text('This version is too old. Download the new one, then tap Install.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              bigButton('UPDATE', () => openLink(downloadUrl, downloadUrl), color: green),
            ]),
          ),
        ),
      );

  Widget matchesTab() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: matchStream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          final cutoff = DateTime.now().subtract(const Duration(hours: 3));
          DateTime? start(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
              (doc.data()['startAt'] as Timestamp?)?.toDate();
          int open(String type) => docs.where((doc) {
                final time = start(doc);
                return typeOf(doc.data()) == type && (time == null || !time.isBefore(cutoff));
              }).length;
          final shown = docs.where((doc) {
            if (typeOf(doc.data()) != mode) return false;
            final time = start(doc);
            final past = time != null && time.isBefore(cutoff);
            return past == showPast;
          }).toList()
            ..sort((a, b) {
              final x = start(a) ?? DateTime(2100);
              final y = start(b) ?? DateTime(2100);
              return showPast ? y.compareTo(x) : x.compareTo(y);
            });
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
            banner(),
            pinnedNotice(),
            nextMatch(
                docs,
                widget.user.uid,
                (id) => openPage(MatchPage(id, widget.user.uid, isHost))),
            if (buildNumber > 0 && buildNumber < latestBuild)
              bigButton('UPDATE AVAILABLE', () => openLink(downloadUrl, downloadUrl), color: blue),
            Row(children: [
              modeCard(Icons.groups, 'SCRIM', '${open('scrim')} open', orange, mode == 'scrim',
                  () => setState(() => mode = 'scrim')),
              modeCard(Icons.shield, 'SURVIVAL', '${open('survival')} open', green,
                  mode == 'survival', () => setState(() => mode = 'survival')),
              modeCard(Icons.gps_fixed, 'PER KILL', '${open('perkill')} open', red,
                  mode == 'perkill', () => setState(() => mode = 'perkill')),
            ]),
            const SizedBox(height: 14),
            glowCard(
              edge: violet,
              onTap: () => openPage(ChallengesPage(widget.user.uid, isHost)),
              child: Row(children: [
                const Icon(Icons.sports_mma, size: 32, color: violet),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('CS / LONE WOLF ${tr('CHALLENGES')}',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              roundButton(Icons.leaderboard, tr('TOP PLAYERS'), blue,
                  () => openPage(const LeaderboardPage())),
              roundButton(Icons.card_giftcard, tr('FREE POINTS AND REFERRAL'), orange,
                  () => openPage(RewardsPage(widget.user.uid))),
              roundButton(Icons.history, tr('MY HISTORY'), violet,
                  () => openPage(HistoryPage(widget.user.uid))),
            ]),
            bigButton('TOURNAMENTS', () => openPage(BracketsPage(isHost)), color: blue),
            if (isHost)
              TextButton(
                  onPressed: () => editPin(context), child: const Text('Edit pinned message')),
            const SizedBox(height: 16),
            heading('${typeNames[mode]} matches', size: 18),
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: Text(
                  mode == 'survival'
                      ? 'Stay alive. The top 4 win prizes.'
                      : mode == 'perkill'
                          ? 'Every kill wins money.'
                          : 'Squad matches. The best teams win prizes.',
                  style: const TextStyle(color: Colors.white60)),
            ),
            if (isHost)
              Wrap(children: [
                TextButton(
                    onPressed: () => openPage(const DailyPlansPage()),
                    child: const Text('Daily rooms')),
                TextButton(
                    onPressed: () => setState(() => showPast = !showPast),
                    child: Text(showPast ? 'Show upcoming matches' : 'Show old matches')),
              ]),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text('No ${typeNames[mode]} matches yet.'),
              ),
            for (final doc in shown) matchCard(doc),
            schedule(docs),
          ]);
        },
      );

  Widget teamsTab() => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: TextFormField(
            initialValue: search,
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, color: blue),
                hintText: 'Search name or message',
                helperText: 'You can search for a team, or players for your team.',
                isDense: true,
                border: OutlineInputBorder()),
            onChanged: (value) => setState(() => search = value),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: postStream,
            builder: (context, snap) {
              if (snap.hasError) return const Center(child: Text('Could not load messages.'));
              final docs = (snap.data?.docs ?? []).where((doc) {
                final d = doc.data();
                if (blocked.contains(d['uid'])) return false;
                return '${d['name']} ${d['text']}'.toLowerCase().contains(search.toLowerCase());
              }).toList();
              if (docs.isEmpty) return const Center(child: Text('No messages yet.'));
              // Newest message at the bottom, like a chat.
              return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, i) => bubble(docs[i]));
            },
          ),
        ),
        if (replyTo != null)
          ListTile(
            dense: true,
            tileColor: panel,
            leading: const Icon(Icons.reply, color: blue),
            title: Text('Replying to ${replyTo!['name']}'),
            subtitle: Text('${replyTo!['text']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
                icon: const Icon(Icons.close), onPressed: () => setState(() => replyTo = null)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: chatText,
                minLines: 1,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Message',
                    filled: true,
                    fillColor: panel,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none)),
              ),
            ),
            IconButton(onPressed: sendChat, icon: const Icon(Icons.send, color: blue)),
          ]),
        ),
      ]);

  Widget messageCard(QueryDocumentSnapshot<Map<String, dynamic>> doc, bool public) {
    final d = doc.data();
    final warning = d['warning'] == true;
    return glowCard(
      edge: warning ? red : (public ? blue : green),
      onLongPress: isHost && public ? () => changeNews(doc) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        heading(warning ? 'Warning' : (public ? 'Announcement' : 'For you'), size: 14),
        const SizedBox(height: 6),
        Text(d['text']),
      ]),
    );
  }

  Future<void> changeNews(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final v = await askFields(context, 'Edit (empty deletes it)', ['Message'],
        lines: 4, initial: ['${doc.data()['text']}'], optional: {0});
    if (v == null || !mounted) return;
    await save(
        context,
        () => v[0].isEmpty ? doc.reference.delete() : doc.reference.update({'text': v[0]}));
  }

  Widget newsTab() {
    final all = [
      for (final doc in news) (doc, true),
      for (final doc in inbox) (doc, false),
    ];
    int time((QueryDocumentSnapshot<Map<String, dynamic>>, bool) item) =>
        (item.$1.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
    all.sort((a, b) => time(b).compareTo(time(a)));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
      if (all.isEmpty) const Text('No announcements yet.'),
      if (isHost && news.isNotEmpty) const Text('Press and hold an announcement to edit or delete it.'),
      for (final item in all) messageCard(item.$1, item.$2),
    ]);
  }

  Widget rulesTab() => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: contentRef('rules').snapshots(),
        builder: (context, snap) {
          final text = (snap.data?.data()?['text'] ?? '') as String;
          return ListView(padding: const EdgeInsets.all(16), children: [
            heading('Rules'),
            const SizedBox(height: 12),
            Text(text.isEmpty ? 'No rules yet.' : text),
            const SizedBox(height: 24),
            if (isHost) ...[
              bigButton(text.isEmpty ? 'ADD RULES' : 'EDIT RULES', () => editRules(text)),
              if (text.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    if (await confirm(context, 'Delete all rules?') && mounted) {
                      await save(context, contentRef('rules').delete);
                    }
                  },
                  child: const Text('Delete rules'),
                ),
            ],
          ]);
        },
      );

  Future<void> uploadQr() async {
    final image = await pickImage(context);
    if (image == null || !mounted) return;
    if (await save(context, () => contentRef('qr').set({'image': image})) && mounted) {
      say(context, 'QR saved.');
    }
  }

  Future<void> sendPayment() async {
    final v = await askFields(context, 'Amount you paid (at least Rs $minDeposit)', ['Rupees'],
        numbers: true);
    if (v == null || !mounted) return;
    final amount = int.tryParse(v[0]);
    if (amount == null || amount < minDeposit) {
      say(context, 'The minimum deposit is Rs $minDeposit.');
      return;
    }
    say(context, 'Now choose your payment screenshot.');
    final image = await pickImage(context);
    if (image == null || !mounted) return;
    final sent = await save(
        context,
        () => requestsRef.add({
              'type': 'deposit',
              'uid': widget.user.uid,
              'email': widget.user.email,
              'amount': amount,
              'image': image,
              'status': 'pending',
              'createdAt': FieldValue.serverTimestamp(),
            }));
    if (sent && mounted) say(context, 'Sent. The host will check it.');
  }

  Future<void> withdraw() async {
    final v = await askFields(context, 'Withdraw (at least Rs $minWithdraw)',
        ['Amount', 'Your eSewa or Khalti number']);
    if (v == null || !mounted) return;
    final amount = int.tryParse(v[0]);
    if (amount == null || amount < minWithdraw) {
      say(context, 'The minimum withdraw is Rs $minWithdraw.');
      return;
    }
    if (amount > winnings) {
      say(context, 'You can only withdraw your winnings: Rs $winnings.');
      return;
    }
    final request = requestsRef.doc();
    final batch = db.batch();
    batch.set(request, {
      'type': 'withdraw',
      'uid': widget.user.uid,
      'email': widget.user.email,
      'amount': amount,
      'number': v[1],
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(
        myRef, {'winnings': FieldValue.increment(-amount), 'lastRequest': request.id});
    if (await save(context, batch.commit) && mounted) {
      say(context, 'Withdraw request sent to the host.');
    }
  }

  Future<void> openLink(String link, String copy) async {
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: copy));
      if (mounted) say(context, 'Copied $copy');
    }
  }

  Widget balance(String label, int value, IconData icon) => Expanded(
        child: glowCard(
          child: Column(children: [
            Icon(icon, color: gold),
            Text('$value',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
            Text(label, style: const TextStyle(color: Colors.white60)),
          ]),
        ),
      );

  Widget accountTab() => ListView(padding: const EdgeInsets.all(16), children: [
        heading(isHost ? 'Host account' : 'My account'),
        Text('${widget.user.email}', style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 14),
        Row(children: [
          balance(tr('Points'), points, Icons.toll),
          const SizedBox(width: 8),
          balance(tr('Free points'), bonus, Icons.card_giftcard),
          const SizedBox(width: 8),
          balance(tr('Winnings (Rs)'), winnings, Icons.emoji_events),
        ]),
        bigButton(tr('MY PROFILE'), () => openPage(ProfilePage(widget.user.uid)), color: blue),
        bigButton(tr('MY HISTORY'), () => openPage(HistoryPage(widget.user.uid)), color: blue),
        bigButton(tr('FREE POINTS AND REFERRAL'), () => openPage(RewardsPage(widget.user.uid))),
        bigButton(tr('HOW TO USE'), () => openPage(const TutorialPage()), color: green),
        SwitchListTile(
            title: const Text('नेपाली भाषा (Nepali)'),
            value: nepali,
            onChanged: (on) =>
                save(context, () => myRef.update({'lang': on ? 'ne' : 'en'}))),
        if (isHost) ...[
          bigButton('HOST DASHBOARD', () => openPage(const DashboardPage())),
          bigButton('CHAT REPORTS', () => openPage(const ChatReportsPage()), color: red),
        ],
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: contentRef('qr').snapshots(),
          builder: (context, snap) {
            final image = snap.data?.data()?['image'] as String?;
            if (image == null) return const Text('The host has not added a QR yet.');
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Image.memory(base64Decode(image), height: 280, gaplessPlayback: true),
            );
          },
        ),
        paymentInfo(),
        if (isHost) ...[
          bigButton('EARNINGS REPORT', () => openPage(const EarningsPage()), color: green),
          bigButton('WEEKLY TOP 3 PRIZE', () => openPage(const WeeklyPrizePage())),
          bigButton('PAYMENT NUMBERS AND BONUS', () => editPayment(context), color: blue),
          bigButton('CHANGE PAYMENT QR', uploadQr),
          bigButton(
              'PAYMENT REQUESTS',
              () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const RequestsPage()))),
          bigButton(
              'PLAYERS',
              () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const PlayersPage()))),
        ] else ...[
          bigButton('I HAVE PAID (min Rs $minDeposit)', sendPayment, color: green),
          bigButton('WITHDRAW WINNINGS (min Rs $minWithdraw)', withdraw, color: blue),
          const Text('Only winnings can be withdrawn.',
              style: TextStyle(color: Colors.white60)),
        ],
        if (isHost && buildNumber > 0) ...[
          const SizedBox(height: 8),
          bigButton('OFFER THIS VERSION AS UPDATE', () => publishUpdate(force: false),
              color: blue),
          bigButton('FORCE EVERYONE TO UPDATE', () => publishUpdate(force: true), color: red),
        ],
        const Text('App version $buildNumber', style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 20),
        heading(tr('Customer service'), size: 16),
        ListTile(
          leading: const Icon(Icons.chat, color: orange),
          title: const Text('WhatsApp'),
          subtitle: const Text(supportWhatsApp),
          onTap: () => openLink('https://wa.me/977$supportWhatsApp', supportWhatsApp),
        ),
        ListTile(
          leading: const Icon(Icons.email, color: orange),
          title: const Text('Email'),
          subtitle: const Text(supportEmail),
          onTap: () => openLink('mailto:$supportEmail', supportEmail),
        ),
        TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: widget.user.uid)),
            child: const Text('Copy my ID')),
        TextButton(
            onPressed: () async {
              if (!await confirm(context, 'Do you want to log out?')) return;
              // Do not wait for these. On slow internet they delay the logout.
              final messaging = FirebaseMessaging.instance;
              messaging
                  .unsubscribeFromTopic('user_${widget.user.uid}')
                  .catchError((Object _) {});
              messaging.unsubscribeFromTopic('hosts').catchError((Object _) {});
              await FirebaseAuth.instance.signOut();
            },
            child: Text(tr('Log out'))),
      ]);

  void openTab(int i) {
    setState(() => tab = i);
    if (i == 2) save(context, () => myRef.update({'seenAt': FieldValue.serverTimestamp()}));
  }

  @override
  Widget build(BuildContext context) {
    if (buildNumber > 0 && buildNumber < minBuild) return updateScreen();
    return mainScreen();
  }

  Widget mainScreen() => Scaffold(
        appBar: AppBar(title: heading('Nepal Scrim Arena', size: 18)),
        body: switch (tab) {
          0 => matchesTab(),
          1 => teamsTab(),
          2 => newsTab(),
          3 => rulesTab(),
          _ => accountTab(),
        },
        floatingActionButton: isHost && (tab == 0 || tab == 2)
            ? FloatingActionButton.extended(
                onPressed: tab == 0 ? () => openPage(const RoomForm()) : announce,
                icon: const Icon(Icons.add),
                label: Text(tab == 0 ? 'Rooms' : 'Announce'))
            : null,
        bottomNavigationBar: NavigationBar(
          backgroundColor: panel,
          indicatorColor: Colors.white12,
          selectedIndex: tab,
          onDestinationSelected: openTab,
          destinations: [
            NavigationDestination(icon: const Icon(Icons.sports_esports, color: orange), label: tr('Matches')),
            NavigationDestination(icon: const Icon(Icons.forum, color: blue), label: tr('Players')),
            NavigationDestination(
                icon: Badge(
                    isLabelVisible: unread > 0 && tab != 2,
                    label: Text('$unread'),
                    child: const Icon(Icons.notifications, color: red)),
                label: tr('News')),
            NavigationDestination(icon: const Icon(Icons.gavel, color: green), label: tr('Rules')),
            NavigationDestination(
                icon: const Icon(Icons.account_circle, color: gold), label: tr('Account')),
          ],
        ),
      );
}

class RequestsPage extends StatelessWidget {
  const RequestsPage({super.key});

  /// Changes a pending request and tells the player, only once.
  Future<void> finish(BuildContext context, DocumentReference<Map<String, dynamic>> request,
      String uid, String status, Map<String, dynamic> wallet, String text) async {
    final userRef = usersRef.doc(uid);
    await save(
        context,
        () => db.runTransaction((tx) async {
              final fresh = await tx.get(request);
              if (fresh.data()?['status'] != 'pending') return;
              tx.update(request,
                  {'status': status, 'image': '', 'doneAt': FieldValue.serverTimestamp()});
              if (wallet.isNotEmpty) tx.update(userRef, wallet);
              tx.set(userRef.collection('inbox').doc(),
                  message(text, warning: status == 'rejected'));
            }));
  }

  Future<void> approve(
      BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data();
    if (d['type'] == 'withdraw') {
      if (!await confirm(context, 'Have you sent Rs ${d['amount']}?') || !context.mounted) {
        return;
      }
      await finish(context, doc.reference, d['uid'], 'approved', {},
          'Your withdraw of Rs ${d['amount']} was paid.');
      return;
    }
    final v = await askFields(context, 'Points to add', ['Points'],
        numbers: true, initial: ['${d['amount']}']);
    if (v == null || !context.mounted) return;
    final add = int.tryParse(v[0]);
    if (add == null || add <= 0) {
      say(context, 'Enter a whole number.');
      return;
    }
    var bonusPoints = 0;
    try {
      final pay = (await contentRef('pay').get()).data();
      final min = (pay?['bonusMin'] ?? 0) as int;
      if (min > 0 && (d['amount'] as int) >= min) {
        bonusPoints = (pay?['bonusPoints'] ?? 0) as int;
      }
    } on FirebaseException {
      bonusPoints = 0;
    }
    if (!context.mounted) return;
    await finish(
        context,
        doc.reference,
        d['uid'],
        'approved',
        {
          'points': FieldValue.increment(add),
          if (bonusPoints > 0) 'bonus': FieldValue.increment(bonusPoints),
        },
        '$add points added to your account.'
        '${bonusPoints > 0 ? ' Bonus: $bonusPoints free points.' : ''}');
  }

  Future<void> reject(
      BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    if (!await confirm(context, 'Reject this request?') || !context.mounted) return;
    final d = doc.data();
    final withdrawal = d['type'] == 'withdraw';
    await finish(
        context,
        doc.reference,
        d['uid'],
        'rejected',
        withdrawal ? {'winnings': FieldValue.increment(d['amount'])} : {},
        withdrawal
            ? 'Your withdraw was not accepted. The money is back in your winnings.'
            : 'Your payment was not accepted. Contact the host.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Payment requests', size: 18)),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: requestsRef.where('status', isEqualTo: 'pending').snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final docs = snap.data!.docs;
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (docs.isEmpty) const Text('No new requests.'),
              for (final doc in docs)
                glowCard(
                  edge: doc.data()['type'] == 'withdraw' ? gold : orange,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    heading(doc.data()['type'] == 'withdraw' ? 'Withdraw' : 'Deposit', size: 14),
                    Text('${doc.data()['email']}\nRs ${doc.data()['amount']}'),
                    if (doc.data()['type'] == 'withdraw')
                      SelectableText('Send to: ${doc.data()['number']}',
                          style: const TextStyle(color: gold, fontSize: 18))
                    else
                      Image.memory(base64Decode(doc.data()['image']),
                          height: 360, gaplessPlayback: true),
                    const SizedBox(height: 8),
                    Row(children: [
                      FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: green),
                          onPressed: () => approve(context, doc),
                          child: Text(doc.data()['type'] == 'withdraw' ? 'Paid' : 'Approve')),
                      const SizedBox(width: 12),
                      OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: red),
                          onPressed: () => reject(context, doc), child: const Text('Reject')),
                    ]),
                  ]),
                ),
            ]);
          },
        ),
      );
}

class PlayersPage extends StatelessWidget {
  const PlayersPage({super.key});

  /// Adds or removes points or winnings. A balance never goes below 0.
  Future<void> change(BuildContext context, String uid, String field, bool remove) async {
    final word = field == 'points' ? 'points' : 'winnings';
    final v = await askFields(
        context, '${remove ? 'Remove' : 'Add'} $word', ['Amount'], numbers: true);
    if (v == null || !context.mounted) return;
    final amount = int.tryParse(v[0]);
    if (amount == null || amount <= 0) {
      say(context, 'Enter a whole number.');
      return;
    }
    final userRef = usersRef.doc(uid);
    final done = await save(
        context,
        () => db.runTransaction((tx) async {
              final have = ((await tx.get(userRef)).data()?[field] ?? 0) as int;
              final result = remove ? (amount > have ? 0 : have - amount) : have + amount;
              final changed = (result - have).abs();
              if (changed == 0) return;
              tx.update(userRef, {field: result});
              tx.set(
                  userRef.collection('inbox').doc(),
                  message('$changed $word ${remove ? 'removed from' : 'added to'} your account.',
                      warning: remove));
            }));
    if (done && context.mounted) say(context, 'Done.');
  }

  Future<void> warn(BuildContext context, String uid) async {
    final v = await askFields(context, 'Send warning', ['Reason'], lines: 3);
    if (v == null || !context.mounted) return;
    final sent = await save(context,
        () => usersRef.doc(uid).collection('inbox').add(message(v[0], warning: true)));
    if (sent && context.mounted) say(context, 'Warning sent.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: heading('Players', size: 18)),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: usersRef.orderBy('email').snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final doc in snap.data!.docs)
                glowCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${doc.data()['email']}'),
                    Text(
                        '${doc.data()['points']} points  |  ${doc.data()['bonus'] ?? 0} free  |  Rs ${doc.data()['winnings'] ?? 0} winnings',
                        style: const TextStyle(color: gold)),
                    Wrap(children: [
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: green),
                          onPressed: () => change(context, doc.id, 'points', false),
                          child: const Text('Add points')),
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: red),
                          onPressed: () => change(context, doc.id, 'points', true),
                          child: const Text('Remove points')),
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: green),
                          onPressed: () => change(context, doc.id, 'winnings', false),
                          child: const Text('Add winnings')),
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: red),
                          onPressed: () => change(context, doc.id, 'winnings', true),
                          child: const Text('Remove winnings')),
                      TextButton(
                          style: TextButton.styleFrom(foregroundColor: red),
                          onPressed: () => warn(context, doc.id), child: const Text('Warn')),
                    ]),
                  ]),
                ),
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

  Future<void> setRoom(Map teams, String title) async {
    final v = await askFields(context, 'Room details', ['Room ID', 'Password']);
    if (v == null || !mounted) return;
    final batch = db.batch();
    batch.set(roomRef, {'roomId': v[0], 'password': v[1]});
    batch.update(ref, {'roomAt': FieldValue.serverTimestamp()});
    for (final uid in teams.keys) {
      batch.set(usersRef.doc(uid as String).collection('inbox').doc(),
          message('Room ID and password are ready for $title. Open the match.'));
    }
    await save(context, batch.commit);
  }

  /// Deleting a match with no results gives the booking points back.
  Future<void> deleteMatch(Map teams, int fee, bool played, String title) async {
    final refund = !played && fee > 0;
    final question =
        refund ? 'Delete match and return points to teams?' : 'Delete this match?';
    if (!await confirm(context, question) || !mounted) return;
    final batch = db.batch();
    if (refund) {
      for (final uid in teams.keys) {
        final userRef = usersRef.doc(uid as String);
        final pocket = (teams[uid] as Map)['paid'] == 'bonus' ? 'bonus' : 'points';
        batch.update(userRef, {pocket: FieldValue.increment(fee)});
        batch.set(userRef.collection('inbox').doc(),
            message('$title was removed. $fee points returned.'));
      }
    }
    batch.delete(roomRef);
    batch.delete(ref);
    Navigator.pop(context);
    await batch.commit();
  }

  Future<void> editNote(String old) async {
    final v = await askFields(context, 'Match note or rules', ['Note'],
        lines: 6, initial: [old], optional: {0});
    if (v == null || !mounted) return;
    await save(context, () => ref.update({'note': v[0]}));
  }

  Future<void> changeBanner() async {
    final image = await pickImage(context, limit: 400000);
    if (image == null || !mounted) return;
    await save(context, () => ref.update({'banner': image}));
  }

  Widget roomCard(bool canSee, Map teams, String title) => glowCard(
        edge: blue,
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
                onPressed: () => setRoom(teams, title),
                icon: const Icon(Icons.key),
                label: const Text('Set room')),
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
          final title = d['title'] as String;
          final fee = (d['fee'] ?? 0) as int;
          final booked = teams.containsKey(widget.uid);
          final note = (d['note'] ?? '') as String;
          final full = teams.length >= slotsOf(d);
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
              title: heading(title, size: 18),
              actions: [
                IconButton(
                    icon: const Icon(Icons.share, color: blue),
                    onPressed: () => share(context,
                        '$title - ${d['time']} - ${d['map']}. Book your slot on Nepal Scrim Arena: $websiteUrl')),
                if (widget.isHost)
                  IconButton(
                      icon: const Icon(Icons.edit, color: gold),
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => RoomForm(match: snap.data)))),
                if (widget.isHost)
                  IconButton(
                      onPressed: () => deleteMatch(
                          teams, fee, results.isNotEmpty || d['paid'] == true, title),
                      icon: const Icon(Icons.delete_outline)),
              ],
            ),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              matchBanner(d['banner'] as String?,
                  height: 180,
                  start: (d['startAt'] as Timestamp?)?.toDate(),
                  label: typeNames[typeOf(d)]!.toUpperCase()),
              const SizedBox(height: 12),
              Text('${d['time']}  |  ${d['map']}  |  ${fee == 0 ? 'Free' : '$fee points'}',
                  style: const TextStyle(color: Colors.white60)),
              if (d['startAt'] != null) ...[
                const SizedBox(height: 8),
                Countdown(startOf(d)!, size: 28),
              ],
              if (poolTitle(d).isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(poolTitle(d),
                    style: const TextStyle(
                        color: gold, fontSize: 26, fontWeight: FontWeight.w900)),
                if (poolDetail(d).isNotEmpty)
                  Text(poolDetail(d), style: const TextStyle(color: Colors.white70)),
              ],
              const SizedBox(height: 4),
              Text('${teamNames[teamSizeOf(d)]}', style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 14),
              if (note.isNotEmpty)
                glowCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    heading('Match rules', size: 16),
                    const SizedBox(height: 6),
                    Text(note),
                  ]),
                ),
              if (widget.isHost)
                Wrap(children: [
                  TextButton(onPressed: () => editNote(note), child: const Text('Edit note')),
                  TextButton(onPressed: changeBanner, child: const Text('Change banner')),
                  TextButton(
                      onPressed: () => messageRoom(context, teams, title),
                      child: const Text('Message players')),
                ]),
              roomCard(canSee, teams, title),
              bigButton(tr(booked ? 'SLOT BOOKED' : full ? 'MATCH FULL' : 'BOOK SLOT'),
                  booked || full
                      ? null
                      : () => bookRoom(context, ref, d, widget.uid),
                  color: green),
              if (canCancel(d, widget.uid))
                TextButton(
                    style: TextButton.styleFrom(foregroundColor: red),
                    onPressed: () => cancelBooking(context, ref, d, widget.uid),
                    child: const Text('Cancel my booking')),
              if (full && !booked)
                ((d['waiting'] ?? {}) as Map).containsKey(widget.uid)
                    ? TextButton(
                        onPressed: () => setWaiting(context, ref, widget.uid, false),
                        child: const Text('You are on the waiting list. Tap to leave.'))
                    : bigButton(
                        'JOIN WAITING LIST',
                        () => setWaiting(context, ref, widget.uid, true),
                        color: blue),
              const SizedBox(height: 12),
              heading('Leaderboard'),
              const SizedBox(height: 4),
              Text(
                  widget.isHost
                      ? 'Tap a team to enter its result. Then pay the prizes.'
                      : 'Results are added by the host.',
                  style: const TextStyle(color: Colors.white60)),
              const SizedBox(height: 12),
              if (ids.isEmpty) const Text('No teams yet.'),
              for (var i = 0; i < ids.length; i++)
                teamCard(i, ids[i], teams[ids[i]] as Map, results[ids[i]] as Map?, d),
              if (widget.isHost && cashOf(d) && results.isNotEmpty)
                bigButton(d['paid'] == true ? 'PRIZES PAID' : 'PAY PRIZES',
                    d['paid'] == true ? null : () => payPrizes(context, ref, d),
                    color: green),
            ]),
          );
        },
      );

  Widget teamCard(int i, String id, Map team, Map? result, Map<String, dynamic> d) {
    final perKill = typeOf(d) == 'perkill';
    final winner = i == 0 && result != null;
    return glowCard(
      edge: winner ? gold : Colors.white12,
      onTap: widget.isHost
          ? () => enterResult(context, ref, d, id, team['name'])
          : null,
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
          Text(
              perKill ? 'Rs ${result?['points'] ?? '-'}' : '${result?['points'] ?? '-'} PTS',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: orange)),
          Text('${result?['kills'] ?? 0} kills', style: const TextStyle(color: Colors.white60)),
        ]),
      ]),
    );
  }
}

Future<bool> confirm(BuildContext context, String question) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: panel,
        title: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Yes')),
        ],
      ),
    ) ??
    false;

/// Shows a dialog with one box per label. Returns null if cancelled.
Future<List<String>?> askFields(BuildContext context, String title, List<String> labels,
    {bool numbers = false,
    int lines = 1,
    List<String>? initial,
    Set<int> optional = const {}}) {
  final values = initial == null ? List.filled(labels.length, '') : [...initial];
  return showDialog<List<String>>(
    context: context,
    builder: (dialog) => AlertDialog(
      backgroundColor: panel,
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < labels.length; i++)
            TextFormField(
              initialValue: values[i],
              maxLines: lines,
              decoration: InputDecoration(labelText: labels[i]),
              keyboardType: numbers
                  ? TextInputType.number
                  : lines > 1
                      ? TextInputType.multiline
                      : TextInputType.text,
              onChanged: (s) => values[i] = s.trim(),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final complete = [
              for (var i = 0; i < values.length; i++)
                values[i].isNotEmpty || optional.contains(i)
            ].every((ok) => ok);
            if (complete) Navigator.pop(dialog, values);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
