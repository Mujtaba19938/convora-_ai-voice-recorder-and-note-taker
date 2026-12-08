import 'package:convora/core/widgets/glass.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Simple "coming soon" tab body used while a feature is not built yet.
class PlaceholderTab extends StatelessWidget {
  const new({
    required this.title,
    required this.icon,
    required this.message,
    super.key,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: Space.xl),
            Semantics(
              header: true,
              child: Text(title, style: text.headlineMedium),
            ),
            const Spacer(),
            GlassSurface(
              padding: const EdgeInsets.all(Space.xl),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: tokens.brand,
                    foregroundColor: Colors.white,
                    child: Icon(icon, size: 20),
                  ),
                  const SizedBox(width: Space.lg),
                  Expanded(child: Text(message, style: text.bodyMedium)),
                ],
              ),
            ),
            const SizedBox(height: 140),
          ],
        ),
      ),
    );
  }
}
