/// =============================================================================
/// ENHANCED PLAYER SERVICE - GLOBAL SINGLETON WITH MEDIA SOURCE ABSTRACTION
/// =============================================================================
///
/// V1.0 Foundation Player Service with:
/// - MediaSource abstraction (supports local files, URLs, future streams)
/// - Heartbeat listener (5-second atomic persistence)
/// - Event buffer logging (start, stop, heartbeat, seek)
/// - Playback history aggregation
/// - Global state for Mini-Player support
///
/// The Player is a permanent singleton managed by Riverpod, enabling
/// background playback while browsing the library.

import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/media/media_source.dart';
import '../models/playback_history.dart';
import 'enhanced_database_service.dart';

/// Playback state enumeration
enum PlaybackState {
  idle,
  loading,
  playing,
  paused,
  buffering,
  completed,
  error,
}

/// Enhanced player service with foundation features for V2.0/V3.0/V4.0
///
/// Key improvements over V1.0:
/// - MediaSource abstraction (not just file paths)
/// - 5-second heartbeat for atomic persistence
/// - Event buffer logging for analytics
/// - Global singleton state for Mini-Player
class EnhancedPlayerService {
  // Core media_kit components
  late final Player _player;
  VideoController? _videoController;

  // Database service
  final EnhancedDatabaseService _databaseService;

  // Current media source (abstracted - supports files, URLs, streams)
  MediaSource? _currentSource;

  // Session tracking for history aggregation
  DateTime? _sessionStartTime;
  Duration? _sessionStartPosition;
  int _pauseCount = 0;
  int _seekCount = 0;
  int _heartbeatCount = 0;

  // Heartbeat timer (5-second atomic persistence)
  Timer? _heartbeatTimer;
  static const _heartbeatInterval = Duration(seconds: 5);

  // Stream controllers for reactive state
  final _playbackStateController = StreamController<PlaybackState>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration>.broadcast();
  final _sourceController = StreamController<MediaSource?>.broadcast();
  final _bufferingController = StreamController<bool>.broadcast();

  /// Constructor
  EnhancedPlayerService({EnhancedDatabaseService? databaseService})
      : _databaseService = databaseService ?? EnhancedDatabaseService() {
    _initializePlayer();
  }

  /// Initialize the underlying media_kit player
  void _initializePlayer() {
    _player = Player(
      configuration: const PlayerConfiguration(
        vo: 'gpu',
        logLevel: MPVLogLevel.warn,
        bufferSize: 64 * 1024 * 1024,
      ),
    );

    // Playback state monitoring
    _player.stream.playing.listen((isPlaying) {
      final state = isPlaying ? PlaybackState.playing : PlaybackState.paused;
      _playbackStateController.add(state);
      _manageHeartbeatTimer(isPlaying);
    });

    // Buffering state
    _player.stream.buffering.listen((isBuffering) {
      _bufferingController.add(isBuffering);
      if (isBuffering) {
        _playbackStateController.add(PlaybackState.buffering);
      }
    });

    // Completion
    _player.stream.completed.listen((isCompleted) {
      if (isCompleted) {
        _playbackStateController.add(PlaybackState.completed);
        _onPlaybackCompleted();
      }
    });

    // Position updates
    _player.stream.position.listen((position) {
      _positionController.add(position);
    });

    // Duration updates
    _player.stream.duration.listen((duration) {
      if (duration != null) {
        _durationController.add(duration);
        _updateSourceDuration(duration);
      }
    });

    // Error handling
    _player.stream.error.listen((error) {
      if (error != null) {
        _playbackStateController.add(PlaybackState.error);
        _logEvent(PlaybackEventType.error, metadata: {'error': error});
      }
    });
  }

  // ============================================================================
  // PUBLIC API - MediaSource Abstraction
  // ============================================================================

