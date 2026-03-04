/// =============================================================================
/// DATABASE SERVICE - SQLITE INDEXING LAYER
/// =============================================================================
///
/// Manages local SQLite database for media library indexing and resume
/// playback position persistence. Uses sqflite for mobile and
/// sqflite_common_ffi for desktop platforms (Windows, Linux, macOS).
///
/// Schema:
/// - media_items: id, title, file_path, duration_ms, last_position_ms, media_type
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/media_item.dart';

/// Database service singleton for media library operations
/// 
/// Responsibilities:
/// - Initialize SQLite database with proper schema
/// - CRUD operations for media_items table
/// - Directory scanning and file indexing
/// - Resume position persistence
class DatabaseService {
  // Singleton instance
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  // Database instance (lazy-loaded)
  Database? _database;

  // Database configuration constants
  static const String _databaseName = 'media_library.db';
  static const int _databaseVersion = 1;

  // Table and column names
  static const String tableMediaItems = 'media_items';
  static const String colId = 'id';
  static const String colTitle = 'title';
  static const String colFilePath = 'file_path';
  static const String colDurationMs = 'duration_ms';
  static const String colLastPositionMs = 'last_position_ms';
  static const String colMediaType = 'media_type';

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
  /// 
  /// Configures FFI for desktop platforms and creates the database
  /// with the media_items table schema.
  Future<Database> _initDatabase() async {
    // Initialize FFI for desktop platforms (Windows, Linux, macOS)
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    // Get application documents directory for database storage
    final documentsDir = await getApplicationDocumentsDirectory();
    final dbPath = path.join(documentsDir.path, _databaseName);

    // Open database with schema creation callback
    return await databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  /// Database creation callback
  /// 
  /// Creates the media_items table with all required columns and constraints.
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableMediaItems (
        $colId INTEGER PRIMARY KEY AUTOINCREMENT,
        $colTitle TEXT NOT NULL,
        $colFilePath TEXT NOT NULL UNIQUE,
        $colDurationMs INTEGER,
        $colLastPositionMs INTEGER DEFAULT 0,
        $colMediaType TEXT NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // Create indexes for frequently queried columns
    await db.execute('''
      CREATE INDEX idx_file_path ON $tableMediaItems($colFilePath)
    ''');
    
    await db.execute('''
      CREATE INDEX idx_media_type ON $tableMediaItems($colMediaType)
    ''');
  }

  /// Database upgrade callback
  /// 
  /// Handles schema migrations between versions.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Migration logic for future schema changes
    if (oldVersion < 2) {
      // Example: Add new columns in version 2
    }
  }

