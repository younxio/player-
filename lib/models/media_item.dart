/// =============================================================================
/// MEDIA ITEM MODEL - DATA ENTITY
/// =============================================================================
///
/// Defines the core data structure for media files in the local library.
/// This model represents both video and audio files with metadata for
/// resume playback functionality.
///
/// Database Table: media_items
/// Columns: id, title, file_path, duration_ms, last_position_ms, media_type
library;

import 'dart:io';
import 'package:path/path.dart' as path;

/// Enumeration of supported media types
enum MediaType {
  video,
  audio,
  unknown;

  /// Determine media type from file extension
  static MediaType fromExtension(String extension) {
    final ext = extension.toLowerCase();
    if (['.mp4', '.mkv', '.avi', '.mov', '.wmv', '.flv', '.webm', '.m4v', '.ts', '.mpeg', '.mpg'].contains(ext)) {
      return MediaType.video;
    }
    if (['.mp3', '.aac', '.wav', '.flac', '.m4a', '.ogg', '.wma', '.opus'].contains(ext)) {
      return MediaType.audio;
    }
    return MediaType.unknown;
  }
}

/// Media item data model
/// 
/// Represents a media file in the library with:
/// - Unique identifier (database primary key)
/// - Display title (derived from filename)
/// - Absolute file path for playback
/// - Total duration in milliseconds
/// - Last playback position for resume functionality
/// - Media type classification
class MediaItem {
  /// Database primary key (auto-incremented)
  final int? id;
  
  /// Display title (typically filename without extension)
  final String title;
  
  /// Absolute file system path
  final String filePath;
  
  /// Total media duration in milliseconds
  /// Null if not yet determined
  final int? durationMs;
  
  /// Last playback position in milliseconds
  /// Used for resume playback feature
  final int lastPositionMs;
  
  /// Classification: video or audio
  final MediaType mediaType;

  /// Constructor
  const MediaItem({
    this.id,
    required this.title,
    required this.filePath,
    this.durationMs,
    this.lastPositionMs = 0,
    required this.mediaType,
  });

  /// Create MediaItem from database map
  /// 
  /// Used when deserializing from SQLite query results
  factory MediaItem.fromMap(Map<String, dynamic> map) {
    return MediaItem(
      id: map['id'] as int?,
      title: map['title'] as String,
      filePath: map['file_path'] as String,
      durationMs: map['duration_ms'] as int?,
      lastPositionMs: map['last_position_ms'] as int? ?? 0,
      mediaType: MediaType.values.byName(map['media_type'] as String? ?? 'unknown'),
    );
  }

  /// Convert to database map
  /// 
  /// Used when serializing for SQLite insert/update operations
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'file_path': filePath,
      'duration_ms': durationMs,
      'last_position_ms': lastPositionMs,
      'media_type': mediaType.name,
    };
  }

  /// Create a copy with modified fields
  /// 
  /// Implements immutable update pattern for state management
  MediaItem copyWith({
    int? id,
    String? title,
    String? filePath,
    int? durationMs,
    int? lastPositionMs,
    MediaType? mediaType,
  }) {
    return MediaItem(
      id: id ?? this.id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      durationMs: durationMs ?? this.durationMs,
      lastPositionMs: lastPositionMs ?? this.lastPositionMs,
      mediaType: mediaType ?? this.mediaType,
    );
  }

  /// Factory constructor from file system path
  /// 
  /// Creates a MediaItem by scanning file metadata
  static Future<MediaItem> fromFile(String filePath) async {
    // Extract filename and remove extension for title
    final filename = path.basename(filePath);
    final title = path.basenameWithoutExtension(filename);
    
    // Determine media type from extension
    final extension = path.extension(filePath);
    final mediaType = MediaType.fromExtension(extension);
    
    return MediaItem(
      title: title,
      filePath: filePath,
      mediaType: mediaType,
      // Duration will be determined during playback
      // or could be extracted via ffprobe in future versions
    );
  }

  /// Get formatted duration string (HH:MM:SS or MM:SS)
  String? get formattedDuration {
    if (durationMs == null || durationMs == 0) return null;
    
    final duration = Duration(milliseconds: durationMs!);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Get formatted last position string
  String get formattedPosition {
    if (lastPositionMs == 0) return '00:00';
    
    final position = Duration(milliseconds: lastPositionMs);
    final hours = position.inHours;
    final minutes = position.inMinutes.remainder(60);
    final seconds = position.inSeconds.remainder(60);
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Calculate progress percentage (0.0 to 1.0)
  double get progressPercentage {
    if (durationMs == null || durationMs == 0) return 0.0;
    return (lastPositionMs / durationMs!).clamp(0.0, 1.0);
  }

  /// Check if this item has a resume position (watched at least 5 seconds)
  bool get hasResumePosition {
    return lastPositionMs > 5000;
  }

  /// Get file extension
  String get fileExtension {
    return path.extension(filePath).toLowerCase();
  }

  /// Get filename
  String get filename {
    return path.basename(filePath);
  }

  @override
  String toString() {
    return 'MediaItem(id: $id, title: $title, type: $mediaType, path: $filePath)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MediaItem &&
        other.id == id &&
        other.filePath == filePath;
  }

  @override
  int get hashCode => Object.hash(id, filePath);
}
