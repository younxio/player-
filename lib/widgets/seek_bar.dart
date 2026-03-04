/// =============================================================================
/// SEEK BAR WIDGET - CUSTOM MEDIA SEEK CONTROLS
/// =============================================================================
///
/// A custom seek bar with progress indication, time display, and
/// chapter markers support. Designed for the cinematic dark theme.
///
/// Features:
/// - Smooth seeking with drag feedback
/// - Time preview on hover (desktop)
/// - Buffered progress indication
/// - Keyboard shortcut support
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Custom seek bar widget for media playback
///
/// Displays a slider with time labels and optional preview.
class SeekBar extends StatelessWidget {
  /// Current playback position
  final Duration position;
  
  /// Total media duration
  final Duration duration;
  
  /// Callback when user seeks to a new position
  final ValueChanged<Duration> onSeek;
  
  /// Whether the seek bar is enabled
  final bool enabled;
  
  /// Buffer progress (optional, for streaming)
  final Duration? buffer;

  const SeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.enabled = true,
    this.buffer,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate progress values
    final maxMs = duration.inMilliseconds;
    final currentMs = position.inMilliseconds;
    final bufferMs = buffer?.inMilliseconds ?? 0;
    
    final progress = maxMs > 0 ? currentMs / maxMs : 0.0;
    final bufferProgress = maxMs > 0 ? bufferMs / maxMs : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Slider with buffer indication
          Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Background track
              Container(
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.progressBackground,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              // Buffer progress (if available)
              if (buffer != null && bufferProgress > 0)
                FractionallySizedBox(
                  widthFactor: bufferProgress.clamp(0.0, 1.0),
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              
              // Main slider
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  activeTrackColor: AppColors.accent,
                  inactiveTrackColor: Colors.transparent,
                  thumbColor: AppColors.accent,
                  overlayColor: AppColors.accent.withOpacity(0.2),
                  thumbShape: const _SeekBarThumbShape(),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                ),
                child: Slider(
                  value: progress.clamp(0.0, 1.0),
                  onChanged: enabled && maxMs > 0
                      ? (value) => onSeek(Duration(milliseconds: (value * maxMs).round()))
                      : null,
                ),
              ),
            ],
          ),
          
          // Time labels
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Current position
                Text(
                  _formatDuration(position),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontFamily: 'monospace',
                  ),
                ),
                
                // Total duration
                Text(
                  _formatDuration(duration),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Format duration as MM:SS or HH:MM:SS
  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

/// Custom thumb shape for the seek bar
class _SeekBarThumbShape extends SliderComponentShape {
  const _SeekBarThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    return const Size(16, 16);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    
    // Outer glow
    final glowPaint = Paint()
      ..color = sliderTheme.thumbColor!.withOpacity(0.3)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    
    canvas.drawCircle(center, 12, glowPaint);
    
    // Main thumb circle
    final thumbPaint = Paint()
      ..color = sliderTheme.thumbColor!
      ..style = PaintingStyle.fill;
    
    canvas.drawCircle(center, 8, thumbPaint);
    
    // Inner highlight
    final highlightPaint = Paint()
      ..color = Colors.white.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    
    canvas.drawCircle(center - const Offset(1, 1), 4, highlightPaint);
  }
}

/// Keyboard shortcut handler for seeking
///
/// Wraps a child widget and handles arrow key events for seeking.
class SeekKeyboardHandler extends StatelessWidget {
  final Widget child;
  final VoidCallback? onSeekBackward;
  final VoidCallback? onSeekForward;
  final VoidCallback? onTogglePlayPause;

  const SeekKeyboardHandler({
    super.key,
    required this.child,
    this.onSeekBackward,
    this.onSeekForward,
    this.onTogglePlayPause,
  });

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          switch (event.logicalKey) {
            case LogicalKeyboardKey.arrowLeft:
            case LogicalKeyboardKey.mediaRewind:
              onSeekBackward?.call();
              return KeyEventResult.handled;
            case LogicalKeyboardKey.arrowRight:
            case LogicalKeyboardKey.mediaFastForward:
              onSeekForward?.call();
              return KeyEventResult.handled;
            case LogicalKeyboardKey.space:
            case LogicalKeyboardKey.mediaPlayPause:
              onTogglePlayPause?.call();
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