  /// Insert or update a media item (UPSERT operation)
  /// 
  /// Uses INSERT OR REPLACE to handle conflicts on file_path unique constraint.
  /// This ensures that scanning the same directory doesn't create duplicates.
  Future<int> upsertMediaItem(MediaItem item) async {
    final db = await database;
    
    final map = item.toMap();
    // Remove ID for insert operations to allow auto-increment
    map.remove(colId);
    
    return await db.insert(
      tableMediaItems,
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Insert multiple media items in a transaction
  /// 
  /// More efficient than individual inserts for batch operations like
  /// directory scanning.
  Future<void> upsertMediaItems(List<MediaItem> items) async {
    final db = await database;
    
    await db.transaction((txn) async {
      final batch = txn.batch();
      
      for (final item in items) {
        final map = item.toMap();
        map.remove(colId);
        
        batch.insert(
          tableMediaItems,
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      
      await batch.commit(noResult: true);
    });
  }

  /// Retrieve all media items from the library
  /// 
  /// Returns list ordered by title for consistent display.
  Future<List<MediaItem>> getAllMediaItems() async {
    final db = await database;
    
    final maps = await db.query(
      tableMediaItems,
      orderBy: '$colTitle ASC',
    );
    
    return maps.map((map) => MediaItem.fromMap(map)).toList();
  }

  /// Retrieve media items filtered by type
  /// 
  /// Useful for showing separate video and audio libraries.
  Future<List<MediaItem>> getMediaItemsByType(MediaType type) async {
    final db = await database;
    
    final maps = await db.query(
      tableMediaItems,
      where: '$colMediaType = ?',
      whereArgs: [type.name],
      orderBy: '$colTitle ASC',
    );
    
    return maps.map((map) => MediaItem.fromMap(map)).toList();
  }

  /// Get a single media item by ID
  /// 
  /// Used when loading specific item for playback with resume position.
  Future<MediaItem?> getMediaItemById(int id) async {
    final db = await database;
    
    final maps = await db.query(
      tableMediaItems,
      where: '$colId = ?',
      whereArgs: [id],
      limit: 1,
    );
    
    if (maps.isEmpty) return null;
    return MediaItem.fromMap(maps.first);
  }

  /// Get media item by file path
  /// 
  /// Used to check if a file is already indexed.
  Future<MediaItem?> getMediaItemByPath(String filePath) async {
    final db = await database;
    
    final maps = await db.query(
      tableMediaItems,
      where: '$colFilePath = ?',
      whereArgs: [filePath],
      limit: 1,
    );
    
    if (maps.isEmpty) return null;
    return MediaItem.fromMap(maps.first);
  }

  /// Update playback position for resume functionality
  /// 
  /// Called periodically during playback to persist current position.
  Future<void> updatePlaybackPosition(int id, int positionMs) async {
    final db = await database;
    
    await db.update(
      tableMediaItems,
      {
        colLastPositionMs: positionMs,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: '$colId = ?',
      whereArgs: [id],
    );
  }

  /// Update media duration when discovered during playback
  /// 
  /// Initial scan may not have duration, so it's updated during playback.
  Future<void> updateDuration(int id, int durationMs) async {
    final db = await database;
    
    await db.update(
      tableMediaItems,
      {
        colDurationMs: durationMs,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: '$colId = ?',
      whereArgs: [id],
    );
  }

  /// Delete a media item from the library
  /// 
  /// Note: This only removes the database entry, not the actual file.
  Future<void> deleteMediaItem(int id) async {
    final db = await database;
    
    await db.delete(
      tableMediaItems,
      where: '$colId = ?',
      whereArgs: [id],
    );
  }

  /// Clear all media items from the library
  /// 
  /// Use with caution - removes entire library index.
  Future<void> clearLibrary() async {
    final db = await database;
    await db.delete(tableMediaItems);
  }

  /// Scan a directory and index all supported media files
  /// 
  /// Recursively traverses the directory tree and creates MediaItem
  /// entries for all supported file types. Uses batch insert for efficiency.
  /// 
  /// Parameters:
  /// - directoryPath: Root directory to scan
  /// - recursive: Whether to scan subdirectories (default: true)
  /// 
  /// Returns: Number of files indexed
  Future<int> scanDirectory(String directoryPath, {bool recursive = true}) async {
    final directory = Directory(directoryPath);
    
    if (!await directory.exists()) {
      throw ArgumentError('Directory does not exist: $directoryPath');
    }

    final List<FileSystemEntity> files = [];

    // Collect all files first
    await for (final entity in directory.list(recursive: recursive, followLinks: false)) {
      if (entity is File) {
        final extension = path.extension(entity.path).toLowerCase();
        if (supportedExtensions.contains(extension)) {
          files.add(entity);
        }
      }
    }

    // Process files in batches to avoid memory issues with large libraries
    const batchSize = 100;
    int indexedCount = 0;

    for (int i = 0; i < files.length; i += batchSize) {
      final batch = files.skip(i).take(batchSize);
      final batchItems = <MediaItem>[];

      for (final file in batch) {
        try {
          final item = await MediaItem.fromFile(file.path);
          batchItems.add(item);
        } catch (e) {
          // Skip files that can't be processed
          print('Failed to process file: ${file.path}, error: $e');
        }
      }

      if (batchItems.isNotEmpty) {
        await upsertMediaItems(batchItems);
        indexedCount += batchItems.length;
      }
    }

    return indexedCount;
  }

  /// Search media items by title
  /// 
  /// Case-insensitive substring search on title column.
  Future<List<MediaItem>> searchMediaItems(String query) async {
    final db = await database;
    
    final maps = await db.query(
      tableMediaItems,
      where: '$colTitle LIKE ?',
      whereArgs: ['%$query%'],
      orderBy: '$colTitle ASC',
    );
    
    return maps.map((map) => MediaItem.fromMap(map)).toList();
  }

  /// Get library statistics
  ///
  /// Returns count of video and audio items, total duration.
  Future<Map<String, dynamic>> getLibraryStats() async {
    final db = await database;
    
    final totalResult = await db.rawQuery('SELECT COUNT(*) as count FROM $tableMediaItems');
    final totalCount = (totalResult.first['count'] as int?) ?? 0;

    final videoResult = await db.rawQuery(
      "SELECT COUNT(*) as count FROM $tableMediaItems WHERE $colMediaType = 'video'",
    );
    final videoCount = (videoResult.first['count'] as int?) ?? 0;

    final audioResult = await db.rawQuery(
      "SELECT COUNT(*) as count FROM $tableMediaItems WHERE $colMediaType = 'audio'",
    );
    final audioCount = (audioResult.first['count'] as int?) ?? 0;

    final durationResult = await db.rawQuery(
      'SELECT SUM($colDurationMs) as total_duration FROM $tableMediaItems',
    );
    final totalDurationMs = durationResult.first['total_duration'] as int? ?? 0;

    return {
      'totalItems': totalCount,
      'videoItems': videoCount,
      'audioItems': audioCount,
      'totalDurationMs': totalDurationMs,
    };
  }

  /// Close database connection
  /// 
  /// Should be called on app shutdown to ensure proper cleanup.
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
