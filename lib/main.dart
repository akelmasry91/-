import 'dart:math';

import 'package:adhan/adhan.dart';
import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:home_widget/home_widget.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'verify.dart';
import 'voices.dart';

const followUpId = 2, testId = 3;
const night = Color(0xFF0B2B2A),
    card = Color(0xFF12403D),
    gold = Color(0xFFD9B45B);
const names = ['الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء'];
final nav = GlobalKey<NavigatorState>();
bool verifying = false;

bool needsProof(int id) =>
    id == followUpId || id == testId || (id >= 100 && id < 200);
String clock(DateTime t) =>
    '${t.hour % 12 == 0 ? 12 : t.hour % 12}:'
    '${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';

Future<void> setAlarm(int id, DateTime time, String body) async {
  final isFajr = needsProof(id);
  final voice = await voicePath(isFajr ? 'fajrVoice' : 'voice');
  await Alarm.set(
    alarmSettings: AlarmSettings(
      id: id,
      dateTime: time,
      assetAudioPath: voice,
      loopAudio: needsProof(id),
      vibrate: true,
      androidFullScreenIntent: needsProof(id),
      androidStopAlarmOnTermination: false,
      volumeSettings: VolumeSettings.fade(
        volume: needsProof(id) ? 1.0 : 0.7,
        fadeDuration: const Duration(seconds: 10),
        volumeEnforced: needsProof(id),
      ),
      notificationSettings: NotificationSettings(
        title: 'منبه الفجر',
        body: body,
        stopButton: needsProof(id) ? null : 'إيقاف',
      ),
    ),
  );
}

List<DateTime> timesFor(DateTime day, double lat, double lng) {
  final t = PrayerTimes(
    Coordinates(lat, lng),
    DateComponents.from(day),
    CalculationMethod.egyptian.getParameters(),
  );
  return [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha];
}

/// يحدّث الموقع، يجدول 7 أيام، ويغذي الويدجت
Future<List<DateTime>?> schedule() async {
  final p = await SharedPreferences.getInstance();
  try {
    await Geolocator.requestPermission();
    final pos = await Geolocator.getCurrentPosition().timeout(
      const Duration(seconds: 15),
    );
    await p.setDouble('lat', pos.latitude);
    await p.setDouble('lng', pos.longitude);
  } catch (_) {}
  final lat = p.getDouble('lat'), lng = p.getDouble('lng');
  if (lat == null || lng == null) return null;
  final now = DateTime.now();
  final lines = <String>[];
  for (var i = 0; i < 7; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final key =
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
        86400000 %
        30;
    final times = timesFor(day, lat, lng);
    for (var k = 0; k < 5; k++) {
      final t = times[k];
      lines.add('${t.millisecondsSinceEpoch};${names[k]};${clock(t)}');
      if (t.isAfter(now)) {
        final id = k == 0 ? 100 + key : 200 + key * 10 + k;
        await setAlarm(
          id,
          t,
          k == 0 ? 'قوم صلّي الفجر' : 'حان وقت ${names[k]}',
        );
      }
    }
  }
  await HomeWidget.saveWidgetData<String>('times', lines.join('\n'));
  for (final w in ['NextWidget', 'ListWidget', 'MiniWidget']) {
    await HomeWidget.updateWidget(
      qualifiedAndroidName: 'com.fajr.fajr_alarm.$w',
    );
  }
  return timesFor(now, lat, lng);
}

Future<void> openVerify(int id) async {
  if (verifying) return;
  verifying = true;
  await nav.currentState?.push(
    MaterialPageRoute(builder: (_) => Verify(alarmId: id)),
  );
  verifying = false;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Alarm.init();
  runApp(
    MaterialApp(
      navigatorKey: nav,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: gold,
          brightness: Brightness.dark,
          primary: gold,
          surface: night,
        ),
        scaffoldBackgroundColor: night,
      ),
      builder: (_, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Home(),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Alarm.ringing.listen((set) {
      for (final a in set.alarms) {
        if (needsProof(a.id)) openVerify(a.id);
      }
    });
  });
}

class Stars extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = gold.withValues(alpha: 0.14);
    for (var x = 0.0; x < size.width + 56; x += 56) {
      for (var y = 0.0; y < size.height + 56; y += 56) {
        final path = Path();
        for (var i = 0; i < 16; i++) {
          final r = i.isEven ? 26.0 : 19.0;
          final o = Offset(x + r * cos(i * pi / 8), y + r * sin(i * pi / 8));
          i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(path..close(), paint);
      }
    }
  }

  @override
  bool shouldRepaint(Stars old) => false;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<DateTime>? times;
  String message = 'جاري حساب المواقيت…';
  bool away = false;
  int streak = 0;

  @override
  void initState() {
    super.initState();
    setup();
  }

  Future<void> setup() async {
    try {
      await [
        Permission.notification,
        Permission.scheduleExactAlarm,
        Permission.camera,
      ].request();
      times = await schedule();
      message = times == null ? 'شغّل الموقع ثم اسحب للتحديث' : '';
    } catch (e) {
      message = 'تعذر ضبط المنبه، اسحب للتحديث\n$e';
    }
    final p = await SharedPreferences.getInstance();
    away = p.getBool('away') ?? false;
    streak = p.getInt('streak') ?? 0;
    if (mounted) setState(() {});
  }

  Future<void> register(String key) async {
    await nav.currentState?.push(
      MaterialPageRoute(builder: (_) => Verify(registerKey: key)),
    );
  }

  Future<void> setAway(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('away', v);
    await p.remove('awayCode');
    setState(() => away = v);
    if (v) await register('awayCode');
  }

  String get sleepHint {
    if (times == null) return '';
    var fajr = times![0];
    if (fajr.isBefore(DateTime.now())) fajr = fajr.add(const Duration(days: 1));
    final d = fajr.difference(DateTime.now());
    return 'لو نمت دلوقتي: ${d.inHours} ساعة و${d.inMinutes % 60} دقيقة قبل الفجر';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RefreshIndicator(
      onRefresh: setup,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(160),
            ),
            child: ColoredBox(
              color: card,
              child: CustomPaint(
                painter: Stars(),
                child: SizedBox(
                  height: 250,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.mosque, size: 56, color: gold),
                      const Text(
                        'منبه الفجر',
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'أيام الالتزام: $streak',
                        style: const TextStyle(color: gold),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (message.isNotEmpty)
                  Text(message, textAlign: TextAlign.center),
                if (times != null)
                  for (var i = 0; i < 5; i++)
                    Card(
                      color: card,
                      child: ListTile(
                        title: Text(
                          names[i],
                          style: const TextStyle(fontSize: 20),
                        ),
                        trailing: Text(
                          clock(times![i]),
                          style: const TextStyle(fontSize: 20, color: gold),
                        ),
                      ),
                    ),
                Text(sleepHint),
                SwitchListTile(
                  title: const Text('نايم بره البيت'),
                  value: away,
                  onChanged: setAway,
                ),
                OutlinedButton(
                  onPressed: () async {
                    await nav.currentState?.push(
                      MaterialPageRoute(builder: (_) => const Voices()),
                    );
                    await setup();
                  },
                  child: const Text('أصوات المؤذنين'),
                ),
                OutlinedButton(
                  onPressed: () => register('homeCode'),
                  child: const Text('سجّل باركود جنب الحوض'),
                ),
                TextButton(
                  onPressed: () => setAlarm(
                    testId,
                    DateTime.now().add(const Duration(minutes: 1)),
                    'تجربة المنبه',
                  ),
                  child: const Text('جرّب المنبه بعد دقيقة'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
