import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/app_sheet.dart';
import '../../core/logging/app_log.dart';
import '../../data/outbox.dart';

/// A built-in chat wallpaper. Stored in the room as `preset:<id>`.
class WallpaperPreset {
  const WallpaperPreset(this.id, this.name, this.colors);

  final String id;
  final String name;
  final List<Color> colors;
}

const kWallpaperPresets = <WallpaperPreset>[
  WallpaperPreset('midnight', 'Midnight', [
    Color(0xFF0B1226),
    Color(0xFF1B2B55),
  ]),
  WallpaperPreset('ocean', 'Ocean', [Color(0xFF062A47), Color(0xFF1E7A9C)]),
  WallpaperPreset('dusk', 'Dusk', [Color(0xFF2B1B4E), Color(0xFFB4506E)]),
  WallpaperPreset('forest', 'Forest', [Color(0xFF0D2B22), Color(0xFF3B8C6A)]),
  WallpaperPreset('sunset', 'Sunset', [Color(0xFF4A1F2E), Color(0xFFE0883C)]),
  WallpaperPreset('grape', 'Grape', [Color(0xFF2A1F4B), Color(0xFF7B5CC9)]),
  WallpaperPreset('slate', 'Slate', [Color(0xFF1A1D26), Color(0xFF4A5166)]),
  WallpaperPreset('sand', 'Sand', [Color(0xFFEFE6D6), Color(0xFFD7C3A1)]),
];

WallpaperPreset? presetFor(String? wallpaper) {
  if (wallpaper == null || !wallpaper.startsWith('preset:')) return null;
  final id = wallpaper.substring(7);
  for (final p in kWallpaperPresets) {
    if (p.id == id) return p;
  }
  return null;
}

/// The chat background everyone in the room shares.
class ChatWallpaper extends StatelessWidget {
  const ChatWallpaper({super.key, required this.wallpaper});

  final String wallpaper;

  static final Map<String, Uint8List> _images = {};

  static Future<Uint8List?> _load(String path) async {
    final cached = _images[path];
    if (cached != null) return cached;
    try {
      final bytes = await Supabase.instance.client.storage
          .from(mediaBucket)
          .download(path);
      _images[path] = bytes;
      return bytes;
    } catch (error) {
      AppLog.warn('wallpaper', 'download failed', error: error);
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final preset = presetFor(wallpaper);
    final light = preset?.id == 'sand';
    final scrim = Colors.black.withValues(alpha: light ? 0.0 : 0.22);
    if (preset != null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: preset.colors,
          ),
        ),
        child: ColoredBox(color: scrim),
      );
    }
    if (wallpaper.startsWith('img:')) {
      return FutureBuilder<Uint8List?>(
        future: _load(wallpaper.substring(4)),
        builder: (context, snap) {
          final bytes = snap.data;
          if (bytes == null) return const ColoredBox(color: AppColors.night);
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
              // Keeps bubbles and text readable on any photo.
              const ColoredBox(color: Color(0x66000000)),
            ],
          );
        },
      );
    }
    return const SizedBox.shrink();
  }
}

/// Bottom sheet to pick the wallpaper. The choice reaches everyone in the room.
Future<void> showWallpaperSheet(
  BuildContext context,
  String roomId,
  String? current,
) {
  return showAppSheet<void>(
    context: context,
    builder: (_) => _WallpaperSheet(roomId: roomId, current: current),
  );
}

class _WallpaperSheet extends ConsumerStatefulWidget {
  const _WallpaperSheet({required this.roomId, required this.current});

  final String roomId;
  final String? current;

  @override
  ConsumerState<_WallpaperSheet> createState() => _WallpaperSheetState();
}

class _WallpaperSheetState extends ConsumerState<_WallpaperSheet> {
  bool _busy = false;
  late String? _selected = widget.current;

  Future<void> _apply(String? value) async {
    if (_busy) return;
    setState(() => _busy = true);
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(supabaseClientProvider)
          .rpc(
            'set_wallpaper',
            params: {'p_room': widget.roomId, 'p_wallpaper': value},
          );
      if (!mounted) return;
      setState(() {
        _selected = value;
        _busy = false;
      });
    } catch (error) {
      AppLog.warn('wallpaper', 'set failed', error: error);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Couldn't change the wallpaper. Try again."),
          ),
        );
    }
  }

  Future<void> _pickPhoto() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final photos = await ref.read(mediaServiceProvider).pickPhotos();
      if (photos.isEmpty) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      final photo = photos.first;
      final path =
          'rooms/${widget.roomId}/wallpaper/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await ref
          .read(supabaseClientProvider)
          .storage
          .from(mediaBucket)
          .upload(
            path,
            File(photo.path),
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );
      setState(() => _busy = false);
      await _apply('img:$path');
    } catch (error) {
      AppLog.warn('wallpaper', 'photo failed', error: error);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't use that photo. Try again.")),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Chat wallpaper',
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                if (_busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Everyone in this room sees it.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.72,
              children: [
                _Tile(
                  label: 'Default',
                  selected: _selected == null,
                  onTap: () => _apply(null),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: tokens.surfaceHigh),
                    child: Center(
                      child: Icon(
                        Icons.blur_on_rounded,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
                for (final p in kWallpaperPresets)
                  _Tile(
                    label: p.name,
                    selected: _selected == 'preset:${p.id}',
                    onTap: () => _apply('preset:${p.id}'),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: p.colors,
                        ),
                      ),
                    ),
                  ),
                _Tile(
                  label: 'Photo',
                  selected: (_selected ?? '').startsWith('img:'),
                  onTap: _pickPhoto,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: tokens.surfaceHigh),
                    child: Center(
                      child: Icon(
                        Icons.add_photo_alternate_rounded,
                        color: tokens.accent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? tokens.accent : tokens.outline,
                  width: selected ? 2.5 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child,
                    if (selected)
                      const Positioned(
                        right: 6,
                        top: 6,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: Colors.white,
                          child: Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: AppColors.night,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
