/// =============================================================================
/// PLAYER SCREEN - VIDEO PLAYBACK WITH CUSTOM CONTROLS
/// =============================================================================
///
/// Full-screen media player with hardware-accelerated video rendering
/// via media_kit_video. Features custom control overlay with seek bar,
/// play/pause, and back navigation.
///
/// Architecture:
/// - Stack-based layout: Video at bottom, controls overlay on top
/// - Riverpod for reactive state management
/// - Auto-hiding controls after inactivity
/// - Keyboard shortcut support
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/media_item.dart';
import '../providers/app_providers.dart';
import '../services/player_service.dart';
import '../theme/app_theme.dart';
import '../widgets/seek_bar.dart';

/// Player screen - full-screen video playback
///
/// Displays the media_kit video widget with custom controls overlay.
class PlayerScreen extends ConsumerStatefulWidget {
  final MediaItem mediaItem;

  const PlayerScreen({
    super.key,
    required this.mediaItem,
  });

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  @override
  void initState() {
    super.initState();
    // Load media when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMedia();
    });
  }

  @override
  void dispose() {
    // Stop playback when leaving screen (saves position)
    final playerService = ref.read(playerServiceProvider);
    playerService.stop();
    super.dispose();
  }

  /// Load the media file into the player
  Future<void> _loadMedia() async {
    final playerService = ref.read(playerServiceProvider);
    try {
      await playerService.openFile(widget.mediaItem);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load media: $e'),
            backgroundColor: AppColors.accent,
          ),
        );
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final playerService = ref.watch(playerServiceProvider);
    final showControls = ref.watch(showControlsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SeekKeyboardHandler(
        onTogglePlayPause: () => playerService.togglePlayPause(),
        onSeekBackward: () => playerService.seekRelative(const Duration(seconds: -10)),
        onSeekForward: () => playerService.seekRelative(const Duration(seconds: 10)),
        child: MouseRegion(
          onHover: (_) => _onUserActivity(ref),
          child: GestureDetector(
            onTap: () => _toggleControls(ref),
            behavior: HitTestBehavior.translucent,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Video layer - uses media_kit_video
                _VideoLayer(playerService: playerService),

                // Controls overlay
                AnimatedOpacity(
                  opacity: showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !showControls,
                    child: _ControlsOverlay(
                      mediaItem: widget.mediaItem,
                      onUserActivity: () => _onUserActivity(ref),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Toggle controls visibility
  void _toggleControls(WidgetRef ref) {
    final current = ref.read(showControlsProvider);
    ref.read(showControlsProvider.notifier).state = !current;
  }

  /// Show controls and reset auto-hide timer
  void _onUserActivity(WidgetRef ref) {
    ref.read(showControlsProvider.notifier).state = true;
    
    // Auto-hide after 3 seconds of inactivity
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        ref.read(showControlsProvider.notifier).state = false;
      }
    });
  }
}

/// Video rendering layer using media_kit_video
///
/// Displays the actual video content with hardware acceleration.
class _VideoLayer extends StatelessWidget {
  final PlayerService playerService;

  const _VideoLayer({required this.playerService});

  @override
  Widget build(BuildContext context) {
    return Video(
      controller: playerService.videoController,
      fit: BoxFit.contain,
      fill: Colors.black,
      // Use high-quality rendering
      filterQuality: FilterQuality.high,
      // Disable default controls (we use custom controls)
      controls: NoVideoControls,
    );
  }
}

/// Custom controls overlay widget
///
/// Contains top bar (back button, title) and bottom bar (seek bar, controls).
class _ControlsOverlay extends ConsumerWidget {
  final MediaItem mediaItem;
  final VoidCallback onUserActivity;

  const _ControlsOverlay({
    required this.mediaItem,
    required this.onUserActivity,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.overlay,
            Colors.transparent,
            Colors.transparent,
            AppColors.overlay,
          ],
          stops: [0.0, 0.2, 0.8, 1.0],
        ),
      ),
      child: Column(
        children: [
          // Top bar
          _TopBar(
            mediaItem: mediaItem,
            onUserActivity: onUserActivity,
          ),

          // Spacer
          const Spacer(),

          // Bottom controls
          _BottomControls(
            onUserActivity: onUserActivity,
          ),
        ],
      ),
    );
  }
}

/// Top bar with back button and title
class _TopBar extends StatelessWidget {
  final MediaItem mediaItem;
  final VoidCallback onUserActivity;

  const _TopBar({
    required this.mediaItem,
    required this.onUserActivity,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // Back button
            IconButton(
              onPressed: () {
                onUserActivity();
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back to Library',
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                backgroundColor: AppColors.surface.withOpacity(0.5),
              ),
            ),

            const SizedBox(width: 16),

            // Title
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mediaItem.title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (mediaItem.durationMs != null)
                    Text(
                      mediaItem.formattedDuration!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),

            // Menu button (placeholder for future features)
            IconButton(
              onPressed: onUserActivity,
              icon: const Icon(Icons.more_vert),
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                backgroundColor: AppColors.surface.withOpacity(0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom controls with seek bar and playback buttons
class _BottomControls extends ConsumerWidget {
  final VoidCallback onUserActivity;

  const _BottomControls({required this.onUserActivity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final positionAsync = ref.watch(positionProvider);
    final durationAsync = ref.watch(durationProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final playerService = ref.watch(playerServiceProvider);

    final position = positionAsync.when(
      data: (d) => d,
      loading: () => Duration.zero,
      error: (_, __) => Duration.zero,
    );

    final duration = durationAsync.when(
      data: (d) => d,
      loading: () => Duration.zero,
      error: (_, __) => Duration.zero,
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Seek bar
            SeekBar(
              position: position,
              duration: duration,
              onSeek: (newPosition) {
                onUserActivity();
                playerService.seek(newPosition);
              },
            ),

            const SizedBox(height: 16),

            // Playback controls row
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Rewind 10s
                _ControlButton(
                  icon: Icons.replay_10,
                  size: 40,
                  onPressed: () {
                    onUserActivity();
                    playerService.seekRelative(const Duration(seconds: -10));
                  },
                ),

                const SizedBox(width: 24),

                // Play/Pause
                _PlayPauseButton(
                  isPlaying: isPlaying,
                  onPressed: () {
                    onUserActivity();
                    playerService.togglePlayPause();
                  },
                ),

                const SizedBox(width: 24),

                // Forward 10s
                _ControlButton(
                  icon: Icons.forward_10,
                  size: 40,
                  onPressed: () {
                    onUserActivity();
                    playerService.seekRelative(const Duration(seconds: 10));
                  },
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Additional info
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Space: Play/Pause • ←/→: Seek 10s',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted.withOpacity(0.7),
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

/// Play/Pause button with visual feedback
class _PlayPauseButton extends StatelessWidget {
  final bool isPlaying;
  final VoidCallback onPressed;

  const _PlayPauseButton({
    required this.isPlaying,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(50),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(50),
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(50),
            boxShadow: [
              BoxShadow(
                color: AppColors.accent.withOpacity(0.4),
                blurRadius: 16,
                spreadRadius: 4,
              ),
            ],
          ),
          child: Icon(
            isPlaying ? Icons.pause : Icons.play_arrow,
            size: 40,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// Generic control button
class _ControlButton extends StatelessWidget {
  final IconData icon;
  final double size;
  final VoidCallback onPressed;

  const _ControlButton({
    required this.icon,
    required this.size,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon),
      iconSize: size,
      color: AppColors.textPrimary,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surface.withOpacity(0.5),
        padding: const EdgeInsets.all(12),
      ),
    );
  }
}
