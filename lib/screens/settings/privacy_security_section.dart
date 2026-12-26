import 'package:flutter/material.dart';
import '../../models/app_models.dart';
import '../../widgets/e2ee_passphrase_dialog.dart';
import '../../widgets/settings_section_card.dart';
import '../../platform/platform.dart';
import '../../services/e2ee_passphrase_policy.dart';
import '../../services/haptic_service.dart';
import '../../services/security_service.dart';

class PrivacySecuritySection extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  /// Stores a first passphrase. Returns the outcome so the dialog can say why a
  /// candidate was refused.
  final Future<E2eePassphraseOutcome> Function(String passphrase)?
      onSetupE2eePassphrase;

  /// Changes the passphrase through the guarded flow.
  final Future<E2eePassphraseOutcome> Function({
    required String currentPassphrase,
    required String newPassphrase,
  })? onChangeE2eePassphrase;

  const PrivacySecuritySection({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.onSetupE2eePassphrase,
    this.onChangeE2eePassphrase,
  });

  @override
  State<PrivacySecuritySection> createState() => PrivacySecuritySectionState();
}

class PrivacySecuritySectionState extends State<PrivacySecuritySection> {
  AppSettings get settings => widget.settings;
  Future<void> Function(AppSettings) get onSettingsChanged =>
      widget.onSettingsChanged;

  late TextEditingController _pinCtrl;
  late String _savedPinHash;
  late bool _localLockEnabled;

  bool get _hasPassphrase => settings.e2eePassphrase.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _pinCtrl = TextEditingController();
    _savedPinHash = widget.settings.pinHash;
    _localLockEnabled = widget.settings.appLockEnabled;
  }

  @override
  void didUpdateWidget(covariant PrivacySecuritySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settings.pinHash != oldWidget.settings.pinHash) {
      _savedPinHash = widget.settings.pinHash;
    }
    if (widget.settings.appLockEnabled != oldWidget.settings.appLockEnabled) {
      _localLockEnabled = widget.settings.appLockEnabled;
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// Opens the setup or the change dialog.
  ///
  /// The passphrase is never written from this screen: the dialog hands the
  /// candidate to the coordinator, which checks it against the policy and, for
  /// a change, against the ciphertext the account already holds.
  Future<void> _openPassphraseFlow() async {
    HapticService.tap();
    final change = _hasPassphrase;
    final setup = widget.onSetupE2eePassphrase;
    final changeFn = widget.onChangeE2eePassphrase;
    if (change ? changeFn == null : setup == null) {
      _snack('تغيير كلمة المرور غير متاح من هنا.');
      return;
    }
    final applied = await E2eePassphraseDialog.show(
      context,
      changeExisting: change,
      onSubmit: ({
        required String current,
        required String next,
      }) async {
        if (change) {
          return changeFn!(
            currentPassphrase: current,
            newPassphrase: next,
          );
        }
        return setup!(next);
      },
    );
    if (applied) _snack('تم حفظ كلمة مرور التشفير 🔒');
  }

  /// Turning encryption off keeps the old ciphertext exactly as it is: v1 has
  /// no bulk re-encryption, so the user hears that before it happens.
  Future<void> _onE2eeToggled(bool value) async {
    if (value) {
      await _openPassphraseFlow();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إيقاف تشفير السحابة'),
        content: const Text(
          'السجلات اللي اتشفّرت قبل كده هتفضل مشفّرة في السحابة، ومفيش إعادة '
          'تشفير تلقائية في الإصدار ده. من هنا لقدام السجلات الجديدة هتروح '
          'السحابة من غير تشفير.\n\n'
          'كلمة المرور هتفضل محفوظة على الجهاز عشان تقدر تقرا القديم.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إيقاف التشفير'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onSettingsChanged(settings.copyWith(e2eeEnabled: false));
    }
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
                  if (v && _savedPinHash.isEmpty) {
                    final pinText = _pinCtrl.text.trim();
                    if (!SecurityService.isValidPin(pinText)) {
                      _snack('أدخل رمز PIN من 4 أرقام أولاً ثم فعّل القفل');
                      return;
                    }
                    final hash = SecurityService.hashPin(pinText);
                    _pinCtrl.clear();
                    setState(() {
                      _savedPinHash = hash;
                      _localLockEnabled = true;
                    });
                    onSettingsChanged(
                      s.copyWith(appLockEnabled: true, pinHash: hash),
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
                obscureText: true,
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
                onChanged: _onE2eeToggled,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _hasPassphrase ? Icons.key_rounded : Icons.key_off_rounded,
                  color: _hasPassphrase ? const Color(0xFF16A34A) : null,
                ),
                title: Text(
                  _hasPassphrase
                      ? 'كلمة مرور التشفير محفوظة على الجهاز'
                      : 'مفيش كلمة مرور تشفير على الجهاز',
                ),
                subtitle: Text(
                  _hasPassphrase
                      ? 'محفوظة في مخزن آمن على الجهاز: مش بتتزامن ومش بتنزل '
                          'في النسخ الاحتياطية.'
                      : 'فعّل التشفير عشان سجلاتك تروح السحابة مقفولة.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                trailing: TextButton(
                  onPressed: _openPassphraseFlow,
                  child: Text(_hasPassphrase ? 'تغيير' : 'إعداد'),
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
                        _snack('رمز PIN يجب أن يكون 4 أرقام');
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
                      ),
                    );
                    _snack('تم حفظ إعدادات الأمان 🔒');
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
