/// =============================================================================
/// TECHNICAL METADATA - FFPROBE INTEGRATION
/// =============================================================================
///
/// Stores technical media metadata extracted via FFprobe during scanning.
/// Essential for V3.0 Video Compressor/Trimmer features.
///
/// Captures: Codecs, Resolution, Bitrate, Frame Rate, Audio Tracks

/// Technical metadata for a media file
/// 
/// Extracted during initial scan using FFprobe (bundled with media_kit).
/// Used for:
/// - V2.0: Displaying quality badges in library
/// - V3.0: Compression estimates, transcoding decisions
/// - V4.0: AI-powered quality recommendations
class TechnicalMetadata {
  /// Video codec (e.g., "h264", "av1", "hevc", "vp9")
  final String? videoCodec;
  
  /// Audio codec (e.g., "aac", "opus", "mp3", "flac")
  final String? audioCodec;
  
  /// Container format (e.g., "mp4", "mkv", "webm", "mov")
  final String? containerFormat;
  
  /// Video width in pixels
  final int? width;
  
  /// Video height in pixels
  final int? height;
  
  /// Frame rate (fps)
  final double? frameRate;
  
  /// Video bitrate in bits per second
  final int? videoBitrate;
  
  /// Audio bitrate in bits per second
  final int? audioBitrate;
  
  /// Total bitrate (video + audio)
  final int? totalBitrate;
  
  /// Duration in milliseconds (from ffprobe, more accurate than container)
  final int? durationMs;
  
  /// Number of audio tracks
  final int? audioTrackCount;
  
  /// Number of subtitle tracks
  final int? subtitleTrackCount;
  
  /// Pixel format (e.g., "yuv420p", "yuv444p")
  final String? pixelFormat;
  
  /// Color space (e.g., "bt709", "bt2020")
  final String? colorSpace;
  
  /// Whether video has HDR
  final bool? isHdr;
  
  /// Scan type ("progressive" or "interlaced")
  final String? scanType;

  const TechnicalMetadata({
    this.videoCodec,
    this.audioCodec,
    this.containerFormat,
    this.width,
    this.height,
    this.frameRate,
    this.videoBitrate,
    this.audioBitrate,
    this.totalBitrate,
    this.durationMs,
    this.audioTrackCount,
    this.subtitleTrackCount,
    this.pixelFormat,
    this.colorSpace,
    this.isHdr,
    this.scanType,
  });

  /// Create from FFprobe JSON output
  /// 
  /// Parses the ffprobe -v quiet -print_format json -show_streams output
  factory TechnicalMetadata.fromFFprobe(Map<String, dynamic> ffprobeData) {
    final format = ffprobeData['format'] as Map<String, dynamic>?;
    final streams = ffprobeData['streams'] as List<dynamic>?;

    String? videoCodec;
    String? audioCodec;
    int? width;
    int? height;
    double? frameRate;
    int? videoBitrate;
    int? audioBitrate;
    int? audioTrackCount = 0;
    int? subtitleTrackCount = 0;
    String? pixelFormat;
    String? colorSpace;
    bool? isHdr;
    String? scanType;

    if (streams != null) {
      for (final stream in streams) {
        final streamMap = stream as Map<String, dynamic>;
        final codecType = streamMap['codec_type'] as String?;

        if (codecType == 'video') {
          videoCodec = streamMap['codec_name'] as String?;
          width = int.tryParse(streamMap['width']?.toString() ?? '');
          height = int.tryParse(streamMap['height']?.toString() ?? '');
          pixelFormat = streamMap['pix_fmt'] as String?;
          colorSpace = streamMap['color_space'] as String? ?? streamMap['color_transfer'] as String?;
          
          // Parse frame rate
          final fpsString = streamMap['r_frame_rate'] as String?;
          if (fpsString != null && fpsString.contains('/')) {
            final parts = fpsString.split('/');
            if (parts.length == 2) {
              final num = double.tryParse(parts[0]);
              final den = double.tryParse(parts[1]);
              if (num != null && den != null && den != 0) {
                frameRate = num / den;
              }
            }
          }

          // Check for interlaced
          final fieldOrder = streamMap['field_order'] as String?;
          scanType = (fieldOrder != null && fieldOrder != 'progressive')
              ? 'interlaced'
              : 'progressive';

          // Check HDR
          isHdr = colorSpace?.toLowerCase().contains('2020') ?? false;
        } else if (codecType == 'audio') {
          audioTrackCount = (audioTrackCount ?? 0) + 1;
          if (audioCodec == null) {
            audioCodec = streamMap['codec_name'] as String?;
            audioBitrate = int.tryParse(streamMap['bit_rate']?.toString() ?? '');
          }
        } else if (codecType == 'subtitle') {
          subtitleTrackCount = (subtitleTrackCount ?? 0) + 1;
        }
      }
    }

    // Parse format-level data
    final formatName = format?['format_name'] as String?;
    final durationSeconds = double.tryParse(format?['duration']?.toString() ?? '');
    final bitRate = int.tryParse(format?['bit_rate']?.toString() ?? '');

    return TechnicalMetadata(
      videoCodec: videoCodec,
      audioCodec: audioCodec,
      containerFormat: formatName?.split(',').first,
      width: width,
      height: height,
      frameRate: frameRate,
      videoBitrate: videoBitrate,
      audioBitrate: audioBitrate,
      totalBitrate: bitRate,
      durationMs: durationSeconds != null ? (durationSeconds * 1000).round() : null,
      audioTrackCount: audioTrackCount,
      subtitleTrackCount: subtitleTrackCount,
      pixelFormat: pixelFormat,
      colorSpace: colorSpace,
      isHdr: isHdr,
      scanType: scanType,
    );
  }

