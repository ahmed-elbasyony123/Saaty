import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../widgets/settings_section_card.dart';
import '../../platform/platform.dart';
import '../../services/haptic_service.dart';
import '../../services/security_service.dart';

class PrivacySecuritySection extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  const PrivacySecuritySection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<PrivacySecuritySection> createState() => PrivacySecuritySectionState();
}

class PrivacySecuritySectionState extends State<PrivacySecuritySection> {
  AppSettings get settings => widget.settings;
  Future<void> Function(AppSettings) get onSettingsChanged =>
      widget.onSettingsChanged;

  late TextEditingController _pinCtrl;
  late TextEditingController _e2eeCtrl;
  late String _savedPinHash;
  late bool _localLockEnabled;

  @override
  void initState() {
    super.initState();
    _pinCtrl = TextEditingController();
    _e2eeCtrl = TextEditingController(text: widget.settings.e2eePassphrase);
    _savedPinHash = widget.settings.pinHash;
    _localLockEnabled = widget.settings.appLockEnabled;
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _e2eeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final caps = AppDependencies.current.capabilities;
    final s = settings;
    return SettingsSectionCard(
      title: 'الخصوصية',
      icon: Icons.lock_outline_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'قفل التطبيق والتشفير',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  caps.supportsBiometrics
                      ? 'قفل التطبيق بالبصمة / PIN'
                      : 'قفل التطبيق برمز PIN',
                ),
                value: _localLockEnabled,
                onChanged: (v) {
                  final hasPin =
                      _savedPinHash.isNotEmpty ||
                      SecurityService.isValidPin(_pinCtrl.text);
                  if (v && !hasPin) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'أدخل رمز PIN من 4 أرقام أولاً ثم فعّل القفل',
                        ),
                      ),
                    );
                    return;
                  }
                  setState(() => _localLockEnabled = v);
                  onSettingsChanged(s.copyWith(appLockEnabled: v));
                },
              ),
              TextField(
                controller: _pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                onChanged: (_) {
                  HapticService.medium();
                },
                decoration: InputDecoration(
                  labelText: _savedPinHash.isEmpty
                      ? 'رمز PIN (4 أرقام)'
                      : 'تغيير رمز PIN (اتركه فارغاً للإبقاء على الحالي)',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تشفير AES-256 قبل الرفع للسحابة'),
                subtitle: const Text(
                  'لا أحد غيرك يمكنه قراءة يومياتك في السحابة',
                ),
                value: s.e2eeEnabled,
                onChanged: (v) => onSettingsChanged(s.copyWith(e2eeEnabled: v)),
              ),
              TextField(
                controller: _e2eeCtrl,
                obscureText: true,
                onChanged: (_) {
                  HapticService.medium();
                },
                decoration: const InputDecoration(
                  labelText: 'كلمة مرور التشفير الخاصة بك',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    HapticService.tap();
                    final pinText = _pinCtrl.text.trim();
                    var hash = _savedPinHash;
                    if (pinText.isNotEmpty) {
                      if (!SecurityService.isValidPin(pinText)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('رمز PIN يجب أن يكون 4 أرقام'),
                          ),
                        );
                        return;
                      }
                      hash = SecurityService.hashPin(pinText);
                      _savedPinHash = hash;
                      _pinCtrl.clear();
                    }
                    final lockEnabled = _localLockEnabled && hash.isNotEmpty;
                    setState(() => _localLockEnabled = lockEnabled);
                    onSettingsChanged(
                      s.copyWith(
                        appLockEnabled: lockEnabled,
                        pinHash: hash,
                        e2eePassphrase: _e2eeCtrl.text.trim(),
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم حفظ إعدادات الأمان والتشفير 🔒'),
                      ),
                    );
                  },
                  child: const Text('حفظ إعدادات الأمان'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
