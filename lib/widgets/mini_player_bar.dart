/// =============================================================================
/// MINI-PLAYER BAR - GLOBAL PLAYBACK CONTROLS
/// =============================================================================
///
/// Docked playback control bar that stays visible while browsing the library.
/// Enables background playback with quick access to controls.
///
/// Features:
/// - Collapsible/expandable design
/// - Seek, play/pause, skip controls
/// - Current media info display
/// - Tap to expand to full player

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media/media_source.dart';
import '../providers/enhanced_app_providers.dart';
import '../screens/enhanced_player_screen.dart';
import '../theme/app_theme.dart';

/// Mini-player bar widget - docked at bottom of library screen
///
/// Shows current playback state with expand/collapse functionality.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sourceAsync = ref.watch(currentSourceProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final positionAsync = ref.watch(positionProvider);
    final durationAsync = ref.watch(durationProvider);

    final source = sourceAsync.when(
      data: (s) => s,
      loading: () => null,
      error: (_, __) => null,
    );

    // Don't show if no media loaded
    if (source == null) return const SizedBox.shrink();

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

    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;

    return GestureDetector(
      onTap: () => _expandToFullPlayer(context),
      child: Container(
        height: 72,
        decoration: BoxDecoration(
          color: AppColors.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Progress bar
            LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              backgroundColor: AppColors.progressBackground,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accent),
              minHeight: 2,
            ),

            // Main content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    // Thumbnail/icon
                    _MediaThumbnail(source: source),

                    const SizedBox(width: 12),

                    // Title and info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            source.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDuration(position) + ' / ' + _formatDuration(duration),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Controls
                    _PlaybackControls(isPlaying: isPlaying),

                    // Expand button
                    IconButton(
                      onPressed: () => _expandToFullPlayer(context),
                      icon: const Icon(Icons.fullscreen),
                      tooltip: 'Expand',
                      color: AppColors.textSecondary,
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

  void _expandToFullPlayer(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const EnhancedPlayerScreen(),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

/// Media thumbnail/icon for mini-player
class _MediaThumbnail extends StatelessWidget {
  final MediaSource source;

  const _MediaThumbnail({required this.source});

  @override
  Widget build(BuildContext context) {
    final isVideo = source is LocalFileMediaSource &&
        (source as LocalFileMediaSource).isVideo;

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(
        isVideo ? Icons.movie : Icons.music_note,
        color: AppColors.accent,
        size: 24,
      ),
    );
  }
}

/// Playback controls for mini-player
class _PlaybackControls extends ConsumerWidget {
  final bool isPlaying;

  const _PlaybackControls({required this.isPlaying});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerService = ref.watch(enhancedPlayerServiceProvider);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Rewind 10s
        IconButton(
          onPressed: () => playerService.seekRelative(const Duration(seconds: -10)),
          icon: const Icon(Icons.replay_10),
          color: AppColors.textPrimary,
          iconSize: 24,
        ),

        // Play/Pause
        IconButton(
          onPressed: () => playerService.togglePlayPause(),
          icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
          color: AppColors.accent,
          iconSize: 32,
        ),

        // Forward 10s
        IconButton(
          onPressed: () => playerService.seekRelative(const Duration(seconds: 10)),
          icon: const Icon(Icons.forward_10),
          color: AppColors.textPrimary,
          iconSize: 24,
        ),
      ],
    );
  }
}
