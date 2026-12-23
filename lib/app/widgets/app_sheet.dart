import 'package:material_ui/material_ui.dart';

import '../../features/player/player_overlay.dart';
import '../services.dart';

/// Space reserved for [showModalBottomSheet]'s drag handle above the builder.
const kSheetDragHandleExtent = 28.0;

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
  final maxHeight = sheetMaxHeight(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: false,
    showDragHandle: true,
    constraints: BoxConstraints(maxHeight: maxHeight),
    builder: (sheet) {
      if (!tall) return builder(sheet);
      // The drag handle sits above the builder; sizing the body to the full
      // max height overflowed the sheet and blanked the reaction emoji picker.
      final bodyHeight = (maxHeight - kSheetDragHandleExtent).clamp(
        200.0,
        maxHeight,
      );
      return SizedBox(height: bodyHeight, child: builder(sheet));
    },
  );
}
