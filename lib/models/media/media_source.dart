/// =============================================================================
/// ABSTRACT MEDIA SOURCE - FACTORY PATTERN
/// =============================================================================
///
/// Core abstraction layer for media playback sources. This enables the player
/// to handle local files, network URLs (yt-dlp), and encrypted streams
/// through a unified interface.
///
/// Future Extensibility:
/// - V2.0: Add NetworkMediaSource for yt-dlp integration
/// - V3.0: Add EncryptedMediaSource for DRM content
/// - V4.0: Add CloudMediaSource for streaming services

import 'dart:io';

/// Enumeration of supported media source types
enum MediaSourceType {
  /// Local file system path
  localFile,
  
  /// HTTP/HTTPS URL
  networkUrl,
  
  /// Encrypted stream (future)
  encrypted,
  
  /// Cloud storage (future)
  cloud,
}

/// Abstract base class for all media sources
/// 
/// Provides a unified interface that the PlayerService uses to load
/// media regardless of its origin (local file, URL, encrypted stream).
abstract class MediaSource {
  /// Unique identifier for this media source
  final String id;
  
  /// Human-readable title
  final String title;
  
  /// Type of media source
  final MediaSourceType type;
  
  /// Whether this source supports resuming playback
  final bool supportsResume;
  
  /// Last known playback position (for resume functionality)
  final Duration? resumePosition;
  
  /// Total duration (if known)
  final Duration? duration;

  const MediaSource({
    required this.id,
    required this.title,
    required this.type,
    this.supportsResume = false,
    this.resumePosition,
    this.duration,
  });

  /// Get the URI/URL that media_kit should play
  /// 
  /// For local files: file:// path
  /// For network URLs: http:// or https:// URL
  /// For encrypted: custom scheme with decryption info
  String get playbackUri;
  
  /// Get metadata map for database storage
  Map<String, dynamic> toMap();
  
  /// Create a copy with optional modifications
  MediaSource copyWith({
    String? id,
    String? title,
    Duration? resumePosition,
    Duration? duration,
  });
  
  /// Check if the source is currently accessible
  /// 
  /// For local files: checks if file exists
  /// For network: could perform HEAD request
  Future<bool> isAccessible();
  
  @override
  String toString() => 'MediaSource(id: $id, type: $type, title: $title)';
}

/// Local file media source
/// 
/// Represents a media file on the local filesystem.
/// This is the primary source type for V1.0.
class LocalFileMediaSource extends MediaSource {
  /// Absolute file path
  final String filePath;
  
  /// Associated database media item ID (if indexed)
  final int? mediaItemId;

  const LocalFileMediaSource({
    required String id,
    required String title,
    required this.filePath,
    this.mediaItemId,
    Duration? resumePosition,
    Duration? duration,
  }) : super(
          id: id,
          title: title,
          type: MediaSourceType.localFile,
          supportsResume: true,
          resumePosition: resumePosition,
          duration: duration,
        );

  @override
  String get playbackUri => Uri.file(filePath).toString();

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type.name,
      'filePath': filePath,
      'mediaItemId': mediaItemId,
      'resumePositionMs': resumePosition?.inMilliseconds,
      'durationMs': duration?.inMilliseconds,
    };
  }

  @override
  LocalFileMediaSource copyWith({
    String? id,
    String? title,
    String? filePath,
    int? mediaItemId,
    Duration? resumePosition,
    Duration? duration,
  }) {
    return LocalFileMediaSource(
      id: id ?? this.id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      mediaItemId: mediaItemId ?? this.mediaItemId,
      resumePosition: resumePosition ?? this.resumePosition,
      duration: duration ?? this.duration,
    );
  }

  @override
  Future<bool> isAccessible() async {
    try {
      final file = File(filePath);
      return await file.exists();
    } catch (e) {
      return false;
    }
  }

  /// Factory from database MediaItem
  static LocalFileMediaSource fromMediaItem(dynamic mediaItem) {
    return LocalFileMediaSource(
      id: mediaItem.id?.toString() ?? mediaItem.filePath,
      title: mediaItem.title,
      filePath: mediaItem.filePath,
      mediaItemId: mediaItem.id,
      resumePosition: mediaItem.lastPositionMs > 0
          ? Duration(milliseconds: mediaItem.lastPositionMs)
          : null,
      duration: mediaItem.durationMs != null
          ? Duration(milliseconds: mediaItem.durationMs!)
          : null,
    );
  }

  /// Get file extension
  String get fileExtension {
    return filePath.split('.').last.toLowerCase();
  }

  /// Check if this is a video file based on extension
  bool get isVideo {
    const videoExtensions = ['mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'webm', 'm4v', 'ts', 'mpeg', 'mpg'];
    return videoExtensions.contains(fileExtension);
  }

  /// Check if this is an audio file based on extension
  bool get isAudio {
    const audioExtensions = ['mp3', 'aac', 'wav', 'flac', 'm4a', 'ogg', 'wma', 'opus'];
    return audioExtensions.contains(fileExtension);
  }
}

