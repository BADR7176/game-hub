import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FrameTiming;
import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const channel = MethodChannel('hub');
const bg = Color(0xFF07080F), panel = Color(0xFF11131F), cyan = Color(0xFF00E5FF);
const modes = [
  ('اقتصادي', Icons.eco, Color(0xFF2BFFA6)),
  ('متوازن', Icons.balance, cyan),
  ('وحش الأداء', Icons.local_fire_department, Color(0xFFFF1F3D)),
];
late SharedPreferences prefs;
final mode = ValueNotifier<int>(1);
final showFps = ValueNotifier<bool>(false);
Color get accent => modes[mode.value].$3;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  mode.value = prefs.getInt('mode') ?? 1;
  showFps.value = prefs.getBool('fps') ?? false;
  runApp(const App());
}

BoxDecoration glow([Color? c]) => BoxDecoration(
      color: panel,
      borderRadius: const BorderRadiusDirectional.only(
          topStart: Radius.circular(22), bottomEnd: Radius.circular(22), topEnd: Radius.circular(4), bottomStart: Radius.circular(4)),
      border: Border.all(color: (c ?? accent).withValues(alpha: .6)),
      boxShadow: [BoxShadow(color: (c ?? accent).withValues(alpha: .25), blurRadius: 16)],
    );

void toast(BuildContext c, String t) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: mode,
        builder: (_, __, ___) {
          final base = ThemeData(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark).copyWith(primary: accent, surface: bg),
            scaffoldBackgroundColor: bg,
          );
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'Game Space',
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: base.copyWith(textTheme: GoogleFonts.cairoTextTheme(base.textTheme)),
            home: const Home(),
          );
        },
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0, frames = 0, fps = 0;
  Timer? timer;

  void count(List<FrameTiming> t) => frames += t.length;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(count);
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (showFps.value) setState(() => fps = frames);
      frames = 0;
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(count);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Stack(children: [
            IndexedStack(index: tab, children: const [GamesPage(), TurboPage(), CoachPage(), SettingsPage()]),
            ValueListenableBuilder(
              valueListenable: showFps,
              builder: (_, on, __) => on
                  ? PositionedDirectional(end: 8, top: 0, child: Text('إطارات التطبيق: $fps', style: TextStyle(color: accent)))
                  : const SizedBox(),
            ),
          ]),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: panel,
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.sports_esports), label: 'الألعاب'),
            NavigationDestination(icon: Icon(Icons.speed), label: 'الأداء'),
            NavigationDestination(icon: Icon(Icons.smart_toy), label: 'مساعد AI'),
            NavigationDestination(icon: Icon(Icons.settings), label: 'الإعدادات'),
          ],
        ),
      );
}

class StatusBar extends StatefulWidget {
  const StatusBar({super.key});
  @override
  State<StatusBar> createState() => _StatusBarState();
}

class _StatusBarState extends State<StatusBar> {
  String cpu = '—', ram = '—', temp = '—', bat = '—';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    read();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => read());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> read() async {
    try {
      final m = await File('/proc/meminfo').readAsString();
      int v(String k) => int.parse(RegExp('$k:\\s+(\\d+)').firstMatch(m)!.group(1)!);
      ram = '${(100 - v('MemAvailable') * 100 / v('MemTotal')).round()}%';
    } catch (_) {}
    try {
      var cur = 0, max = 0;
      for (var i = 0; i < Platform.numberOfProcessors; i++) {
        final d = '/sys/devices/system/cpu/cpu$i/cpufreq';
        cur += int.parse((await File('$d/scaling_cur_freq').readAsString()).trim());
        max += int.parse((await File('$d/cpuinfo_max_freq').readAsString()).trim());
      }
      cpu = '${(cur * 100 / max).round()}%';
    } catch (_) {}
    try {
      temp = '${(await channel.invokeMethod<double>('temp'))!.toStringAsFixed(1)}°';
    } catch (_) {}
    try {
      bat = '${await Battery().batteryLevel}%';
    } catch (_) {}
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: glow(),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final s in [('تردد CPU', cpu), ('RAM', ram), ('حرارة البطارية', temp), ('البطارية', bat)])
            Column(children: [
              Text(s.$2, style: TextStyle(color: accent, fontSize: 20, fontWeight: FontWeight.w900)),
              Text(s.$1, style: const TextStyle(fontSize: 11)),
            ]),
        ]),
      );
}

