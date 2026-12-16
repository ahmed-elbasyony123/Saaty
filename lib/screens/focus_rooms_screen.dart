import 'dart:async';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

class FocusRoomPreset {
  final String code;
  final String title;
  final String emoji;
  final int durationMin;
  final List<Map<String, String>> members;

  const FocusRoomPreset({
    required this.code,
    required this.title,
    required this.emoji,
    required this.durationMin,
    required this.members,
  });
}

class FocusRoomsScreen extends StatefulWidget {
  final String userName;
  final String userAvatar;
  final ValueChanged<int> onCompleteRoomSessionXp;

  const FocusRoomsScreen({
    super.key,
    required this.userName,
    required this.userAvatar,
    required this.onCompleteRoomSessionXp,
  });

  @override
  State<FocusRoomsScreen> createState() => _FocusRoomsScreenState();
}

class _FocusRoomsScreenState extends State<FocusRoomsScreen> {
  static const _rooms = [
    FocusRoomPreset(
      code: 'DEV-25',
      title: 'غرفة البرمجة العميقة',
      emoji: '💻',
      durationMin: 25,
      members: [
        {'name': 'عمر خالد', 'emoji': '🦁', 'status': 'يركّز الآن 🔥'},
        {'name': 'سارة محمود', 'emoji': '🦊', 'status': 'يركّز الآن 🔥'},
        {'name': 'يوسف طارق', 'emoji': '🦉', 'status': 'يكتب كود 💻'},
      ],
    ),
    FocusRoomPreset(
      code: 'STUDY-45',
      title: 'غرفة المذاكرة الصامتة',
      emoji: '📚',
      durationMin: 45,
      members: [
        {'name': 'مريم أحمد', 'emoji': '🐼', 'status': 'مذاكرة عميقة 📖'},
        {'name': 'كريم حسن', 'emoji': '🐯', 'status': 'يركّز الآن 🔥'},
      ],
    ),
    FocusRoomPreset(
      code: 'READ-20',
      title: 'غرفة القراءة المسائية',
      emoji: '🌙',
      durationMin: 20,
      members: [
        {'name': 'نور علي', 'emoji': '🐨', 'status': 'قراءة هادئة ☕'},
      ],
    ),
  ];

  FocusRoomPreset? _activeRoom;
  int _remainingSec = 0;
  bool _running = false;
  Timer? _ticker;
  final List<String> _cheers = [];
  final _joinCodeCtrl = TextEditingController();

  @override
  void dispose() {
    _ticker?.cancel();
    _joinCodeCtrl.dispose();
    super.dispose();
  }

  void _enterRoom(FocusRoomPreset room) {
    _ticker?.cancel();
    setState(() {
      _activeRoom = room;
      _remainingSec = room.durationMin * 60;
      _running = true;
      _cheers.clear();
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSec > 0) {
        setState(() => _remainingSec--);
      } else {
        _ticker?.cancel();
        setState(() => _running = false);
        widget.onCompleteRoomSessionXp(30);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أحسنت! أنهيت جلسة التركيز الجماعي (+30 XP) 🎉'),
          ),
        );
      }
    });
  }

  void _leaveRoom() {
    _ticker?.cancel();
    setState(() {
      _activeRoom = null;
      _running = false;
    });
  }

  void _createCustomRoom() {
    final code = 'ROOM-${DateTime.now().millisecondsSinceEpoch % 9000 + 1000}';
    final custom = FocusRoomPreset(
      code: code,
      title: 'غرفة ${widget.userName} الخاصة',
      emoji: '🚀',
      durationMin: 25,
      members: const [],
    );
    _enterRoom(custom);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (_activeRoom != null) {
      final r = _activeRoom!;
      final m = (_remainingSec ~/ 60).toString().padLeft(2, '0');
      final s = (_remainingSec % 60).toString().padLeft(2, '0');
      final pct = (r.durationMin * 60) > 0
          ? _remainingSec / (r.durationMin * 60)
          : 1.0;

      return Scaffold(
        appBar: AppBar(
          title: Text('${r.emoji} ${r.title}'),
          leading: IconButton(
            onPressed: _leaveRoom,
            icon: const Icon(Icons.arrow_back),
          ),
          actions: [
            IconButton(
              tooltip: 'مشاركة كود الغرفة',
              onPressed: () {
                Share.share(
                  'انضم معي الآن في غرفة التركيز "${r.title}" على تطبيق ساعتي! الكود: ${r.code}',
                );
              },
              icon: const Icon(Icons.share_outlined),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Chip(
                label: Text('كود الغرفة: ${r.code}'),
                avatar: const Icon(Icons.meeting_room_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: SizedBox(
                width: 200,
                height: 200,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: pct.clamp(0.0, 1.0),
                      strokeWidth: 10,
                      backgroundColor: cs.surfaceContainerHighest,
                    ),
                    Center(
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          '$m:$s',
                          style: const TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FilledButton.tonal(
                  onPressed: () => setState(() => _cheers.insert(0, '🔥 ${widget.userName} أرسل حماس!')),
                  child: const Text('🔥 واصلوا!'),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => setState(() => _cheers.insert(0, '👏 ${widget.userName} يصفّق للمجموعة!')),
                  child: const Text('👏 أحسنتم'),
                ),
              ],
            ),
            if (_cheers.isNotEmpty) ...[
              const SizedBox(height: 10),
              Center(
                child: Text(
                  _cheers.first,
                  style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold),
                ),
              ),
            ],
            const SizedBox(height: 22),
            Text(
              'المشاركون في الغرفة (${r.members.length + 1})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 0,
              color: cs.primaryContainer.withOpacity(0.45),
              child: ListTile(
                leading: CircleAvatar(child: Text(widget.userAvatar)),
                title: Text('${widget.userName} (أنت)'),
                trailing: Text(_running ? 'يركّز الآن 🔥' : 'أنهى الجلسة ✓'),
              ),
            ),
            ...r.members.map(
              (mem) => Card(
                elevation: 0,
                child: ListTile(
                  leading: CircleAvatar(child: Text(mem['emoji']!)),
                  title: Text(mem['name']!),
                  trailing: Text(mem['status']!),
                ),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _leaveRoom,
              icon: const Icon(Icons.exit_to_app),
              label: const Text('مغادرة الغرفة'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('غرف التركيز الجماعي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _joinCodeCtrl,
                  decoration: const InputDecoration(
                    hintText: 'أدخل كود غرفة صديقك...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final code = _joinCodeCtrl.text.trim().toUpperCase();
                  if (code.isEmpty) return;
                  final found = _rooms.where((r) => r.code == code).toList();
                  _enterRoom(
                    found.isNotEmpty
                        ? found.first
                        : FocusRoomPreset(
                            code: code,
                            title: 'غرفة الأصدقاء ($code)',
                            emoji: '🤝',
                            durationMin: 25,
                            members: const [
                              {'name': 'مضيف الغرفة', 'emoji': '🔥', 'status': 'يركّز الآن 🔥'},
                            ],
                          ),
                  );
                },
                child: const Text('انضمام'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _createCustomRoom,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('إنشاء غرفة تركيز خاصة ومشاركتها (+30 XP)'),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'غرف مفتوحة الآن',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          ..._rooms.map(
            (r) => Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: cs.outlineVariant),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(r.emoji, style: const TextStyle(fontSize: 22)),
                ),
                title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${r.durationMin} دقيقة • ${r.members.length} مشاركين الآن • الكود: ${r.code}',
                ),
                trailing: FilledButton(
                  onPressed: () => _enterRoom(r),
                  child: const Text('دخول'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
