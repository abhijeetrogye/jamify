import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/logging/app_log.dart';

/// Compares dotted versions ("1.2.3"). Returns negative, zero, or positive like compareTo.
int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// True when this Android build is below `app_config.min_android_version` (Phase 8).
/// Fails open: offline or unreadable config never blocks the app.
final updateRequiredProvider = FutureProvider<bool>((ref) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    final info = await PackageInfo.fromPlatform();
    final row = await Supabase.instance.client
        .from('app_config')
        .select('value')
        .eq('key', 'min_android_version')
        .maybeSingle();
    final minVersion = row?['value'] as String?;
    if (minVersion == null) return false;
    return compareVersions(info.version, minVersion) < 0;
  } catch (error) {
    AppLog.warn('version_gate', 'check failed', error: error);
    return false;
  }
});

class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.system_update_alt, size: 48),
              SizedBox(height: 16),
              Text(
                'Please update Jamify to keep using rooms and music.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows [child] unless an update is required.
class VersionGate extends ConsumerWidget {
  const VersionGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final required = ref
        .watch(updateRequiredProvider)
        .when(
          data: (required) => required,
          loading: () => false,
          error: (_, _) => false,
        );
    return required ? const UpdateRequiredScreen() : child;
  }
}
