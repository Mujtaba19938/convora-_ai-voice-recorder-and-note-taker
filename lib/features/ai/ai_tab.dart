import 'package:convora/core/widgets/placeholder_tab.dart';
import 'package:material_ui/material_ui.dart';

class AiTab extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderTab(
      title: 'AI Summaries',
      icon: Icons.auto_awesome,
      message:
          'Transcripts and smart summaries of your recordings '
          'will appear here soon.',
    );
  }
}