/// Network URL media source
/// 
/// Represents a media stream from a network URL.
/// Foundation for V2.0 yt-dlp integration.
class NetworkMediaSource extends MediaSource {
  /// HTTP/HTTPS URL
  final String url;
  
  /// Optional referer URL
  final String? referer;
  
  /// Optional user agent string
  final String? userAgent;
  
  /// Headers for the HTTP request
  final Map<String, String>? headers;

  const NetworkMediaSource({
    required String id,
    required String title,
    required this.url,
    this.referer,
    this.userAgent,
    this.headers,
    Duration? resumePosition,
    Duration? duration,
  }) : super(
          id: id,
          title: title,
          type: MediaSourceType.networkUrl,
          supportsResume: true,
          resumePosition: resumePosition,
          duration: duration,
        );

  @override
  String get playbackUri => url;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'type': type.name,
      'url': url,
      'referer': referer,
      'userAgent': userAgent,
      'headers': headers,
      'resumePositionMs': resumePosition?.inMilliseconds,
      'durationMs': duration?.inMilliseconds,
    };
  }

  @override
  NetworkMediaSource copyWith({
    String? id,
    String? title,
    String? url,
    String? referer,
    String? userAgent,
    Map<String, String>? headers,
    Duration? resumePosition,
    Duration? duration,
  }) {
    return NetworkMediaSource(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      referer: referer ?? this.referer,
      userAgent: userAgent ?? this.userAgent,
      headers: headers ?? this.headers,
      resumePosition: resumePosition ?? this.resumePosition,
      duration: duration ?? this.duration,
    );
  }

  @override
  Future<bool> isAccessible() async {
    // For now, assume accessible - could implement HEAD request in future
    return url.isNotEmpty && (url.startsWith('http://') || url.startsWith('https://'));
  }
}

/// Media Source Factory
/// 
/// Creates appropriate MediaSource instances from various inputs.
/// Centralizes source creation logic for consistency.
class MediaSourceFactory {
  /// Create from a local file path
  static LocalFileMediaSource fromFile(String filePath, {
    int? mediaItemId,
    Duration? resumePosition,
    Duration? duration,
  }) {
    final fileName = filePath.split(Platform.pathSeparator).last;
    final title = fileName.contains('.')
        ? fileName.substring(0, fileName.lastIndexOf('.'))
        : fileName;

    return LocalFileMediaSource(
      id: mediaItemId?.toString() ?? filePath,
      title: title,
      filePath: filePath,
      mediaItemId: mediaItemId,
      resumePosition: resumePosition,
      duration: duration,
    );
  }

  /// Create from a network URL
  /// 
  /// Foundation for yt-dlp integration in V2.0
  static NetworkMediaSource fromUrl(String url, {
    String? title,
    String? referer,
    String? userAgent,
    Map<String, String>? headers,
  }) {
    return NetworkMediaSource(
      id: url.hashCode.toString(),
      title: title ?? 'Network Stream',
      url: url,
      referer: referer,
      userAgent: userAgent,
      headers: headers,
    );
  }

  /// Create from a database MediaItem
  static MediaSource fromMediaItem(dynamic mediaItem) {
    return LocalFileMediaSource.fromMediaItem(mediaItem);
  }
}