  /// Create from database map
  factory TechnicalMetadata.fromMap(Map<String, dynamic> map) {
    return TechnicalMetadata(
      videoCodec: map['video_codec'] as String?,
      audioCodec: map['audio_codec'] as String?,
      containerFormat: map['container_format'] as String?,
      width: map['width'] as int?,
      height: map['height'] as int?,
      frameRate: map['frame_rate'] as double?,
      videoBitrate: map['video_bitrate'] as int?,
      audioBitrate: map['audio_bitrate'] as int?,
      totalBitrate: map['total_bitrate'] as int?,
      durationMs: map['duration_ms'] as int?,
      audioTrackCount: map['audio_track_count'] as int?,
      subtitleTrackCount: map['subtitle_track_count'] as int?,
      pixelFormat: map['pixel_format'] as String?,
      colorSpace: map['color_space'] as String?,
      isHdr: map['is_hdr'] as bool?,
      scanType: map['scan_type'] as String?,
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (videoCodec != null) 'video_codec': videoCodec,
      if (audioCodec != null) 'audio_codec': audioCodec,
      if (containerFormat != null) 'container_format': containerFormat,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (frameRate != null) 'frame_rate': frameRate,
      if (videoBitrate != null) 'video_bitrate': videoBitrate,
      if (audioBitrate != null) 'audio_bitrate': audioBitrate,
      if (totalBitrate != null) 'total_bitrate': totalBitrate,
      if (durationMs != null) 'duration_ms': durationMs,
      if (audioTrackCount != null) 'audio_track_count': audioTrackCount,
      if (subtitleTrackCount != null) 'subtitle_track_count': subtitleTrackCount,
      if (pixelFormat != null) 'pixel_format': pixelFormat,
      if (colorSpace != null) 'color_space': colorSpace,
      if (isHdr != null) 'is_hdr': isHdr,
      if (scanType != null) 'scan_type': scanType,
    };
  }

  /// Get resolution string (e.g., "1920x1080", "4K")
  String? get resolution {
    if (width == null || height == null) return null;
    return '${width}x$height';
  }

  /// Get display resolution name (e.g., "1080p", "4K", "720p")
  String? get resolutionName {
    if (height == null) return null;
    if (height! >= 2160) return '4K';
    if (height! >= 1440) return '1440p';
    if (height! >= 1080) return '1080p';
    if (height! >= 720) return '720p';
    if (height! >= 480) return '480p';
    return '${height}p';
  }

  /// Get formatted bitrate (e.g., "5.2 Mbps", "192 kbps")
  String? get formattedBitrate {
    final bitrate = totalBitrate;
    if (bitrate == null) return null;
    
    if (bitrate >= 1000000) {
      return '${(bitrate / 1000000).toStringAsFixed(1)} Mbps';
    } else if (bitrate >= 1000) {
      return '${(bitrate / 1000).toStringAsFixed(0)} kbps';
    }
    return '$bitrate bps';
  }

  /// Get formatted frame rate
  String? get formattedFrameRate {
    if (frameRate == null) return null;
    return '${frameRate!.toStringAsFixed(2)} fps';
  }

  /// Check if this is HD content (720p or higher)
  bool get isHd => height != null && height! >= 720;

  /// Check if this is 4K content
  bool get is4K => height != null && height! >= 2160;

  /// Get quality badge text for UI
  String? get qualityBadge {
    if (is4K) return '4K';
    if (isHd) return 'HD';
    return resolutionName;
  }

  @override
  String toString() {
    return 'TechnicalMetadata(resolution: $resolution, codecs: $videoCodec/$audioCodec, bitrate: $formattedBitrate)';
  }
}
