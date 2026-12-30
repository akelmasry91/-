import 'dart:io';

import 'package:alarm/alarm.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';

const oath = 'أقر أن عندي عذرا حقيقيا يمنعني من القيام الآن';

class Verify extends StatefulWidget {
  const Verify({super.key, this.alarmId, this.registerKey});
  final int? alarmId;
  final String? registerKey;
  @override
  State<Verify> createState() => _VerifyState();
}

class _VerifyState extends State<Verify> {
  final faces = FaceDetector(options: FaceDetectorOptions());
  final codes = BarcodeScanner();
  CameraController? cam;
  String? wanted;
  int step = 0, fails = 0;
  double side = 0;
  bool busy = false, done = false;
  String error = '';

  bool get registering => widget.registerKey != null;
  bool get scanning => registering || wanted != null;

  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    final p = await SharedPreferences.getInstance();
    // التأكيد الثاني دايما سيلفي
    if (!registering && widget.alarmId != followUpId) {
      wanted = p.getString(
        (p.getBool('away') ?? false) ? 'awayCode' : 'homeCode',
      );
    }
    try {
      final all = await availableCameras();
      final lens = scanning
          ? CameraLensDirection.back
          : CameraLensDirection.front;
      final c = CameraController(
        all.firstWhere((x) => x.lensDirection == lens, orElse: () => all.first),
        ResolutionPreset.high,
        enableAudio: false,
      );
      await cam?.dispose();
      cam = null;
      await c.initialize();
      await c.setFlashMode(FlashMode.off);
      cam = c;
      error = '';
    } catch (e) {
      error = 'الكاميرا لم تفتح، اسمح بالإذن واضغط الزر';
    }
    if (mounted) setState(() {});
  }

  Future<double> light(String path) async {
    final photo = img.decodeImage(await File(path).readAsBytes())!;
    var sum = 0.0, n = 0;
    for (var y = 0; y < photo.height; y += 16) {
      for (var x = 0; x < photo.width; x += 16) {
        sum += photo.getPixel(x, y).luminance;
        n++;
      }
    }
    return sum / n;
  }

  Future<void> capture() async {
    if (cam == null) return start();
    setState(() => busy = true);
    try {
      final shot = await cam!.takePicture();
      final input = InputImage.fromFilePath(shot.path);
      if (scanning) {
        final found = await codes.processImage(input);
        final value = found.isEmpty ? null : found.first.rawValue;
        if (value == null) {
          error = 'مش شايف باركود، قرّب شوية';
        } else if (registering) {
          final p = await SharedPreferences.getInstance();
          await p.setString(widget.registerKey!, value);
          done = true;
        } else if (value == wanted) {
          done = true;
        } else {
          error = 'ده مش الباركود المسجل';
        }
        if (!done && !registering && ++fails >= 3) {
          wanted = null;
          await start();
          error = 'اتحولت لإثبات السيلفي';
        }
      } else {
        final found = await faces.processImage(input);
        final y = found.length == 1 ? found.first.headEulerAngleY ?? 0 : null;
        if (await light(shot.path) < 70) {
          error = 'المكان ضلمة، ولّع النور';
        } else if (y == null) {
          error = 'لازم وش واحد واضح';
        } else if (step == 0 ? y.abs() > 12 : y.abs() < 20) {
          error = step == 0 ? 'بص للكاميرا' : 'لف وشك أكتر';
        } else if (step == 2 && y.sign == side) {
          error = 'لف الناحية التانية';
        } else {
          if (step == 1) side = y.sign;
          error = '';
          done = ++step == 3;
        }
      }
      await File(shot.path).delete();
      if (done) return await finish();
    } catch (e) {
      error = 'حصل خطأ، حاول تاني';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> finish() async {
    final id = widget.alarmId;
    if (id != null) {
      await Alarm.stop(id);
      if (id != followUpId) {
        await setAlarm(
          followUpId,
          DateTime.now().add(Duration(minutes: id == testId ? 1 : 10)),
          'صلّيت؟ أثبت إنك لسه صاحي',
        );
      } else {
        await countDay();
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> countDay() async {
    final p = await SharedPreferences.getInstance();
    String day(DateTime d) => '${d.year}-${d.month}-${d.day}';
    final now = DateTime.now();
    final last = p.getString('lastDay');
    if (last == day(now)) return;
    final yesterday = day(DateTime(now.year, now.month, now.day - 1));
    await p.setInt(
      'streak',
      last == yesterday ? (p.getInt('streak') ?? 0) + 1 : 1,
    );
    await p.setString('lastDay', day(now));
  }

  Future<void> emergency() async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('اكتب الجملة بالظبط'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(oath),
            TextField(
              controller: text,
              enableSuggestions: false,
              autocorrect: false,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, text.text.trim() == oath),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await Alarm.stop(widget.alarmId!);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    cam?.dispose();
    faces.close();
    codes.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: registering || done,
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 16),
            Text(
              scanning
                  ? 'صوّر الباركود'
                  : ['بص للكاميرا', 'لف وشك ناحية', 'لف الناحية التانية'][step
                        .clamp(0, 2)],
              style: const TextStyle(fontSize: 26, color: gold),
            ),
            Expanded(
              child: Center(
                child: cam == null
                    ? const CircularProgressIndicator()
                    : CameraPreview(cam!),
              ),
            ),
            Text(
              error,
              style: const TextStyle(fontSize: 18, color: Colors.amber),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton(
                onPressed: busy ? null : capture,
                child: const Text('صوّر'),
              ),
            ),
            if (!registering)
              TextButton(onPressed: emergency, child: const Text('عندي عذر')),
          ],
        ),
      ),
    ),
  );
}
