import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const defaultVoice = 'assets/adhan.mp3';

Future<String> voicePath(String key) async {
  final p = await SharedPreferences.getInstance();
  final path = p.getString(key);
  return path != null && File(path).existsSync() ? path : defaultVoice;
}

class Voices extends StatefulWidget {
  const Voices({super.key});
  @override
  State<Voices> createState() => _VoicesState();
}

class _VoicesState extends State<Voices> {
  static const slots = {'fajrVoice': 'أذان الفجر', 'voice': 'باقي الصلوات'};
  final chosen = <String, String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    for (final key in slots.keys) {
      final path = await voicePath(key);
      chosen[key] = path == defaultVoice
          ? 'النغمة الافتراضية'
          : path.split('/').last.replaceFirst('${key}_', '');
    }
    if (mounted) setState(() {});
  }

  Future<void> pick(String key) async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'audio', mimeTypes: ['audio/*']),
      ],
    );
    if (file == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/${key}_${file.name}';
    await file.saveTo(path);
    final p = await SharedPreferences.getInstance();
    await p.setString(key, path);
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('أصوات المؤذنين')),
    body: ListView(
      children: [
        for (final slot in slots.entries)
          ListTile(
            leading: const Icon(Icons.record_voice_over),
            title: Text(slot.value),
            subtitle: Text(chosen[slot.key] ?? ''),
            trailing: const Icon(Icons.folder_open),
            onTap: () => pick(slot.key),
          ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'اختار ملف أذان من موبايلك، وبعدها جرّبه بزر تجربة المنبه.',
          ),
        ),
      ],
    ),
  );
}
