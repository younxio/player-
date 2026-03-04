/// =============================================================================
/// ENHANCED DATABASE SERVICE - V1.0 FOUNDATION EXTENSION
/// =============================================================================
///
/// Extended database service with V2.0/V3.0/V4.0 foundation tables:
/// - Technical metadata (FFprobe)
/// - Playlists and playlist items
/// - Playback events (heartbeat buffer)
/// - Playback history (analytics)
///
/// Includes FFprobe integration for metadata extraction during scan.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/media_item.dart';
import '../models/media/technical_metadata.dart';
import '../models/playback_history.dart';
import '../models/playlist.dart';

/// Enhanced database service with foundation tables for future versions
/// 
/// Extends the base schema with:
/// - technical_metadata: FFprobe-extracted codec/resolution/bitrate data
/// - playlists: User-created and system playlists
/// - playlist_items: Playlist membership with ordering
/// - playback_events: Real-time event buffer (heartbeat, start, stop, etc.)
/// - playback_history: Aggregated session summaries for analytics
class EnhancedDatabaseService {
  // Singleton instance
  static final EnhancedDatabaseService _instance = EnhancedDatabaseService._internal();
  factory EnhancedDatabaseService() => _instance;
  EnhancedDatabaseService._internal();

  // Database instance (lazy-loaded)
  Database? _database;

  // Database configuration constants
  static const String _databaseName = 'media_library_v2.db';
  static const int _databaseVersion = 2;

  // Table names
  static const String tableMediaItems = 'media_items';
  static const String tableTechnicalMetadata = 'technical_metadata';
  static const String tablePlaylists = 'playlists';
  static const String tablePlaylistItems = 'playlist_items';
  static const String tablePlaybackEvents = 'playback_events';
  static const String tablePlaybackHistory = 'playback_history';

  /// Supported media file extensions for indexing
  static const List<String> supportedExtensions = [
    // Video formats
    '.mp4', '.mkv', '.avi', '.mov', '.wmv', '.flv', '.webm', '.m4v', '.ts', '.mpeg', '.mpg',
    // Audio formats
    '.mp3', '.aac', '.wav', '.flac', '.m4a', '.ogg', '.wma', '.opus',
  ];

  /// Get database instance (initializes on first call)
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Initialize the SQLite database
  Future<Database> _initDatabase() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final documentsDir = await getApplicationDocumentsDirectory();
    final dbPath = path.join(documentsDir.path, _databaseName);

