import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/services.dart';
import '../../app/theme/app_colors.dart';
import '../../data/local/app_database.dart';
import '../../data/media_service.dart';
import '../player/player_overlay.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/message_bubble.dart';

/// What the user chose in the photo preview.
class PhotoChoice {
  const PhotoChoice({required this.caption, required this.viewOnce});

  final String caption;
  final bool viewOnce;
}

/// Shows the photos about to be sent, with an optional caption (features.md 6.2) and a
/// "view once" switch. Pops with a [PhotoChoice], or null when canceled.
class PhotoPreviewPage extends StatefulWidget {
  const PhotoPreviewPage({super.key, required this.photos});

  final List<PreparedPhoto> photos;

  @override
  State<PhotoPreviewPage> createState() => _PhotoPreviewPageState();
}

class _PhotoPreviewPageState extends State<PhotoPreviewPage> {
  final _caption = TextEditingController();
  final _pages = PageController();
  int _index = 0;
  bool _viewOnce = false;

  @override
  void dispose() {
    _caption.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(brightness: Brightness.dark);
    final many = widget.photos.length > 1;
    final totalKb = widget.photos.fold<int>(0, (sum, p) => sum + p.size);
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: true,
        body: Column(
          children: [
            const MiniPlayerSpacer(),
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Cancel',
                      color: Colors.white,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        many
                            ? '${_index + 1} of ${widget.photos.length}'
                            : 'Send photo',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.photos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                    child: Image.file(
                      File(widget.photos[i].path),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (many)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          'Sent as ${widget.photos.length} photos. The caption goes on the first.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: _viewOnce
                              ? 'View once: on'
                              : 'View once: off',
                          isSelected: _viewOnce,
                          color: Colors.white70,
                          style: IconButton.styleFrom(
                            backgroundColor: _viewOnce
                                ? AppColors.navy
                                : Colors.white.withValues(alpha: 0.1),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(48, 48),
                          ),
                          icon: const Icon(Icons.filter_1_rounded),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _viewOnce = !_viewOnce);
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _caption,
                            maxLength: 300,
                            minLines: 1,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Add a caption',
                              counterText: '',
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.1),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton.filled(
                          tooltip: 'Send',
                          iconSize: 26,
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.navy,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(52, 52),
                          ),
                          icon: const Icon(Icons.send_rounded),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(
                              context,
                              PhotoChoice(
                                caption: _caption.text.trim(),
                                viewOnce: _viewOnce,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _viewOnce
                            ? 'View once: each person can open it one time, then it is gone. Screenshots are not blocked.'
                            : 'Compressed to ${formatBytes(totalKb)}. Location data is removed.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen photo viewer: pinch to zoom, swipe between the room's photos, save to gallery.
class MediaViewerPage extends ConsumerStatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.images,
    required this.initialIndex,
    required this.nameOf,
  });

  final List<LocalMessage> images;
  final int initialIndex;
  final String Function(String userId) nameOf;

  @override
  ConsumerState<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends ConsumerState<MediaViewerPage> {
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;
  bool _chrome = true;
  bool _zoomed = false;
  bool _saving = false;

  LocalMessage get _current => widget.images[_index];

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await ref.read(mediaServiceProvider).saveToDevice(_current);
    if (!mounted) return;
    setState(() => _saving = false);
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            saved == null ? "Couldn't save this photo." : 'Saved to $saved',
          ),
        ),
      );
  }

  Future<void> _openElsewhere() async {
    final ok = await ref.read(mediaServiceProvider).openExternally(_current);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("No app can open this photo.")),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(brightness: Brightness.dark);
    final message = _current;
    final when = DateTime.fromMillisecondsSinceEpoch(
      message.serverCreatedMs ?? message.createdLocalMs,
    );
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: () => setState(() => _chrome = !_chrome),
              child: PageView.builder(
                controller: _pages,
                itemCount: widget.images.length,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                onPageChanged: (i) => setState(() {
                  _index = i;
                  _zoomed = false;
                }),
                itemBuilder: (context, i) => _ZoomPage(
                  message: widget.images[i],
                  onZoomChanged: (z) {
                    if (i == _index && z != _zoomed) {
                      setState(() => _zoomed = z);
                    }
                  },
                ),
              ),
            ),
            AnimatedOpacity(
              opacity: _chrome ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: IgnorePointer(
                ignoring: !_chrome,
                child: Column(
                  children: [
                    const MiniPlayerSpacer(),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xCC000000), Color(0x00000000)],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: SizedBox(
                          height: 64,
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Close',
                                color: Colors.white,
                                icon: const Icon(Icons.arrow_back_rounded),
                                onPressed: () => Navigator.pop(context),
                              ),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.nameOf(message.userId),
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(color: Colors.white),
                                    ),
                                    Text(
                                      '${formatDayLabel(when, DateTime.now())}, ${formatClock(context, when)}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.images.length > 1)
                                Padding(
                                  padding: const EdgeInsets.only(right: 16),
                                  child: Text(
                                    '${_index + 1} / ${widget.images.length}',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0xCC000000)],
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (message.body != 'Photo')
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    message.body,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: _saving ? null : _save,
                                    icon: _saving
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.download_rounded),
                                    label: const Text('Save to gallery'),
                                  ),
                                  const SizedBox(width: 10),
                                  IconButton.outlined(
                                    tooltip: 'Open in another app',
                                    color: Colors.white,
                                    icon: const Icon(Icons.open_in_new_rounded),
                                    onPressed: _openElsewhere,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage({required this.message, required this.onZoomChanged});

  final LocalMessage message;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    _transform.addListener(
      () => widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.02),
    );
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom(TapDownDetails details) {
    final zoomedIn = _transform.value.getMaxScaleOnAxis() > 1.02;
    if (zoomedIn) {
      _transform.value = Matrix4.identity();
    } else {
      final p = details.localPosition;
      _transform.value = Matrix4.identity()
        ..translateByDouble(-p.dx * 1.5, -p.dy * 1.5, 0, 1)
        ..scaleByDouble(2.5, 2.5, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: _toggleZoom,
      onDoubleTap: () {},
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: Hero(
            tag: 'media_${widget.message.id}',
            child: LocalImage(message: widget.message, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

/// Shows a view-once photo from memory. Closing it ends the one and only view.
class ViewOnceViewerPage extends StatelessWidget {
  const ViewOnceViewerPage({
    super.key,
    required this.bytes,
    required this.senderName,
    this.caption,
  });

  final Uint8List bytes;
  final String senderName;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).copyWith(brightness: Brightness.dark);
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Column(
          children: [
            const MiniPlayerSpacer(),
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: 56,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      color: Colors.white,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        '$senderName  ·  View once',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: Text(
                  caption == null || caption!.isEmpty
                      ? 'This photo disappears when you close it.'
                      : '$caption\n\nThis photo disappears when you close it.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
