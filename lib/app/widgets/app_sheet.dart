import 'package:material_ui/material_ui.dart';

import '../../features/player/player_overlay.dart';
import '../services.dart';

/// Tallest a bottom sheet may be without sliding under the docked mini player, which is
/// drawn above every route.
double sheetMaxHeight(BuildContext context) {
  final media = MediaQuery.of(context);
  final host = activePlayerHost;
  final docked = host != null && host.isListening && !host.expanded;
  final top = docked
      ? media.padding.top +
            kToolbarHeight +
            kMiniPlayerGap +
            kMiniPlayerHeight +
            6
      : media.padding.top + 12;
  return media.size.height - top;
}

/// A modal sheet in the app's style that never hides under the mini player.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool tall = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    showDragHandle: true,
    constraints: BoxConstraints(maxHeight: sheetMaxHeight(context)),
    builder: (sheet) => tall
        ? SizedBox(height: sheetMaxHeight(context), child: builder(sheet))
        : builder(sheet),
  );
}
