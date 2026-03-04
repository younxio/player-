/// =============================================================================
/// PLAYER SERVICE - MEDIA_KIT WRAPPER
/// =============================================================================
///
/// High-level abstraction over media_kit's Player and VideoController.
/// Manages playback state, handles resume functionality, and provides
/// a reactive interface for the UI layer.
///
/// Features:
/// - VLC-grade format support via libmpv
/// - Hardware acceleration
/// - Resume position persistence
/// - Stream-based state management
library;

import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/media_item.dart';
import 'database_service.dart';

/// Playback state enumeration
enum PlaybackState {
  idle,
  loading,
  playing,
  paused,
  completed,
  error,
}

/// Player service for media playback management
/// 
/// Wraps media_kit's Player class and provides:
/// - Unified playback control interface
/// - Resume position tracking and persistence
/// - Reactive state streams for UI binding
/// - Hardware-accelerated video rendering
class PlayerService {
  // Core media_kit components
  late final Player _player;
  VideoController? _videoController;
  
  // Database service for resume position persistence
  final DatabaseService _databaseService;
  
  // Current media item being played
  MediaItem? _currentMediaItem;
  
  // Timer for periodic position saving
  Timer? _savePositionTimer;
  
  // Stream controllers for reactive state
  final _playbackStateController = StreamController<PlaybackState>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _currentMediaController = StreamController<MediaItem?>.broadcast();
  
  // Constants for position save interval (30 seconds)
  static const _positionSaveInterval = Duration(seconds: 30);
  static const _positionSaveThreshold = Duration(seconds: 5);

  /// Constructor
  /// 
  /// Initializes the media_kit player with optimal configuration for
  /// desktop playback including hardware acceleration.
  PlayerService({DatabaseService? databaseService})
      : _databaseService = databaseService ?? DatabaseService() {
    _initializePlayer();
  }

  /// Initialize the underlying media_kit player
  /// 
  /// Configures:
  /// - Hardware video decoding for performance
  /// - Audio normalization
  /// - Buffer settings for smooth playback
  void _initializePlayer() {
    _player = Player(
      configuration: const PlayerConfiguration(
        // Enable hardware acceleration for video decoding
        vo: 'gpu',
        // Log level for debugging (can be set to none in production)
        logLevel: MPVLogLevel.warn,
        // Buffer configuration for smooth streaming
        bufferSize: 64 * 1024 * 1024, // 64MB
      ),
    );

    // Listen to player state changes
    _player.stream.playing.listen((isPlaying) {
      _playbackStateController.add(
        isPlaying ? PlaybackState.playing : PlaybackState.paused,
      );
      _managePositionTimer(isPlaying);
    });

    // Listen to playback completion
    _player.stream.completed.listen((isCompleted) {
      if (isCompleted) {
        _playbackStateController.add(PlaybackState.completed);
        _onPlaybackCompleted();
      }
    });

    // Listen to position updates
    _player.stream.position.listen((position) {
      _positionController.add(position);
    });

    // Listen to duration updates
    _player.stream.duration.listen((duration) {
      _durationController.add(duration);
      _updateMediaDuration(duration);
        });

    // Listen to errors
    _player.stream.error.listen((error) {
      _playbackStateController.add(PlaybackState.error);
        });
  }

  /// Get the VideoController for rendering
  /// 
  /// Creates the controller on first access to ensure player is ready.
  /// The Video widget uses this controller for GPU-accelerated rendering.
  VideoController get videoController {
    _videoController ??= VideoController(_player);
    return _videoController!;
  }

  // ============================================================================
  // STREAM GETTERS - For reactive UI binding
  // ============================================================================

  /// Stream of playback state changes
  Stream<PlaybackState> get playbackStateStream => _playbackStateController.stream;

  /// Stream of position updates
  Stream<Duration> get positionStream => _positionController.stream;

  /// Stream of duration updates
  Stream<Duration> get durationStream => _durationController.stream;

  /// Stream of current media changes
  Stream<MediaItem?> get currentMediaStream => _currentMediaController.stream;

  /// Current playback state (synchronous)
  PlaybackState get currentState {
    if (_player.state.completed) return PlaybackState.completed;
    if (_player.state.playing) return PlaybackState.playing;
    if (_currentMediaItem != null) return PlaybackState.paused;
    return PlaybackState.idle;
  }

  /// Current position
  Duration get currentPosition => _player.state.position;

  /// Current duration
  Duration? get currentDuration => _player.state.duration;

  /// Current media item
  MediaItem? get currentMediaItem => _currentMediaItem;

  /// Whether currently playing
  bool get isPlaying => _player.state.playing;

  /// Whether a media item is loaded
  bool get hasMedia => _currentMediaItem != null;

  // ============================================================================
  // PLAYBACK CONTROL METHODS
  // ============================================================================

  /// Open a media file for playback
  /// 
  /// Parameters:
  /// - mediaItem: The media item to play (includes resume position)
  /// - autoPlay: Whether to start playing immediately (default: true)
  /// 
  /// Loads the file and seeks to the last known position if resuming.
  Future<void> openFile(MediaItem mediaItem, {bool autoPlay = true}) async {
    try {
      _playbackStateController.add(PlaybackState.loading);
      
      // Verify file exists
      final file = File(mediaItem.filePath);
      if (!await file.exists()) {
        throw FileSystemException('Media file not found', mediaItem.filePath);
      }

      // Update current media
      _currentMediaItem = mediaItem;
      _currentMediaController.add(mediaItem);

      // Open the media file
      await _player.open(Media(mediaItem.filePath));

      // Seek to resume position if available (but not too close to end)
      if (mediaItem.hasResumePosition && mediaItem.durationMs != null) {
        final resumePosition = Duration(milliseconds: mediaItem.lastPositionMs);
        final totalDuration = Duration(milliseconds: mediaItem.durationMs!);
        
        // Only resume if we're not within the last 10% of the video
        if (resumePosition < totalDuration * 0.9) {
          await _player.seek(resumePosition);
        }
      }

      // Set playback state
      if (autoPlay) {
        await play();
      } else {
        await pause();
      }

    } catch (e) {
      _playbackStateController.add(PlaybackState.error);
      rethrow;
    }
  }