  /// Load and play a media source
  ///
  /// Uses MediaSource abstraction - works with:
  /// - LocalFileMediaSource (V1.0)
  /// - NetworkMediaSource (V2.0 foundation)
  /// - Future: EncryptedMediaSource, CloudMediaSource
  Future<void> loadSource(MediaSource source, {bool autoPlay = true}) async {
    try {
      _playbackStateController.add(PlaybackState.loading);

      // Verify source is accessible
      if (!await source.isAccessible()) {
        throw Exception('Media source is not accessible: ${source.playbackUri}');
      }

      // End previous session if exists
      if (_currentSource != null) {
        await _endSession();
      }

      // Set new source
      _currentSource = source;
      _sourceController.add(source);

      // Log start event
      await _logEvent(PlaybackEventType.start,
          position: source.resumePosition ?? Duration.zero);

      // Open media
      await _player.open(Media(source.playbackUri));

      // Resume if position available
      if (source.resumePosition != null && source.resumePosition! > Duration.zero) {
        await _player.seek(source.resumePosition!);
      }

      // Start new session tracking
      _sessionStartTime = DateTime.now();
      _sessionStartPosition = source.resumePosition ?? Duration.zero;
      _pauseCount = 0;
      _seekCount = 0;
      _heartbeatCount = 0;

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

  /// Convenience: Load from local file
  Future<void> loadFile(String filePath,
      {int? mediaItemId, Duration? resumePosition, bool autoPlay = true}) async {
    final source = MediaSourceFactory.fromFile(
      filePath,
      mediaItemId: mediaItemId,
      resumePosition: resumePosition,
    );
    await loadSource(source, autoPlay: autoPlay);
  }

  /// Convenience: Load from URL (V2.0 foundation)
  Future<void> loadUrl(String url,
      {String? title, String? referer, bool autoPlay = true}) async {
    final source = MediaSourceFactory.fromUrl(
      url,
      title: title,
      referer: referer,
    );
    await loadSource(source, autoPlay: autoPlay);
  }

  // ============================================================================
  // PLAYBACK CONTROLS
  // ============================================================================

  Future<void> play() async {
    if (_currentSource == null) return;
    await _player.play();
    await _logEvent(PlaybackEventType.resume);
  }

  Future<void> pause() async {
    await _player.pause();
    _pauseCount++;
    await _logEvent(PlaybackEventType.pause);
    // Immediate save on pause (in addition to heartbeat)
    await _saveHeartbeatPosition();
  }

  Future<void> togglePlayPause() async {
    if (_player.state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _seekCount++;
    await _logEvent(PlaybackEventType.seek,
        position: position, metadata: {'target_position_ms': position.inMilliseconds});
  }

  Future<void> seekRelative(Duration offset) async {
    final currentPos = _player.state.position;
    final duration = _player.state.duration ?? Duration.zero;
    final newMs = (currentPos.inMilliseconds + offset.inMilliseconds).clamp(0, duration.inMilliseconds);
    await seek(Duration(milliseconds: newMs));
  }

  Future<void> stop() async {
    await _endSession();
    await _player.stop();
    _currentSource = null;
    _sourceController.add(null);
    _playbackStateController.add(PlaybackState.idle);
    _manageHeartbeatTimer(false);
  }

  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume.clamp(0.0, 100.0));
  }

  Future<void> setPlaybackRate(double rate) async {
    await _player.setRate(rate.clamp(0.5, 4.0));
  }

  // ============================================================================
  // HEARTBEAT & ATOMIC PERSISTENCE (Every 5 seconds)
  // ============================================================================

  /// Manage the heartbeat timer
  void _manageHeartbeatTimer(bool isPlaying) {
    if (isPlaying) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
        _onHeartbeat();
      });
    } else {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
  }

  /// Heartbeat callback - atomic persistence
  Future<void> _onHeartbeat() async {
    _heartbeatCount++;

    // Log heartbeat event
    await _logEvent(PlaybackEventType.heartbeat);

    // Save position atomically
    await _saveHeartbeatPosition();
  }

  /// Save current position to database
  Future<void> _saveHeartbeatPosition() async {
    if (_currentSource?.id == null) return;

    final position = _player.state.position;
    final duration = _player.state.duration;

    // Don't save if near the end (< 5%)
    if (duration != null && position > duration * 0.95) return;

    try {
      final mediaItemId = int.parse(_currentSource!.id);
      await _databaseService.updatePlaybackPosition(
        mediaItemId,
        position.inMilliseconds,
      );

      // Update in-memory source
      if (_currentSource is LocalFileMediaSource) {
        _currentSource = (_currentSource as LocalFileMediaSource).copyWith(
          resumePosition: position,
        );
      }
    } catch (e) {
      print('Heartbeat save failed: $e');
    }
  }

  // ============================================================================
  // EVENT BUFFER LOGGING (V4.0 Foundation)
  // ============================================================================

  /// Log a playback event
  Future<void> _logEvent(PlaybackEventType type,
      {Duration? position, Map<String, dynamic>? metadata}) async {
    if (_currentSource?.id == null) return;

    try {
      final mediaItemId = int.parse(_currentSource!.id);
      final event = PlaybackEvent(
        mediaItemId: mediaItemId,
        type: type,
        position: position ?? _player.state.position,
        timestamp: DateTime.now(),
        metadata: metadata,
      );

      await _databaseService.logPlaybackEvent(event);
    } catch (e) {
      print('Event logging failed: $e');
    }
  }

  // ============================================================================
  // SESSION MANAGEMENT & HISTORY
  // ============================================================================

  /// End current session and save history
  Future<void> _endSession() async {
    if (_currentSource?.id == null || _sessionStartTime == null) return;

    final endTime = DateTime.now();
    final endPosition = _player.state.position;
    final duration = _player.state.duration;

    // Calculate metrics
    final watchTimeMs = endTime.difference(_sessionStartTime!).inMilliseconds;
    final completionPercentage = duration != null && duration.inMilliseconds > 0
        ? endPosition.inMilliseconds / duration.inMilliseconds
        : 0.0;
    final wasCompleted = completionPercentage > 0.9;

    try {
      final mediaItemId = int.parse(_currentSource!.id);
      final history = PlaybackHistory(
        mediaItemId: mediaItemId,
        startTime: _sessionStartTime!,
        endTime: endTime,
        startPosition: _sessionStartPosition ?? Duration.zero,
        endPosition: endPosition,
        mediaDuration: duration,
        wasCompleted: wasCompleted,
        watchTime: Duration(milliseconds: watchTimeMs),
        pauseCount: _pauseCount,
        seekCount: _seekCount,
        heartbeatCount: _heartbeatCount,
        completionPercentage: completionPercentage.clamp(0.0, 1.0),
      );

      await _databaseService.savePlaybackHistory(history);

      // Log stop event
      await _logEvent(PlaybackEventType.stop,
          metadata: {'completion_percentage': completionPercentage});

      // Reset position if completed
      if (wasCompleted) {
        await _databaseService.updatePlaybackPosition(mediaItemId, 0);
      }
    } catch (e) {
      print('Session save failed: $e');
    }

    // Reset session state
    _sessionStartTime = null;
    _sessionStartPosition = null;
    _pauseCount = 0;
    _seekCount = 0;
    _heartbeatCount = 0;
  }

  /// Handle playback completion
  Future<void> _onPlaybackCompleted() async {
    await _endSession();
  }

  // ============================================================================
  // DURATION SYNC
  // ============================================================================

  Future<void> _updateSourceDuration(Duration duration) async {
    if (_currentSource?.id == null) return;
    if (_currentSource is! LocalFileMediaSource) return;

    try {
      final localSource = _currentSource as LocalFileMediaSource;
      if (localSource.duration != null) return; // Already known

      _currentSource = localSource.copyWith(duration: duration);
      _sourceController.add(_currentSource);

      final mediaItemId = int.parse(localSource.id);
      await _databaseService.updatePlaybackPosition(
        mediaItemId,
        _player.state.position.inMilliseconds,
      );
    } catch (e) {
      print('Duration update failed: $e');
    }
  }

  // ============================================================================
  // GETTERS & STREAMS
  // ============================================================================

  VideoController get videoController {
    _videoController ??= VideoController(_player);
    return _videoController!;
  }

  Stream<PlaybackState> get playbackStateStream => _playbackStateController.stream;
  Stream<Duration> get positionStream => _positionController.stream;
  Stream<Duration> get durationStream => _durationController.stream;
  Stream<MediaSource?> get sourceStream => _sourceController.stream;
  Stream<bool> get bufferingStream => _bufferingController.stream;

  PlaybackState get currentState {
    if (_player.state.completed) return PlaybackState.completed;
    if (_player.state.buffering) return PlaybackState.buffering;
    if (_player.state.playing) return PlaybackState.playing;
    if (_currentSource != null) return PlaybackState.paused;
    return PlaybackState.idle;
  }

  MediaSource? get currentSource => _currentSource;
  bool get isPlaying => _player.state.playing;
  bool get hasSource => _currentSource != null;
  Duration get currentPosition => _player.state.position;
  Duration? get currentDuration => _player.state.duration;
  double get volume => _player.state.volume;
  double get playbackRate => _player.state.rate;
  bool get isBuffering => _player.state.buffering;

  // ============================================================================
  // CLEANUP
  // ============================================================================

  Future<void> dispose() async {
    await _endSession();
    _heartbeatTimer?.cancel();

    await _playbackStateController.close();
    await _positionController.close();
    await _durationController.close();
    await _sourceController.close();
    await _bufferingController.close();

    await _player.dispose();
  }
}
