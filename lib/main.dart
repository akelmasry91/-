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
// لوحة ألوان منسقة ومريحة بصريًا: أخضر ليلي هادئ + ذهبي دافئ + نص عاجي
const night = Color(0xFF0A2422),
    card = Color(0xFF123B37),
    cardSoft = Color(0xFF17463F),
    gold = Color(0xFFD9B45B),
    ivory = Color(0xFFF4EFE3),
    muted = Color(0xFFB9C8BE);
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
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: gold,
          brightness: Brightness.dark,
          primary: gold,
          onPrimary: night,
          surface: night,
          onSurface: ivory,
        ),
        scaffoldBackgroundColor: night,
        // خطوط منسقة وواضحة: مقاسات متدرجة وارتفاع سطر مريح للعربي
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.bold,
            height: 1.25,
            color: ivory,
          ),
          titleLarge: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: ivory,
          ),
          bodyLarge: TextStyle(fontSize: 17, height: 1.55, color: ivory),
          bodyMedium: TextStyle(fontSize: 15, height: 1.55, color: muted),
          labelLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        cardTheme: CardThemeData(
          color: card,
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: gold.withValues(alpha: 0.14)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: gold,
            foregroundColor: night,
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: ivory,
            side: BorderSide(color: gold.withValues(alpha: 0.45)),
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? night : muted,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? gold : cardSoft,
          ),
        ),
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
                      const Icon(Icons.mosque, size: 54, color: gold),
                      const SizedBox(height: 10),
                      Text(
                        'منبه الفجر',
                        style: Theme.of(context).textTheme.displaySmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'أيام الالتزام: $streak',
                        style: const TextStyle(
                          color: gold,
                          fontSize: 16,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (message.isNotEmpty) ...[
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                ],
                if (times != null)
                  for (var i = 0; i < 5; i++)
                    Card(
                      color: i == 0 ? cardSoft : card,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 6,
                        ),
                        leading: Icon(
                          i == 0
                              ? Icons.nightlight_round
                              : Icons.access_time_rounded,
                          color: gold,
                          size: 24,
                        ),
                        title: Text(
                          names[i],
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        trailing: Text(
                          clock(times![i]),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: gold,
                          ),
                        ),
                      ),
                    ),
                if (sleepHint.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    sleepHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: 18),
                Card(
                  child: SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(
                      'نايم بره البيت',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    value: away,
                    onChanged: setAway,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  onPressed: () async {
                    await nav.currentState?.push(
                      MaterialPageRoute(builder: (_) => const Voices()),
                    );
                    await setup();
                  },
                  child: const Text('أصوات المؤذنين'),
                ),
                const SizedBox(height: 12),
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