  /// Start or resume playback
  Future<void> play() async {
    if (_currentMediaItem == null) return;
    await _player.play();
  }

  /// Pause playback
  Future<void> pause() async {
    await _player.pause();
  }

  /// Toggle between play and pause
  Future<void> togglePlayPause() async {
    if (_player.state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  /// Seek to a specific position
  /// 
  /// Parameters:
  /// - position: Target position as Duration
  Future<void> seek(Duration position) async {
    await _player.seek(position);
  }

  /// Seek relative to current position (forward or backward)
  ///
  /// Parameters:
  /// - offset: Duration to seek (positive for forward, negative for backward)
  Future<void> seekRelative(Duration offset) async {
    final currentPos = _player.state.position;
    final duration = _player.state.duration ?? Duration.zero;
    
    // Calculate new position in milliseconds
    final newPositionMs = currentPos.inMilliseconds + offset.inMilliseconds;
    
    // Clamp to valid range [0, duration]
    final clampedMs = newPositionMs.clamp(0, duration.inMilliseconds);
    final clampedPosition = Duration(milliseconds: clampedMs);
    
    await seek(clampedPosition);
  }

  /// Stop playback and clear current media
  Future<void> stop() async {
    // Save final position before stopping
    await _saveCurrentPosition();
    
    await _player.stop();
    _currentMediaItem = null;
    _currentMediaController.add(null);
    _playbackStateController.add(PlaybackState.idle);
    _managePositionTimer(false);
  }

  /// Adjust playback volume
  /// 
  /// Parameters:
  /// - volume: 0.0 to 100.0
  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume.clamp(0.0, 100.0));
  }

  /// Get current volume
  double get volume => _player.state.volume;

  /// Set playback speed/rate
  /// 
  /// Parameters:
  /// - rate: Speed multiplier (0.5 to 4.0 typical)
  Future<void> setPlaybackRate(double rate) async {
    await _player.setRate(rate.clamp(0.5, 4.0));
  }

  /// Get current playback rate
  double get playbackRate => _player.state.rate;

  // ============================================================================
  // RESUME POSITION MANAGEMENT
  // ============================================================================

  /// Manage the periodic position save timer
  /// 
  /// Starts timer when playing, stops when paused.
  void _managePositionTimer(bool isPlaying) {
    if (isPlaying) {
      _savePositionTimer?.cancel();
      _savePositionTimer = Timer.periodic(_positionSaveInterval, (_) {
        _saveCurrentPosition();
      });
    } else {
      _savePositionTimer?.cancel();
      _savePositionTimer = null;
      // Save immediately when pausing
      _saveCurrentPosition();
    }
  }

  /// Save current playback position to database
  /// 
  /// Only saves if:
  /// - We have a current media item with ID
  /// - Current position is past the threshold (avoid saving at start)
  /// - Duration is known
  Future<void> _saveCurrentPosition() async {
    if (_currentMediaItem?.id == null) return;
    
    final position = _player.state.position;
    if (position < _positionSaveThreshold) return;
    
    final duration = _player.state.duration;
    if (duration == Duration.zero) return;

    // Don't save if we're near the end (within 5%)
    if (position > duration * 0.95) return;

    try {
      await _databaseService.updatePlaybackPosition(
        _currentMediaItem!.id!,
        position.inMilliseconds,
      );
      
      // Update local cache
      _currentMediaItem = _currentMediaItem!.copyWith(
        lastPositionMs: position.inMilliseconds,
      );
    } catch (e) {
      // Silent failure - position save is non-critical
      print('Failed to save playback position: $e');
    }
  }

  /// Update media duration in database when discovered
  Future<void> _updateMediaDuration(Duration duration) async {
    if (_currentMediaItem?.id == null) return;
    if (_currentMediaItem?.durationMs != null) return; // Already known

    try {
      await _databaseService.updateDuration(
        _currentMediaItem!.id!,
        duration.inMilliseconds,
      );
      
      // Update local cache
      _currentMediaItem = _currentMediaItem!.copyWith(
        durationMs: duration.inMilliseconds,
      );
      _currentMediaController.add(_currentMediaItem);
    } catch (e) {
      print('Failed to update media duration: $e');
    }
  }

  /// Handle playback completion
  /// 
  /// Resets position to 0 in database (video was fully watched)
  Future<void> _onPlaybackCompleted() async {
    if (_currentMediaItem?.id == null) return;

    try {
      await _databaseService.updatePlaybackPosition(
        _currentMediaItem!.id!,
        0, // Reset resume position
      );
    } catch (e) {
      print('Failed to reset playback position: $e');
    }
  }

  // ============================================================================
  // CLEANUP
  // ============================================================================

  /// Dispose the player service
  /// 
  /// Saves final position, stops playback, and releases resources.
  Future<void> dispose() async {
    // Save final position
    await _saveCurrentPosition();
    
    // Cancel timer
    _savePositionTimer?.cancel();
    
    // Close stream controllers
    await _playbackStateController.close();
    await _positionController.close();
    await _durationController.close();
    await _currentMediaController.close();
    
    // Dispose media_kit components
    await _player.dispose();
  }
}
