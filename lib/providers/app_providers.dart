/// =============================================================================
/// APP PROVIDERS - RIVERPOD STATE MANAGEMENT
/// =============================================================================
///
/// Centralized provider definitions for the media player application.
/// Implements clean architecture with separation of concerns:
/// - Service providers (singletons)
/// - State providers (reactive)
/// - Computed providers (derived state)
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media_item.dart';
import '../services/database_service.dart';
import '../services/player_service.dart';

// ============================================================================
// SERVICE PROVIDERS
// ============================================================================

/// Database service provider
/// 
/// Singleton instance for SQLite operations.
/// Auto-disposes when no longer needed.
final databaseServiceProvider = Provider<DatabaseService>((ref) {
  final service = DatabaseService();
  
  // Clean up when provider is disposed
  ref.onDispose(() async {
    await service.close();
  });
  
  return service;
});

/// Player service provider
/// 
/// Singleton instance for media playback management.
/// Depends on database service for resume position persistence.
final playerServiceProvider = Provider<PlayerService>((ref) {
  final databaseService = ref.watch(databaseServiceProvider);
  final service = PlayerService(databaseService: databaseService);
  
  // Clean up when provider is disposed
  ref.onDispose(() async {
    await service.dispose();
  });
  
  return service;
});

// ============================================================================
// LIBRARY STATE PROVIDERS
// ============================================================================

/// Media library list provider
/// 
/// Async provider that loads all media items from the database.
/// Can be refreshed to reload the library.
final mediaLibraryProvider = FutureProvider<List<MediaItem>>((ref) async {
  final databaseService = ref.watch(databaseServiceProvider);
  return await databaseService.getAllMediaItems();
});

/// Media search query provider
/// 
/// Holds the current search text for filtering the library.
final searchQueryProvider = StateProvider<String>((ref) => '');

/// Filtered media library provider
/// 
/// Combines the full library with the search query to return filtered results.
final filteredMediaLibraryProvider = FutureProvider<List<MediaItem>>((ref) async {
  final libraryAsync = ref.watch(mediaLibraryProvider);
  final query = ref.watch(searchQueryProvider);
  
  return libraryAsync.when(
    data: (items) {
      if (query.isEmpty) return items;
      
      final lowerQuery = query.toLowerCase();
      return items.where((item) {
        return item.title.toLowerCase().contains(lowerQuery);
      }).toList();
    },
    loading: () => [],
    error: (_, __) => [],
  );
});

/// Library statistics provider
/// 
/// Provides aggregate data about the media library.
final libraryStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final databaseService = ref.watch(databaseServiceProvider);
  return await databaseService.getLibraryStats();
});

// ============================================================================
// PLAYER STATE PROVIDERS
// ============================================================================

/// Current playback state provider
/// 
/// Stream-based provider that tracks play/pause/loading/error states.
final playbackStateProvider = StreamProvider<PlaybackState>((ref) {
  final playerService = ref.watch(playerServiceProvider);
  return playerService.playbackStateStream;
});

/// Current position provider
/// 
/// Stream-based provider for playback position updates.
final positionProvider = StreamProvider<Duration>((ref) {
  final playerService = ref.watch(playerServiceProvider);
  return playerService.positionStream;
});

/// Current duration provider
/// 
/// Stream-based provider for media duration updates.
final durationProvider = StreamProvider<Duration>((ref) {
  final playerService = ref.watch(playerServiceProvider);
  return playerService.durationStream;
});

/// Current media item provider
/// 
/// Stream-based provider for the currently playing media.
final currentMediaProvider = StreamProvider<MediaItem?>((ref) {
  final playerService = ref.watch(playerServiceProvider);
  return playerService.currentMediaStream;
});

/// Is playing provider (computed from playback state)
/// 
/// Returns true if currently playing, false otherwise.
final isPlayingProvider = Provider<bool>((ref) {
  final stateAsync = ref.watch(playbackStateProvider);
  return stateAsync.when(
    data: (state) => state == PlaybackState.playing,
    loading: () => false,
    error: (_, __) => false,
  );
});

/// Current progress percentage provider
/// 
/// Computed from position and duration (0.0 to 1.0).
final progressPercentageProvider = Provider<double>((ref) {
  final positionAsync = ref.watch(positionProvider);
  final durationAsync = ref.watch(durationProvider);
  
  final position = positionAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );
  
  final duration = durationAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );
  
  if (duration.inMilliseconds == 0) return 0.0;
  return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
});

/// Formatted position string provider
/// 
/// Returns "MM:SS" or "HH:MM:SS" format.
final formattedPositionProvider = Provider<String>((ref) {
  final positionAsync = ref.watch(positionProvider);
  
  final position = positionAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );
  
  final hours = position.inHours;
  final minutes = position.inMinutes.remainder(60);
  final seconds = position.inSeconds.remainder(60);
  
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
});

/// Formatted duration string provider
/// 
/// Returns "MM:SS" or "HH:MM:SS" format.
final formattedDurationProvider = Provider<String>((ref) {
  final durationAsync = ref.watch(durationProvider);
  
  final duration = durationAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );
  
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
});

// ============================================================================
// UI STATE PROVIDERS
// ============================================================================

/// Selected directory path provider
/// 
/// Holds the currently selected library directory for scanning.
final selectedDirectoryProvider = StateProvider<String?>((ref) => null);

/// Show controls overlay provider
/// 
/// Controls visibility of player controls (auto-hide after inactivity).
final showControlsProvider = StateProvider<bool>((ref) => true);

/// Volume provider (local UI state)
/// 
/// Mirrors the player volume but can be modified independently.
final volumeProvider = StateProvider<double>((ref) => 100.0);

/// Playback rate provider (local UI state)
/// 
/// Current playback speed (1.0 = normal).
final playbackRateProvider = StateProvider<double>((ref) => 1.0);
