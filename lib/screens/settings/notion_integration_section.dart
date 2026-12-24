import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../widgets/settings_section_card.dart';
import '../../services/haptic_service.dart';

class NotionIntegrationSection extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function() onSendToNotion;

  const NotionIntegrationSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onSendToNotion,
  });

  @override
  State<NotionIntegrationSection> createState() =>
      NotionIntegrationSectionState();
}

class NotionIntegrationSectionState extends State<NotionIntegrationSection> {
  AppSettings get settings => widget.settings;
  Future<void> Function(AppSettings) get onSettingsChanged =>
      widget.onSettingsChanged;
  Future<void> Function() get onSendToNotion => widget.onSendToNotion;

  late TextEditingController _notionTokenCtrl;
  late TextEditingController _notionDbCtrl;
  late FocusNode _notionTokenFocus;
  late FocusNode _notionDbFocus;

  @override
  void initState() {
    super.initState();
    _notionTokenCtrl = TextEditingController(text: widget.settings.notionToken);
    _notionDbCtrl = TextEditingController(
      text: widget.settings.notionDatabaseId,
    );
    _notionTokenFocus = FocusNode()
      ..addListener(() {
        if (!_notionTokenFocus.hasFocus) _saveNotionFields();
      });
    _notionDbFocus = FocusNode()
      ..addListener(() {
        if (!_notionDbFocus.hasFocus) _saveNotionFields();
      });
  }

  @override
  void dispose() {
    _notionTokenCtrl.dispose();
    _notionDbCtrl.dispose();
    _notionTokenFocus.dispose();
    _notionDbFocus.dispose();
    super.dispose();
  }

  bool _notionFieldsChanged() {
    final token = _notionTokenCtrl.text.trim();
    final db = _notionDbCtrl.text.trim();
    return token != widget.settings.notionToken ||
        db != widget.settings.notionDatabaseId;
  }

  Future<void> _saveNotionFields() async {
    if (!_notionFieldsChanged()) return;
    await widget.onSettingsChanged(
      widget.settings.copyWith(
        notionToken: _notionTokenCtrl.text.trim(),
        notionDatabaseId: _notionDbCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsSectionCard(
      title: 'إرسال اليوم إلى Notion',
      icon: Icons.note_alt_outlined,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أنشئ Integration في Notion وشارك معه قاعدة البيانات، ثم الصق البيانات هنا.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notionTokenCtrl,
                focusNode: _notionTokenFocus,
                obscureText: true,
                onChanged: (v) {
                  if (v.isNotEmpty) HapticService.tap();
                },
                onSubmitted: (_) => _saveNotionFields(),
                onEditingComplete: _saveNotionFields,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Notion Integration Token',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notionDbCtrl,
                focusNode: _notionDbFocus,
                onSubmitted: (_) => _saveNotionFields(),
                onEditingComplete: _saveNotionFields,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'معرّف قاعدة البيانات (Database ID)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    HapticService.medium();
                    await _saveNotionFields();
                    await onSendToNotion();
                  },
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('إرسال يوميات اليوم إلى Notion'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