    return await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  /// Database creation callback - creates all foundation tables
  Future<void> _onCreate(Database db, int version) async {
    // Core media items table (V1.0)
    await db.execute('''
      CREATE TABLE $tableMediaItems (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        file_path TEXT NOT NULL UNIQUE,
        duration_ms INTEGER,
        last_position_ms INTEGER DEFAULT 0,
        media_type TEXT NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_file_path ON $tableMediaItems(file_path)
    ''');

    await db.execute('''
      CREATE INDEX idx_media_type ON $tableMediaItems(media_type)
    ''');

    // Technical metadata table (V3.0 foundation)
    await db.execute('''
      CREATE TABLE $tableTechnicalMetadata (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        media_item_id INTEGER NOT NULL,
        video_codec TEXT,
        audio_codec TEXT,
        container_format TEXT,
        width INTEGER,
        height INTEGER,
        frame_rate REAL,
        video_bitrate INTEGER,
        audio_bitrate INTEGER,
        total_bitrate INTEGER,
        duration_ms INTEGER,
        audio_track_count INTEGER,
        subtitle_track_count INTEGER,
        pixel_format TEXT,
        color_space TEXT,
        is_hdr INTEGER,
        scan_type TEXT,
        extracted_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (media_item_id) REFERENCES $tableMediaItems(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_tech_media ON $tableTechnicalMetadata(media_item_id)
    ''');

    // Playlists table (V1.5 foundation)
    await db.execute('''
      CREATE TABLE $tablePlaylists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        is_system_watch_later INTEGER DEFAULT 0,
        is_system_favorites INTEGER DEFAULT 0,
        sort_order TEXT DEFAULT 'manual',
        icon TEXT
      )
    ''');

    // Playlist items junction table (V1.5 foundation)
    await db.execute('''
      CREATE TABLE $tablePlaylistItems (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlist_id INTEGER NOT NULL,
        media_item_id INTEGER NOT NULL,
        position INTEGER NOT NULL,
        added_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (playlist_id) REFERENCES $tablePlaylists(id) ON DELETE CASCADE,
        FOREIGN KEY (media_item_id) REFERENCES $tableMediaItems(id) ON DELETE CASCADE,
        UNIQUE(playlist_id, media_item_id)
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_playlist_items ON $tablePlaylistItems(playlist_id, position)
    ''');

    // Playback events table (V4.0 foundation - event buffer)
    await db.execute('''
      CREATE TABLE $tablePlaybackEvents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        media_item_id INTEGER NOT NULL,
        event_type TEXT NOT NULL,
        position_ms INTEGER NOT NULL,
        timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        metadata TEXT,
        FOREIGN KEY (media_item_id) REFERENCES $tableMediaItems(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_events_media ON $tablePlaybackEvents(media_item_id, timestamp)
    ''');

    await db.execute('''
      CREATE INDEX idx_events_type ON $tablePlaybackEvents(event_type)
    ''');

    // Playback history table (V4.0 foundation - aggregated sessions)
    await db.execute('''
      CREATE TABLE $tablePlaybackHistory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        media_item_id INTEGER NOT NULL,
        start_time TIMESTAMP NOT NULL,
        end_time TIMESTAMP NOT NULL,
        start_position_ms INTEGER NOT NULL,
        end_position_ms INTEGER NOT NULL,
        media_duration_ms INTEGER,
        was_completed INTEGER DEFAULT 0,
        watch_time_ms INTEGER NOT NULL,
        pause_count INTEGER DEFAULT 0,
        seek_count INTEGER DEFAULT 0,
        heartbeat_count INTEGER DEFAULT 0,
        completion_percentage REAL DEFAULT 0.0,
        FOREIGN KEY (media_item_id) REFERENCES $tableMediaItems(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_history_media ON $tablePlaybackHistory(media_item_id, start_time)
    ''');

    // Create system playlists
    await _createSystemPlaylists(db);
  }

  /// Create system playlists (Watch Later, Favorites)
  Future<void> _createSystemPlaylists(Database db) async {
    final watchLater = Playlist.watchLater();
    final favorites = Playlist.favorites();

    await db.insert(tablePlaylists, watchLater.toMap());
    await db.insert(tablePlaylists, favorites.toMap());
  }