class GamesPage extends StatefulWidget {
  const GamesPage({super.key});
  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  List games = jsonDecode(prefs.getString('games') ?? '[]');

  void save() {
    prefs.setString('games', jsonEncode(games));
    setState(() {});
  }

  Future<void> add() async {
    try {
      final apps = (await channel.invokeListMethod('apps'))!;
      apps.sort((a, b) => (a['name'] as String).compareTo(b['name']));
      if (!mounted) return;
      final picked = await showModalBottomSheet(
        context: context,
        builder: (c) => ListView(children: [
          const ListTile(title: Text('اختر لعبة من تطبيقاتك')),
          for (final a in apps) ListTile(title: Text(a['name']), onTap: () => Navigator.pop(c, a)),
        ]),
      );
      if (picked != null && !games.any((g) => g['pkg'] == picked['pkg'])) {
        games.add({'name': picked['name'], 'pkg': picked['pkg']});
        save();
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذر قراءة التطبيقات');
    }
  }

  Future<void> boost(Map g) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1800),
          onEnd: () => Navigator.pop(c),
          builder: (_, v, __) => Material(
            color: Colors.transparent,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox.square(dimension: 150, child: CircularProgressIndicator(value: v, strokeWidth: 10, color: accent)),
              const SizedBox(height: 20),
              Text('تجهيز ${g['name']}  ${(v * 100).round()}%'),
            ]),
          ),
        ),
      ),
    );
    final ok = await channel.invokeMethod<bool>('launch', g['pkg']);
    if (ok != true && mounted) toast(context, 'اللعبة غير مثبتة');
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        const StatusBar(),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: add, icon: const Icon(Icons.add), label: const Text('إضافة لعبة')),
        if (games.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Text('مكتبتك فارغة. أضف أول لعبة.', textAlign: TextAlign.center)),
        for (final g in games)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(14),
            decoration: glow(),
            child: Row(children: [
              Icon(Icons.sports_esports, color: accent, size: 36),
              const SizedBox(width: 12),
              Expanded(child: Text(g['name'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
              IconButton(
                  tooltip: 'حذف',
                  onPressed: () {
                    games.remove(g);
                    save();
                  },
                  icon: const Icon(Icons.delete_outline)),
              FilledButton(onPressed: () => boost(g), child: const Text('تعزيز وتشغيل')),
            ]),
          ),
      ]);
}

class TurboPage extends StatefulWidget {
  const TurboPage({super.key});
  @override
  State<TurboPage> createState() => _TurboPageState();
}

class _TurboPageState extends State<TurboPage> {
  Widget tool(String name, IconData icon, VoidCallback tap) =>
      InkWell(onTap: tap, child: Container(decoration: glow(), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, color: accent, size: 30), Text(name)])));

  void open(String action) => channel.invokeMethod('settings', action);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        for (var i = 0; i < modes.length; i++)
          GestureDetector(
            onTap: () {
              prefs.setInt('mode', i);
              mode.value = i;
              setState(() {});
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(18),
              decoration: glow(mode.value == i ? modes[i].$3 : Colors.white12),
              child: Row(children: [
                Icon(modes[i].$2, color: modes[i].$3),
                const SizedBox(width: 12),
                Text(modes[i].$1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const Spacer(),
                if (mode.value == i) const Icon(Icons.check_circle),
              ]),
            ),
          ),
        GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 1.6, children: [
          tool('عدم الإزعاج', Icons.do_not_disturb_on, () => open('android.settings.ZEN_MODE_SETTINGS')),
          tool('إعدادات السطوع', Icons.brightness_6, () => open('android.settings.DISPLAY_SETTINGS')),
          tool('إعدادات اللمس', Icons.touch_app, () => open('android.settings.SETTINGS')),
          tool('عداد FPS', Icons.av_timer, () {
            showFps.value = !showFps.value;
            prefs.setBool('fps', showFps.value);
          }),
        ]),
        const SizedBox(height: 12),
        const Text('الأوضاع تغيّر مظهر التطبيق فقط؛ أندرويد لا يسمح للتطبيقات العادية بتغيير سرعة المعالج. عداد FPS يقيس هذا التطبيق وليس اللعبة.', style: TextStyle(fontSize: 12, color: Colors.white60)),
      ]);
}

