/// =============================================================================
/// ENHANCED APP PROVIDERS - V1.0 FOUNDATION RIVERPOD STATE
/// =============================================================================
///
/// Extended providers for the enhanced player service with:
/// - MediaSource abstraction support
/// - Window management state
/// - Enhanced keyboard shortcuts
/// - Global player singleton (for Mini-Player)

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media/media_source.dart';
import '../models/playback_history.dart';
import '../models/playlist.dart';
import '../services/enhanced_database_service.dart';
import '../services/enhanced_player_service.dart';
import '../services/window_manager_service.dart';

// ============================================================================
// SERVICE PROVIDERS (Global Singletons)
// ============================================================================

/// Enhanced database service provider
final enhancedDatabaseServiceProvider = Provider<EnhancedDatabaseService>((ref) {
  final service = EnhancedDatabaseService();
  ref.onDispose(() async {
    await service.close();
  });
  return service;
});

/// Enhanced player service provider (Global Singleton for Mini-Player)
///
/// This is a permanent singleton that survives navigation between screens,
/// enabling background playback while browsing the library.
final enhancedPlayerServiceProvider = Provider<EnhancedPlayerService>((ref) {
  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  final service = EnhancedPlayerService(databaseService: databaseService);
  ref.onDispose(() async {
    await service.dispose();
  });
  return service;
});

/// Window manager service provider
final windowManagerServiceProvider = Provider<WindowManagerService>((ref) {
  final service = WindowManagerService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

// ============================================================================
// LIBRARY STATE PROVIDERS
// ============================================================================

/// Media library list provider
final mediaLibraryProvider = FutureProvider<List<dynamic>>((ref) async {
  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  return await databaseService.getAllMediaItems();
});

/// Search query provider
final searchQueryProvider = StateProvider<String>((ref) => '');

/// Filtered media library provider
final filteredMediaLibraryProvider = FutureProvider<List<dynamic>>((ref) async {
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

// ============================================================================
// PLAYLIST PROVIDERS
// ============================================================================

/// All playlists provider
final playlistsProvider = FutureProvider<List<Playlist>>((ref) async {
  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  return await databaseService.getAllPlaylists();
});

/// Selected playlist provider
final selectedPlaylistProvider = StateProvider<Playlist?>((ref) => null);

/// Selected playlist with items provider
final selectedPlaylistWithItemsProvider = FutureProvider<PlaylistWithItems?>((ref) async {
  final selected = ref.watch(selectedPlaylistProvider);
  if (selected == null) return null;

  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  return await databaseService.getPlaylistWithItems(selected.id!);
});

/// Watch Later playlist provider
final watchLaterPlaylistProvider = FutureProvider<Playlist?>((ref) async {
  final playlistsAsync = ref.watch(playlistsProvider);
  return playlistsAsync.when(
    data: (playlists) => playlists.firstWhere(
      (p) => p.isSystemWatchLater,
      orElse: () => Playlist.watchLater(),
    ),
    loading: () => null,
    error: (_, __) => null,
  );
});

// ============================================================================
// PLAYER STATE PROVIDERS (Enhanced)
// ============================================================================

/// Current playback state stream
final playbackStateProvider = StreamProvider<PlaybackState>((ref) {
  final playerService = ref.watch(enhancedPlayerServiceProvider);
  return playerService.playbackStateStream;
});

/// Current position stream
final positionProvider = StreamProvider<Duration>((ref) {
  final playerService = ref.watch(enhancedPlayerServiceProvider);
  return playerService.positionStream;
});

/// Current duration stream
final durationProvider = StreamProvider<Duration>((ref) {
  final playerService = ref.watch(enhancedPlayerServiceProvider);
  return playerService.durationStream;
});

/// Current media source stream (replaces MediaItem)
final currentSourceProvider = StreamProvider<MediaSource?>((ref) {
  final playerService = ref.watch(enhancedPlayerServiceProvider);
  return playerService.sourceStream;
});

/// Is playing provider
final isPlayingProvider = Provider<bool>((ref) {
  final stateAsync = ref.watch(playbackStateProvider);
  return stateAsync.when(
    data: (state) => state == PlaybackState.playing,
    loading: () => false,
    error: (_, __) => false,
  );
});

/// Is buffering provider
final isBufferingProvider = Provider<bool>((ref) {
  final stateAsync = ref.watch(playbackStateProvider);
  return stateAsync.when(
    data: (state) => state == PlaybackState.buffering,
    loading: () => false,
    error: (_, __) => false,
  );
});

/// Progress percentage provider (0.0 to 1.0)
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
final formattedPositionProvider = Provider<String>((ref) {
  final positionAsync = ref.watch(positionProvider);
  final position = positionAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );

  final minutes = position.inMinutes.remainder(60);
  final seconds = position.inSeconds.remainder(60);
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
});

/// Formatted duration string provider
final formattedDurationProvider = Provider<String>((ref) {
  final durationAsync = ref.watch(durationProvider);
  final duration = durationAsync.when(
    data: (d) => d,
    loading: () => Duration.zero,
    error: (_, __) => Duration.zero,
  );

  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
});

// ============================================================================
// WINDOW MANAGEMENT PROVIDERS
// ============================================================================

/// Window state stream
final windowStateProvider = StreamProvider<WindowState>((ref) {
  final windowService = ref.watch(windowManagerServiceProvider);
  return windowService.stateStream;
});

/// Is fullscreen provider
final isFullscreenProvider = Provider<bool>((ref) {
  final stateAsync = ref.watch(windowStateProvider);
  return stateAsync.when(
    data: (state) => state.isFullscreen,
    loading: () => false,
    error: (_, __) => false,
  );
});

/// Current aspect ratio provider
final currentAspectRatioProvider = Provider<WindowAspectRatio>((ref) {
  final stateAsync = ref.watch(windowStateProvider);
  return stateAsync.when(
    data: (state) => state.aspectRatio,
    loading: () => WindowAspectRatio.free,
    error: (_, __) => WindowAspectRatio.free,
  );
});

// ============================================================================
// UI STATE PROVIDERS
// ============================================================================

/// Show mini-player bar provider
final showMiniPlayerProvider = StateProvider<bool>((ref) => true);

/// Show controls overlay provider
final showControlsProvider = StateProvider<bool>((ref) => true);

/// Volume provider
final volumeProvider = StateProvider<double>((ref) => 100.0);

/// Playback rate provider
final playbackRateProvider = StateProvider<double>((ref) => 1.0);

/// Selected directory path provider
final selectedDirectoryProvider = StateProvider<String?>((ref) => null);

// ============================================================================
// ANALYTICS PROVIDERS (V4.0 Foundation)
// ============================================================================

/// Watch statistics for current media provider
final currentMediaStatsProvider = FutureProvider<WatchStatistics?>((ref) async {
  final sourceAsync = ref.watch(currentSourceProvider);
  final source = sourceAsync.when(
    data: (s) => s,
    loading: () => null,
    error: (_, __) => null,
  );

  if (source?.id == null) return null;

  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  final mediaItemId = int.tryParse(source!.id);
  if (mediaItemId == null) return null;

  return await databaseService.getWatchStatistics(mediaItemId);
});

/// Most watched media provider
final mostWatchedProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final databaseService = ref.watch(enhancedDatabaseServiceProvider);
  return await databaseService.getMostWatched(limit: 10);
});
