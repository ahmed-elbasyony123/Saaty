import 'package:flutter/material.dart';

import '../../models/app_models.dart';
import 'settings_category.dart';

/// A single categorized settings page.
///
/// The page keeps its own copy of the settings so a switch redraws
/// immediately; every change is still pushed through [onSettingsChanged] to
/// the app controller, which owns persistence and the reminder reschedule.
class SettingsCategoryPage extends StatefulWidget {
  final SettingsCategory category;
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final Widget Function(
    BuildContext context,
    AppSettings settings,
    Future<void> Function(AppSettings) onChanged,
  )
  builder;

  const SettingsCategoryPage({
    super.key,
    required this.category,
    required this.settings,
    required this.onSettingsChanged,
    required this.builder,
  });

  @override
  State<SettingsCategoryPage> createState() => _SettingsCategoryPageState();
}

class _SettingsCategoryPageState extends State<SettingsCategoryPage> {
  late AppSettings _settings = widget.settings;

  @override
  void didUpdateWidget(SettingsCategoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.settings, widget.settings)) {
      _settings = widget.settings;
    }
  }

  Future<void> _apply(AppSettings next) async {
    if (mounted) setState(() => _settings = next);
    await widget.onSettingsChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: Text(widget.category.title)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 32 + bottomInset),
        children: [widget.builder(context, _settings, _apply)],
      ),
    );
  }
}
