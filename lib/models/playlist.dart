/// =============================================================================
/// PLAYLIST MODELS - PLAYLIST FOUNDATION
/// =============================================================================
///
/// Data models for playlist functionality.
/// Foundation for V1.5 drag-and-drop playlist sorting.
///
/// Tables: playlists, playlist_items

/// Playlist entity
/// 
/// A collection of media items in a specific order.
class Playlist {
  /// Database ID
  final int? id;
  
  /// Playlist name
  final String name;
  
  /// Optional description
  final String? description;
  
  /// When the playlist was created
  final DateTime createdAt;
  
  /// When the playlist was last modified
  final DateTime updatedAt;
  
  /// Whether this is the "Watch Later" system playlist
  final bool isSystemWatchLater;
  
  /// Whether this is the "Favorites" system playlist
  final bool isSystemFavorites;
  
  /// Sort order preference
  final PlaylistSortOrder sortOrder;
  
  /// Icon/emoji for the playlist
  final String? icon;

  const Playlist({
    this.id,
    required this.name,
    this.description,
    required this.createdAt,
    required this.updatedAt,
    this.isSystemWatchLater = false,
    this.isSystemFavorites = false,
    this.sortOrder = PlaylistSortOrder.manual,
    this.icon,
  });

  /// Create from database map
  factory Playlist.fromMap(Map<String, dynamic> map) {
    return Playlist(
      id: map['id'] as int?,
      name: map['name'] as String,
      description: map['description'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      isSystemWatchLater: (map['is_system_watch_later'] as int? ?? 0) == 1,
      isSystemFavorites: (map['is_system_favorites'] as int? ?? 0) == 1,
      sortOrder: PlaylistSortOrder.values.byName(
        map['sort_order'] as String? ?? 'manual',
      ),
      icon: map['icon'] as String?,
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      if (description != null) 'description': description,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'is_system_watch_later': isSystemWatchLater ? 1 : 0,
      'is_system_favorites': isSystemFavorites ? 1 : 0,
      'sort_order': sortOrder.name,
      if (icon != null) 'icon': icon,
    };
  }

  /// Create a copy with modifications
  Playlist copyWith({
    int? id,
    String? name,
    String? description,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSystemWatchLater,
    bool? isSystemFavorites,
    PlaylistSortOrder? sortOrder,
    String? icon,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSystemWatchLater: isSystemWatchLater ?? this.isSystemWatchLater,
      isSystemFavorites: isSystemFavorites ?? this.isSystemFavorites,
      sortOrder: sortOrder ?? this.sortOrder,
      icon: icon ?? this.icon,
    );
  }

  /// Factory for creating the "Watch Later" system playlist
  static Playlist watchLater() {
    return Playlist(
      name: 'Watch Later',
      description: 'Videos to watch later',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isSystemWatchLater: true,
      icon: '⏰',
    );
  }

  /// Factory for creating the "Favorites" system playlist
  static Playlist favorites() {
    return Playlist(
      name: 'Favorites',
      description: 'Your favorite media',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isSystemFavorites: true,
      icon: '⭐',
    );
  }

  @override
  String toString() => 'Playlist(id: $id, name: $name, items: ...)'; // Note: item count requires separate query
}

/// Playlist sort order options
enum PlaylistSortOrder {
  /// Manual/user-defined order
  manual,
  
  /// Sort by title (A-Z)
  titleAsc,
  
  /// Sort by title (Z-A)
  titleDesc,
  
  /// Sort by date added (newest first)
  dateAddedDesc,
  
  /// Sort by date added (oldest first)
  dateAddedAsc,
  
  /// Sort by duration (shortest first)
  durationAsc,
  
  /// Sort by duration (longest first)
  durationDesc,
}

/// Playlist item (junction table entity)
/// 
/// Links a media item to a playlist with position information.
class PlaylistItem {
  /// Database ID
  final int? id;
  
  /// Parent playlist ID
  final int playlistId;
  
  /// Media item ID
  final int mediaItemId;
  
  /// Position in the playlist (0-based, for manual ordering)
  final int position;
  
  /// When the item was added to the playlist
  final DateTime addedAt;

  const PlaylistItem({
    this.id,
    required this.playlistId,
    required this.mediaItemId,
    required this.position,
    required this.addedAt,
  });

  /// Create from database map
  factory PlaylistItem.fromMap(Map<String, dynamic> map) {
    return PlaylistItem(
      id: map['id'] as int?,
      playlistId: map['playlist_id'] as int,
      mediaItemId: map['media_item_id'] as int,
      position: map['position'] as int,
      addedAt: DateTime.parse(map['added_at'] as String),
    );
  }

  /// Convert to database map
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'playlist_id': playlistId,
      'media_item_id': mediaItemId,
      'position': position,
      'added_at': addedAt.toIso8601String(),
    };
  }

  /// Create a copy with modifications
  PlaylistItem copyWith({
    int? id,
    int? playlistId,
    int? mediaItemId,
    int? position,
    DateTime? addedAt,
  }) {
    return PlaylistItem(
      id: id ?? this.id,
      playlistId: playlistId ?? this.playlistId,
      mediaItemId: mediaItemId ?? this.mediaItemId,
      position: position ?? this.position,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  @override
  String toString() => 'PlaylistItem(playlist: $playlistId, media: $mediaItemId, pos: $position)';
}

/// Playlist with items (joined data)
/// 
/// Convenience class for fetching a playlist with all its items.
class PlaylistWithItems {
  /// The playlist
  final Playlist playlist;
  
  /// Items in the playlist (with media item data)
  final List<PlaylistItemWithMedia> items;

  const PlaylistWithItems({
    required this.playlist,
    required this.items,
  });

  /// Get total duration of all items (if known)
  Duration? get totalDuration {
    int totalMs = 0;
    bool allKnown = true;
    
    for (final item in items) {
      if (item.durationMs != null) {
        totalMs += item.durationMs!;
      } else {
        allKnown = false;
      }
    }
    
    return allKnown ? Duration(milliseconds: totalMs) : null;
  }

  /// Get item count
  int get itemCount => items.length;

  /// Get formatted total duration
  String? get formattedTotalDuration {
    final duration = totalDuration;
    if (duration == null) return null;
    
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    
    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }
    return '${minutes}m';
  }
}

/// Playlist item with media details
/// 
/// Joined data combining playlist item with media item info.
class PlaylistItemWithMedia {
  /// Playlist item ID
  final int id;
  
  /// Position in playlist
  final int position;
  
  /// Media item ID
  final int mediaItemId;
  
  /// Media title
  final String title;
  
  /// Media file path
  final String filePath;
  
  /// Media duration (if known)
  final int? durationMs;
  
  /// Media type
  final String mediaType;
  
  /// When added to playlist
  final DateTime addedAt;

  const PlaylistItemWithMedia({
    required this.id,
    required this.position,
    required this.mediaItemId,
    required this.title,
    required this.filePath,
    this.durationMs,
    required this.mediaType,
    required this.addedAt,
  });

  /// Create from joined database query
  factory PlaylistItemWithMedia.fromMap(Map<String, dynamic> map) {
    return PlaylistItemWithMedia(
      id: map['id'] as int,
      position: map['position'] as int,
      mediaItemId: map['media_item_id'] as int,
      title: map['title'] as String,
      filePath: map['file_path'] as String,
      durationMs: map['duration_ms'] as int?,
      mediaType: map['media_type'] as String,
      addedAt: DateTime.parse(map['added_at'] as String),
    );
  }

  /// Get formatted duration
  String? get formattedDuration {
    if (durationMs == null) return null;
    
    final duration = Duration(milliseconds: durationMs!);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
