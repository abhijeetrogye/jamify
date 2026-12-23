import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Small all-caps label above a settings group.
class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 10),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

/// Group of settings rows separated by hairlines. No card fill or heavy radius.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1)
            Divider(indent: 72, endIndent: 20, color: tokens.outline),
        ],
      ],
    );
  }
}

/// Quiet leading icon for a settings row.
class SettingsTileIcon extends StatelessWidget {
  const SettingsTileIcon(this.icon, {super.key, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.tokens.textSecondary;
    return SizedBox(
      width: 40,
      height: 40,
      child: Icon(icon, size: 22, color: tint),
    );
  }
}