String demo(String q) {
  if (q.contains('حساسية')) return 'ابدأ بكاميرا 100، ADS بين 50 و60، والقناص 20. تدرّب 10 دقائق ثم عدّل بمقدار 5 فقط.';
  if (q.contains('سلاح') || q.contains('أسلحة')) return 'خذ رشاشاً للقريب وبندقية هجومية للمتوسط، وركّب ما يقلل الارتداد أولاً.';
  if (q.contains('خطة')) return 'اهبط على طرف الخريطة، اجمع العتاد، تحرك مبكراً للمنطقة الآمنة وخذ المرتفعات.';
  if (q.contains('أداء') || q.contains('تهنيج')) return 'اخفض الظلال والرسوميات، ثبّت معدل الإطارات، أغلق تطبيقات الخلفية ولا تلعب أثناء الشحن.';
  return 'اسألني عن الحساسية أو الأسلحة أو الخطط أو الأداء، وأضف مفتاح Gemini لردود كاملة.';
}

class CoachPage extends StatefulWidget {
  const CoachPage({super.key});
  @override
  State<CoachPage> createState() => _CoachPageState();
}

class _CoachPageState extends State<CoachPage> {
  final input = TextEditingController();
  final chat = <Map<String, String>>[];
  bool busy = false;

  Future<void> send(String q) async {
    q = q.trim();
    if (q.isEmpty || busy) return;
    input.clear();
    setState(() {
      chat.add({'role': 'user', 'text': q});
      busy = true;
    });
    final key = prefs.getString('key') ?? '';
    var reply = demo(q);
    var failed = false;
    if (key.isNotEmpty) {
      try {
        final model = prefs.getString('model') ?? 'gemini-3.8-flash';
        final r = await http
            .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
                headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
                body: jsonEncode({
                  'systemInstruction': {'parts': [{'text': 'أنت مدرب ألعاب جوال. أجب بالعربية باختصار وبنصائح عملية.'}]},
                  'contents': [for (final m in chat.where((m) => m['role'] != 'error')) {'role': m['role'], 'parts': [{'text': m['text']}]}],
                }))
            .timeout(const Duration(seconds: 60));
        if (r.statusCode != 200) throw 'رمز ${r.statusCode}';
        final parts = jsonDecode(utf8.decode(r.bodyBytes))['candidates'][0]['content']['parts'] as List;
        reply = parts.map((p) => p['text'] ?? '').join();
      } catch (e) {
        failed = true;
        reply = 'تعذر الاتصال ($e). تحقق من المفتاح واسم النموذج والإنترنت.';
      }
    }
    if (!mounted) return;
    setState(() {
      chat.add({'role': failed ? 'error' : 'model', 'text': reply});
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: ListView(reverse: true, padding: const EdgeInsets.all(16), children: [
            for (final m in chat.reversed)
              Align(
                alignment: m['role'] == 'user' ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                child: Container(margin: const EdgeInsets.only(top: 10), padding: const EdgeInsets.all(12), decoration: glow(m['role'] == 'user' ? Colors.white24 : null), child: SelectableText(m['text']!)),
              ),
            if (chat.isEmpty) const Text('مدربك جاهز. بدون مفتاح API يعمل بالوضع التجريبي.', textAlign: TextAlign.center),
          ]),
        ),
        if (busy) const LinearProgressIndicator(),
        Wrap(spacing: 6, children: [
          for (final s in ['أفضل حساسية', 'أقوى سلاح', 'خطة للفوز', 'تحسين الأداء']) ActionChip(label: Text(s), onPressed: () => send(s)),
        ]),
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            controller: input,
            onSubmitted: send,
            decoration: InputDecoration(hintText: 'اكتب سؤالك', border: const OutlineInputBorder(), suffixIcon: IconButton(onPressed: () => send(input.text), icon: const Icon(Icons.send))),
          ),
        ),
      ]);
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final key = TextEditingController(text: prefs.getString('key'));
  final model = TextEditingController(text: prefs.getString('model') ?? 'gemini-3.8-flash');

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: key, obscureText: true, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'مفتاح Gemini API')),
        TextField(controller: model, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'اسم النموذج')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
            await prefs.setString('key', key.text.trim());
            await prefs.setString('model', model.text.trim());
            if (context.mounted) toast(context, 'تم الحفظ');
          },
          child: const Text('حفظ'),
        ),
        const Text('يُحفظ المفتاح على جوالك فقط (دون تشفير). اتركه فارغاً للوضع التجريبي.'),
      ]);
}
