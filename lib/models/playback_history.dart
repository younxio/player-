/// =============================================================================
/// PLAYBACK HISTORY & EVENT BUFFER - ANALYTICS FOUNDATION
/// =============================================================================
///
/// Tracks playback events for V4.0 Context-Aware Intelligence.
/// Records watch patterns, completion rates, and user behavior.
///
/// Future V4.0 Payoff: "Most Watched", "Top Recommendations", "Continue Watching"

import 'dart:convert';

/// Playback event types for the event buffer
enum PlaybackEventType {
  /// Playback started
  start,
  
  /// Playback paused
  pause,
  
  /// Playback resumed
  resume,
  
  /// Seek operation performed
  seek,
  
  /// Playback completed (watched to end)
  complete,
  
  /// Playback stopped (user exited)
  stop,
  
  /// Heartbeat - periodic position update
  heartbeat,
  
  /// Error occurred
  error,
}

/// Individual playback event
/// 
/// Stored in the event buffer for real-time processing and
/// later aggregated into history records.
class PlaybackEvent {
  /// Event ID (auto-generated)
  final int? id;
  
  /// Associated media item ID
  final int mediaItemId;
  
  /// Type of event
  final PlaybackEventType type;
  
  /// Position in media when event occurred
  final Duration position;
  
  /// Timestamp of the event
  final DateTime timestamp;
  
  /// Additional metadata (JSON)
  final Map<String, dynamic>? metadata;

  const PlaybackEvent({
    this.id,
    required this.mediaItemId,
    required this.type,
    required this.position,
    required this.timestamp,
    this.metadata,
  });

  /// Create from database map
  factory PlaybackEvent.fromMap(Map<String, dynamic> map) {
    return PlaybackEvent(
      id: map['id'] as int?,
      mediaItemId: map['media_item_id'] as int,
      type: PlaybackEventType.values.byName(map['event_type'] as String),
      position: Duration(milliseconds: map['position_ms'] as int),
      timestamp: DateTime.parse(map['timestamp'] as String),
      metadata: map['metadata'] != null
          ? jsonDecode(map['metadata'] as String) as Map<String, dynamic>
          : null,
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'media_item_id': mediaItemId,
      'event_type': type.name,
      'position_ms': position.inMilliseconds,
      'timestamp': timestamp.toIso8601String(),
      if (metadata != null) 'metadata': jsonEncode(metadata),
    };
  }

  @override
  String toString() {
    return 'PlaybackEvent(${type.name}, media: $mediaItemId, pos: ${position.inSeconds}s)';
  }
}

/// Aggregated playback history record
/// 
/// Summarizes a complete watch session with statistics.
/// Used for analytics and recommendations in V4.0.
class PlaybackHistory {
  /// History record ID
  final int? id;
  
  /// Media item ID
  final int mediaItemId;
  
  /// When the session started
  final DateTime startTime;
  
  /// When the session ended
  final DateTime endTime;
  
  /// Starting position
  final Duration startPosition;
  
  /// Ending position
  final Duration endPosition;
  
  /// Total duration of the media
  final Duration? mediaDuration;
  
  /// Whether the media was watched to completion (>90%)
  final bool wasCompleted;
  
  /// Watch time (actual time spent, accounting for seeks)
  final Duration watchTime;
  
  /// Number of pause events
  final int pauseCount;
  
  /// Number of seek events
  final int seekCount;
  
  /// Number of heartbeat events
  final int heartbeatCount;
  
  /// Completion percentage (0.0 to 1.0)
  final double completionPercentage;

  const PlaybackHistory({
    this.id,
    required this.mediaItemId,
    required this.startTime,
    required this.endTime,
    required this.startPosition,
    required this.endPosition,
    this.mediaDuration,
    required this.wasCompleted,
    required this.watchTime,
    required this.pauseCount,
    required this.seekCount,
    required this.heartbeatCount,
    required this.completionPercentage,
  });

  /// Create from database map
  factory PlaybackHistory.fromMap(Map<String, dynamic> map) {
    return PlaybackHistory(
      id: map['id'] as int?,
      mediaItemId: map['media_item_id'] as int,
      startTime: DateTime.parse(map['start_time'] as String),
      endTime: DateTime.parse(map['end_time'] as String),
      startPosition: Duration(milliseconds: map['start_position_ms'] as int),
      endPosition: Duration(milliseconds: map['end_position_ms'] as int),
      mediaDuration: map['media_duration_ms'] != null
          ? Duration(milliseconds: map['media_duration_ms'] as int)
          : null,
      wasCompleted: (map['was_completed'] as int) == 1,
      watchTime: Duration(milliseconds: map['watch_time_ms'] as int),
      pauseCount: map['pause_count'] as int,
      seekCount: map['seek_count'] as int,
      heartbeatCount: map['heartbeat_count'] as int,
      completionPercentage: map['completion_percentage'] as double,
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'media_item_id': mediaItemId,
      'start_time': startTime.toIso8601String(),
      'end_time': endTime.toIso8601String(),
      'start_position_ms': startPosition.inMilliseconds,
      'end_position_ms': endPosition.inMilliseconds,
      if (mediaDuration != null) 'media_duration_ms': mediaDuration!.inMilliseconds,
      'was_completed': wasCompleted ? 1 : 0,
      'watch_time_ms': watchTime.inMilliseconds,
      'pause_count': pauseCount,
      'seek_count': seekCount,
      'heartbeat_count': heartbeatCount,
      'completion_percentage': completionPercentage,
    };
  }

  /// Get session duration (wall clock time)
  Duration get sessionDuration => endTime.difference(startTime);

  /// Get formatted watch time
  String get formattedWatchTime {
    final hours = watchTime.inHours;
    final minutes = watchTime.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }

  /// Get completion percentage as formatted string
  String get formattedCompletion {
    return '${(completionPercentage * 100).toStringAsFixed(1)}%';
  }

  @override
  String toString() {
    return 'PlaybackHistory(media: $mediaItemId, completed: $wasCompleted, watchTime: $formattedWatchTime)';
  }
}

/// Watch statistics for a media item
/// 
/// Aggregated from all history records for a specific media item.
/// Used for "Most Watched" and recommendation algorithms.
class WatchStatistics {
  /// Media item ID
  final int mediaItemId;
  
  /// Total number of watch sessions
  final int totalSessions;
  
  /// Total watch time across all sessions
  final Duration totalWatchTime;
  
  /// Number of times completed
  final int completionCount;
  
  /// Average completion percentage
  final double averageCompletion;
  
  /// Last watched timestamp
  final DateTime? lastWatched;
  
  /// First watched timestamp
  final DateTime? firstWatched;
  
  /// Whether this is a "favorite" (watched multiple times or >80% completion)
  final bool isFavorite;

  const WatchStatistics({
    required this.mediaItemId,
    required this.totalSessions,
    required this.totalWatchTime,
    required this.completionCount,
    required this.averageCompletion,
    this.lastWatched,
    this.firstWatched,
    required this.isFavorite,
  });

  /// Get formatted total watch time
  String get formattedTotalWatchTime {
    final hours = totalWatchTime.inHours;
    final minutes = totalWatchTime.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }
}
