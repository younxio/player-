/// =============================================================================
/// ENHANCED PLAYER SCREEN - FULL-SCREEN WITH WINDOW MANAGEMENT
/// =============================================================================
///
/// Full-screen media player with:
/// - Window management (fullscreen, always on top, aspect ratio)
/// - VLC-style keyboard shortcuts
/// - Enhanced controls
/// - MediaSource abstraction support

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../providers/enhanced_app_providers.dart';
import '../services/enhanced_player_service.dart';
import '../services/window_manager_service.dart';
import '../theme/app_theme.dart';
import '../widgets/seek_bar.dart';

/// Enhanced player screen with window management
///
/// Provides immersive playback with hardware-level window control.
class EnhancedPlayerScreen extends ConsumerStatefulWidget {
  const EnhancedPlayerScreen({super.key});

  @override
  ConsumerState<EnhancedPlayerScreen> createState() => _EnhancedPlayerScreenState();
}

class _EnhancedPlayerScreenState extends ConsumerState<EnhancedPlayerScreen> {
  @override
  void initState() {
    super.initState();
    // Initialize window manager when entering player
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeWindow();
    });
  }

  Future<void> _initializeWindow() async {
    final windowService = ref.read(windowManagerServiceProvider);
    await windowService.initialize();
  }

  @override
  Widget build(BuildContext context) {
    final playerService = ref.watch(enhancedPlayerServiceProvider);
    final showControls = ref.watch(showControlsProvider);
    final isFullscreen = ref.watch(isFullscreenProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: _KeyboardHandler(
        child: MouseRegion(
          onHover: (_) => _onUserActivity(),
          child: GestureDetector(
            onTap: () => _toggleControls(),
            behavior: HitTestBehavior.translucent,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Video layer
                _VideoLayer(playerService: playerService),

                // Controls overlay
                AnimatedOpacity(
                  opacity: showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !showControls,
                    child: _ControlsOverlay(
                      onUserActivity: _onUserActivity,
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

  void _toggleControls() {
    final current = ref.read(showControlsProvider);
    ref.read(showControlsProvider.notifier).state = !current;
  }

  void _onUserActivity() {
    ref.read(showControlsProvider.notifier).state = true;
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        ref.read(showControlsProvider.notifier).state = false;
      }
    });
  }
}

/// Keyboard handler with VLC-style shortcuts
class _KeyboardHandler extends ConsumerWidget {
  final Widget child;

  const _KeyboardHandler({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerService = ref.watch(enhancedPlayerServiceProvider);
    final windowService = ref.watch(windowManagerServiceProvider);

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          switch (event.logicalKey) {
            // Playback controls
            case LogicalKeyboardKey.space:
            case LogicalKeyboardKey.mediaPlayPause:
              playerService.togglePlayPause();
              return KeyEventResult.handled;

            // Seeking
            case LogicalKeyboardKey.arrowLeft:
            case LogicalKeyboardKey.mediaRewind:
              playerService.seekRelative(const Duration(seconds: -10));
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowRight:
            case LogicalKeyboardKey.mediaFastForward:
              playerService.seekRelative(const Duration(seconds: 10));
              return KeyEventResult.handled;

            // Volume
            case LogicalKeyboardKey.arrowUp:
              final currentVol = playerService.volume;
              playerService.setVolume((currentVol + 5).clamp(0, 100));
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowDown:
              final currentVol = playerService.volume;
              playerService.setVolume((currentVol - 5).clamp(0, 100));
              return KeyEventResult.handled;

            // Fullscreen
            case LogicalKeyboardKey.keyF:
            case LogicalKeyboardKey.f11:
              windowService.toggleFullscreen();
              return KeyEventResult.handled;

            // Always on top
            case LogicalKeyboardKey.keyT:
              windowService.toggleAlwaysOnTop();
              return KeyEventResult.handled;

            // Exit/Back
            case LogicalKeyboardKey.escape:
              Navigator.of(context).pop();
              return KeyEventResult.handled;

            default:
              return KeyEventResult.ignored;
          }
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}

/// Video rendering layer
class _VideoLayer extends StatelessWidget {
  final EnhancedPlayerService playerService;

  const _VideoLayer({required this.playerService});

  @override
  Widget build(BuildContext context) {
    return Video(
      controller: playerService.videoController,
      fit: BoxFit.contain,
      fill: Colors.black,
      filterQuality: FilterQuality.high,
      controls: NoVideoControls,
    );
  }
}

/// Controls overlay
class _ControlsOverlay extends ConsumerWidget {
  final VoidCallback onUserActivity;

  const _ControlsOverlay({required this.onUserActivity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sourceAsync = ref.watch(currentSourceProvider);
    final source = sourceAsync.when(
      data: (s) => s,
      loading: () => null,
      error: (_, __) => null,
    );

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.overlay,
            Colors.transparent,
            Colors.transparent,
            AppColors.overlay,
          ],
          stops: const [0.0, 0.2, 0.8, 1.0],
        ),
      ),
      child: Column(
        children: [
          // Top bar
          _TopBar(
            title: source?.title ?? 'Unknown',
            onUserActivity: onUserActivity,
          ),
          const Spacer(),
          // Bottom controls
          _BottomControls(onUserActivity: onUserActivity),
        ],
      ),
    );
  }
}

/// Top bar with back button and window controls
class _TopBar extends ConsumerWidget {
  final String title;
  final VoidCallback onUserActivity;

  const _TopBar({required this.title, required this.onUserActivity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final windowService = ref.watch(windowManagerServiceProvider);
    final isFullscreen = ref.watch(isFullscreenProvider);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            IconButton(
              onPressed: () {
                onUserActivity();
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                backgroundColor: AppColors.surface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // Window controls
            IconButton(
              onPressed: () {
                onUserActivity();
                windowService.toggleAlwaysOnTop();
              },
              icon: const Icon(Icons.push_pin),
              tooltip: 'Always on Top (T)',
              color: AppColors.textPrimary,
            ),
            IconButton(
              onPressed: () {
                onUserActivity();
                windowService.toggleFullscreen();
              },
              icon: Icon(isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
              tooltip: 'Fullscreen (F)',
              color: AppColors.textPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom controls with seek bar
class _BottomControls extends ConsumerWidget {
  final VoidCallback onUserActivity;

  const _BottomControls({required this.onUserActivity});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerService = ref.watch(enhancedPlayerServiceProvider);
    final positionAsync = ref.watch(positionProvider);
    final durationAsync = ref.watch(durationProvider);
    final isPlaying = ref.watch(isPlayingProvider);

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
            SeekBar(
              position: position,
              duration: duration,
              onSeek: (newPosition) {
                onUserActivity();
                playerService.seek(newPosition);
              },
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: () {
                    onUserActivity();
                    playerService.seekRelative(const Duration(seconds: -10));
                  },
                  icon: const Icon(Icons.replay_10),
                  color: AppColors.textPrimary,
                  iconSize: 40,
                ),
                const SizedBox(width: 24),
                Material(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(50),
                  child: InkWell(
                    onTap: () {
                      onUserActivity();
                      playerService.togglePlayPause();
                    },
                    borderRadius: BorderRadius.circular(50),
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(50),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.4),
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
                ),
                const SizedBox(width: 24),
                IconButton(
                  onPressed: () {
                    onUserActivity();
                    playerService.seekRelative(const Duration(seconds: 10));
                  },
                  icon: const Icon(Icons.forward_10),
                  color: AppColors.textPrimary,
                  iconSize: 40,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Space: Play | ←/→: Seek | ↑/↓: Volume | F: Fullscreen | T: Always on Top | Esc: Back',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textMuted.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