  /// Database upgrade callback
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Handle future schema migrations
    if (oldVersion < 2) {
      // Migration to version 2 would go here
    }
  }

  // ============================================================================
  // MEDIA ITEMS
  // ============================================================================

  /// Insert or update a media item
  Future<int> upsertMediaItem(MediaItem item) async {
    final db = await database;
    final map = item.toMap();
    map.remove('id');

    return await db.insert(
      tableMediaItems,
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get all media items
  Future<List<MediaItem>> getAllMediaItems() async {
    final db = await database;
    final maps = await db.query(tableMediaItems, orderBy: 'title ASC');
    return maps.map((map) => MediaItem.fromMap(map)).toList();
  }

  /// Get media item by ID
  Future<MediaItem?> getMediaItemById(int id) async {
    final db = await database;
    final maps = await db.query(
      tableMediaItems,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return MediaItem.fromMap(maps.first);
  }

  /// Update playback position
  Future<void> updatePlaybackPosition(int id, int positionMs) async {
    final db = await database;
    await db.update(
      tableMediaItems,
      {'last_position_ms': positionMs, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ============================================================================
  // TECHNICAL METADATA (FFPROBE)
  // ============================================================================

  /// Store technical metadata for a media item
  Future<void> storeTechnicalMetadata(int mediaItemId, TechnicalMetadata metadata) async {
    final db = await database;
    final map = metadata.toMap();
    map['media_item_id'] = mediaItemId;

    await db.insert(
      tableTechnicalMetadata,
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get technical metadata for a media item
  Future<TechnicalMetadata?> getTechnicalMetadata(int mediaItemId) async {
    final db = await database;
    final maps = await db.query(
      tableTechnicalMetadata,
      where: 'media_item_id = ?',
      whereArgs: [mediaItemId],
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return TechnicalMetadata.fromMap(maps.first);
  }

  /// Run FFprobe and extract metadata (requires ffprobe in PATH)
  Future<TechnicalMetadata?> extractMetadataWithFFprobe(String filePath) async {
    try {
      // Run ffprobe command
      final result = await Process.run(
        'ffprobe',
        [
          '-v', 'quiet',
          '-print_format', 'json',
          '-show_streams',
          '-show_format',
          filePath,
        ],
        runInShell: true,
      );

      if (result.exitCode != 0) {
        print('FFprobe failed: ${result.stderr}');
        return null;
      }

      // Parse JSON output
      final output = result.stdout as String;
      final data = jsonDecode(output) as Map<String, dynamic>;

      return TechnicalMetadata.fromFFprobe(data);
    } catch (e) {
      print('FFprobe extraction failed: $e');
      return null;
    }
  }

  // ============================================================================
  // PLAYLISTS
  // ============================================================================

  /// Create a new playlist
  Future<int> createPlaylist(Playlist playlist) async {
    final db = await database;
    return await db.insert(tablePlaylists, playlist.toMap());
  }

  /// Get all playlists
  Future<List<Playlist>> getAllPlaylists() async {
    final db = await database;
    final maps = await db.query(tablePlaylists, orderBy: 'name ASC');
    return maps.map((map) => Playlist.fromMap(map)).toList();
  }

  /// Get playlist with items
  Future<PlaylistWithItems?> getPlaylistWithItems(int playlistId) async {
    final db = await database;

    // Get playlist
    final playlistMaps = await db.query(
      tablePlaylists,
      where: 'id = ?',
      whereArgs: [playlistId],
      limit: 1,
    );
    if (playlistMaps.isEmpty) return null;

    final playlist = Playlist.fromMap(playlistMaps.first);

    // Get items with media details
    final itemMaps = await db.rawQuery('''
      SELECT 
        pi.id,
        pi.position,
        pi.media_item_id,
        pi.added_at,
        mi.title,
        mi.file_path,
        mi.duration_ms,
        mi.media_type
      FROM $tablePlaylistItems pi
      JOIN $tableMediaItems mi ON pi.media_item_id = mi.id
      WHERE pi.playlist_id = ?
      ORDER BY pi.position ASC
    ''', [playlistId]);

    final items = itemMaps.map((map) => PlaylistItemWithMedia.fromMap(map)).toList();

    return PlaylistWithItems(playlist: playlist, items: items);
  }

  /// Add item to playlist
  Future<void> addToPlaylist(int playlistId, int mediaItemId) async {
    final db = await database;

    // Get current max position
    final result = await db.rawQuery(
      'SELECT MAX(position) as max_pos FROM $tablePlaylistItems WHERE playlist_id = ?',
      [playlistId],
    );
    final maxPos = (result.first['max_pos'] as int?) ?? -1;

    await db.insert(tablePlaylistItems, {
      'playlist_id': playlistId,
      'media_item_id': mediaItemId,
      'position': maxPos + 1,
      'added_at': DateTime.now().toIso8601String(),
    });
  }

  /// Update playlist item positions (for drag-and-drop reordering)
  Future<void> updatePlaylistItemOrder(int playlistId, List<int> itemIdsInOrder) async {
    final db = await database;

    await db.transaction((txn) async {
      final batch = txn.batch();

      for (int i = 0; i < itemIdsInOrder.length; i++) {
        batch.update(
          tablePlaylistItems,
          {'position': i},
          where: 'id = ? AND playlist_id = ?',
          whereArgs: [itemIdsInOrder[i], playlistId],
        );
      }

      await batch.commit(noResult: true);
    });
  }

  // ============================================================================
  // PLAYBACK EVENTS (HEARTBEAT BUFFER)
  // ============================================================================

  /// Log a playback event
  Future<void> logPlaybackEvent(PlaybackEvent event) async {
    final db = await database;
    await db.insert(tablePlaybackEvents, event.toMap());
  }

  /// Get events for a media item (for session reconstruction)
  Future<List<PlaybackEvent>> getPlaybackEvents(int mediaItemId, {
    DateTime? since,
    int limit = 1000,
  }) async {
    final db = await database;

    String whereClause = 'media_item_id = ?';
    List<dynamic> whereArgs = [mediaItemId];

    if (since != null) {
      whereClause += ' AND timestamp > ?';
      whereArgs.add(since.toIso8601String());
    }

    final maps = await db.query(
      tablePlaybackEvents,
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp ASC',
      limit: limit,
    );

    return maps.map((map) => PlaybackEvent.fromMap(map)).toList();
  }

  /// Clear old events (keep last 30 days)
  Future<int> clearOldEvents() async {
    final db = await database;
    final cutoff = DateTime.now().subtract(const Duration(days: 30));

    return await db.delete(
      tablePlaybackEvents,
      where: 'timestamp < ?',
      whereArgs: [cutoff.toIso8601String()],
    );
  }

  // ============================================================================
  // PLAYBACK HISTORY (ANALYTICS)
  // ============================================================================

  /// Save playback history record
  Future<void> savePlaybackHistory(PlaybackHistory history) async {
    final db = await database;
    await db.insert(tablePlaybackHistory, history.toMap());
  }

  /// Get watch statistics for a media item
  Future<WatchStatistics?> getWatchStatistics(int mediaItemId) async {
    final db = await database;

    final result = await db.rawQuery('''
      SELECT 
        COUNT(*) as total_sessions,
        SUM(watch_time_ms) as total_watch_time,
        SUM(CASE WHEN was_completed = 1 THEN 1 ELSE 0 END) as completion_count,
        AVG(completion_percentage) as avg_completion,
        MAX(end_time) as last_watched,
        MIN(start_time) as first_watched
      FROM $tablePlaybackHistory
      WHERE media_item_id = ?
    ''', [mediaItemId]);

    if (result.isEmpty || result.first['total_sessions'] == 0) {
      return null;
    }

    final row = result.first;
    final totalSessions = row['total_sessions'] as int;
    final avgCompletion = row['avg_completion'] as double? ?? 0.0;

    return WatchStatistics(
      mediaItemId: mediaItemId,
      totalSessions: totalSessions,
      totalWatchTime: Duration(milliseconds: row['total_watch_time'] as int? ?? 0),
      completionCount: row['completion_count'] as int? ?? 0,
      averageCompletion: avgCompletion,
      lastWatched: row['last_watched'] != null
          ? DateTime.parse(row['last_watched'] as String)
          : null,
      firstWatched: row['first_watched'] != null
          ? DateTime.parse(row['first_watched'] as String)
          : null,
      isFavorite: totalSessions > 2 || avgCompletion > 0.8,
    );
  }

  /// Get most watched media items
  Future<List<Map<String, dynamic>>> getMostWatched({int limit = 10}) async {
    final db = await database;

    return await db.rawQuery('''
      SELECT 
        ph.media_item_id,
        mi.title,
        mi.file_path,
        COUNT(*) as session_count,
        SUM(ph.watch_time_ms) as total_watch_time,
        AVG(ph.completion_percentage) as avg_completion
      FROM $tablePlaybackHistory ph
      JOIN $tableMediaItems mi ON ph.media_item_id = mi.id
      GROUP BY ph.media_item_id
      ORDER BY total_watch_time DESC
      LIMIT ?
    ''', [limit]);
  }

  // ============================================================================
  // DIRECTORY SCANNING
  // ============================================================================

  /// Scan directory and index files with optional FFprobe
  Future<int> scanDirectory(
    String directoryPath, {
    bool recursive = true,
    bool extractMetadata = false,
  }) async {
    final directory = Directory(directoryPath);

    if (!await directory.exists()) {
      throw ArgumentError('Directory does not exist: $directoryPath');
    }

    final List<FileSystemEntity> files = [];

    await for (final entity in directory.list(recursive: recursive, followLinks: false)) {
      if (entity is File) {
        final ext = path.extension(entity.path).toLowerCase();
        if (supportedExtensions.contains(ext)) {
          files.add(entity);
        }
      }
    }

    const batchSize = 50;
    int indexedCount = 0;

    for (int i = 0; i < files.length; i += batchSize) {
      final batch = files.skip(i).take(batchSize);

      for (final file in batch) {
        try {
          final item = await MediaItem.fromFile(file.path);
          final id = await upsertMediaItem(item);

          if (extractMetadata && id > 0) {
            final metadata = await extractMetadataWithFFprobe(file.path);
            if (metadata != null) {
              await storeTechnicalMetadata(id, metadata);
            }
          }

          indexedCount++;
        } catch (e) {
          print('Failed to process: ${file.path}, error: $e');
        }
      }
    }

    return indexedCount;
  }

  /// Close database connection
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
