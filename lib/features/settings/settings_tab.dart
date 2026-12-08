import 'package:convora/core/widgets/placeholder_tab.dart';
import 'package:material_ui/material_ui.dart';

class SettingsTab extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderTab(
      title: 'Settings',
      icon: Icons.settings_outlined,
      message: 'Microphone, account and summary preferences are coming soon.',
    );
  }
}
