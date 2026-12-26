import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../widgets/settings_section_card.dart';
import '../../services/haptic_service.dart';

class NotionIntegrationSection extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Future<void> Function() onSendToNotion;
  final Future<void> Function()? onSyncNotionTwoWay;

  const NotionIntegrationSection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.onSendToNotion,
    this.onSyncNotionTwoWay,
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
  late TextEditingController _notionTasksDbCtrl;
  late FocusNode _notionTokenFocus;
  late FocusNode _notionDbFocus;
  late FocusNode _notionTasksDbFocus;
  bool _syncingTwoWay = false;

  @override
  void initState() {
    super.initState();
    _notionTokenCtrl = TextEditingController(text: widget.settings.notionToken);
    _notionDbCtrl = TextEditingController(
      text: widget.settings.notionDatabaseId,
    );
    _notionTasksDbCtrl = TextEditingController(
      text: widget.settings.notionTasksDatabaseId,
    );
    _notionTokenFocus = FocusNode()
      ..addListener(() {
        if (!_notionTokenFocus.hasFocus) _saveNotionFields();
      });
    _notionDbFocus = FocusNode()
      ..addListener(() {
        if (!_notionDbFocus.hasFocus) _saveNotionFields();
      });
    _notionTasksDbFocus = FocusNode()
      ..addListener(() {
        if (!_notionTasksDbFocus.hasFocus) _saveNotionFields();
      });
  }

  @override
  void dispose() {
    _notionTokenCtrl.dispose();
    _notionDbCtrl.dispose();
    _notionTasksDbCtrl.dispose();
    _notionTokenFocus.dispose();
    _notionDbFocus.dispose();
    _notionTasksDbFocus.dispose();
    super.dispose();
  }

  bool _notionFieldsChanged() {
    final token = _notionTokenCtrl.text.trim();
    final db = _notionDbCtrl.text.trim();
    final tasksDb = _notionTasksDbCtrl.text.trim();
    return token != widget.settings.notionToken ||
        db != widget.settings.notionDatabaseId ||
        tasksDb != widget.settings.notionTasksDatabaseId;
  }

  Future<void> _saveNotionFields() async {
    if (!_notionFieldsChanged()) return;
    await widget.onSettingsChanged(
      widget.settings.copyWith(
        notionToken: _notionTokenCtrl.text.trim(),
        notionDatabaseId: _notionDbCtrl.text.trim(),
        notionTasksDatabaseId: _notionTasksDbCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SettingsSectionCard(
      title: 'تكامل Notion (يومي + اتجاهين للأهداف)',
      icon: Icons.note_alt_outlined,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أنشئ Integration في Notion وشارك معه قاعدة البيانات، ثم الصق البيانات هنا. للمزامنة في الاتجاهين يدعم التطبيق أعمدة Done و Due و Priority و Project و Tags و SaatyID إن وجدت.',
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
              const SizedBox(height: 10),
              TextField(
                controller: _notionTasksDbCtrl,
                focusNode: _notionTasksDbFocus,
                onSubmitted: (_) => _saveNotionFields(),
                onEditingComplete: _saveNotionFields,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'معرّف قاعدة الأهداف والمهام (اختياري)',
                  hintText: 'اتركه فارغاً لاستخدام نفس قاعدة البيانات أعلاه',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              if (widget.onSyncNotionTwoWay != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _syncingTwoWay
                        ? null
                        : () async {
                            setState(() => _syncingTwoWay = true);
                            try {
                              HapticService.medium();
                              await _saveNotionFields();
                              await widget.onSyncNotionTwoWay!();
                            } finally {
                              if (mounted) {
                                setState(() => _syncingTwoWay = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      _syncingTwoWay
                          ? 'جاري المزامنة مع Notion...'
                          : 'مزامنة الأهداف والمهام بالاتجاهين ⇄',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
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
