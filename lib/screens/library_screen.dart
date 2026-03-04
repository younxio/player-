/// =============================================================================
/// LIBRARY SCREEN - MEDIA LIBRARY GRID VIEW
/// =============================================================================
///
/// Main screen displaying the indexed media library in a responsive grid.
/// Supports search, directory scanning, and navigation to playback.
///
/// Features:
/// - Responsive grid layout (adapts to window size)
/// - Progress bars for resume functionality
/// - Search filtering
/// - Directory picker for adding media
library;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/media_item.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import 'player_screen.dart';

/// Library screen widget - main entry point for browsing media
///
/// Displays a grid of media cards with resume progress indicators.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryAsync = ref.watch(filteredMediaLibraryProvider);
    final statsAsync = ref.watch(libraryStatsProvider);
    final searchQuery = ref.watch(searchQueryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Media Library'),
        actions: [
          // Search field
          Container(
            width: 300,
            margin: const EdgeInsets.only(right: 16),
            child: TextField(
              controller: TextEditingController(text: searchQuery)
                ..selection = TextSelection.collapsed(offset: searchQuery.length),
              onChanged: (value) {
                ref.read(searchQueryProvider.notifier).state = value;
              },
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search media...',
                hintStyle: const TextStyle(color: AppColors.textMuted),
                prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),
          
          // Library stats
          statsAsync.when(
            data: (stats) => Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${stats['totalItems']} items',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          
          // Scan directory button
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Add Directory',
            onPressed: () => _scanDirectory(context, ref),
          ),
          
          const SizedBox(width: 8),
        ],
      ),
      body: libraryAsync.when(
        data: (items) => _buildContent(context, ref, items),
        loading: () => const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
          ),
        ),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 64,
                color: AppColors.accent,
              ),
              const SizedBox(height: 16),
              Text(
                'Error loading library',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                error.toString(),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => ref.invalidate(mediaLibraryProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Build main content area based on library state
  Widget _buildContent(BuildContext context, WidgetRef ref, List<MediaItem> items) {
    if (items.isEmpty) {
      return _buildEmptyState(context, ref);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive grid calculation
        final width = constraints.maxWidth;
        final crossAxisCount = _calculateCrossAxisCount(width);
        final childAspectRatio = _calculateAspectRatio(width);

        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: childAspectRatio,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return _MediaCard(
              mediaItem: item,
              onTap: () => _openMediaPlayer(context, ref, item),
            );
          },
        );
      },
    );
  }

  /// Calculate number of columns based on available width
  int _calculateCrossAxisCount(double width) {
    if (width > 1600) return 6;
    if (width > 1200) return 5;
    if (width > 900) return 4;
    if (width > 600) return 3;
    return 2;
  }

  /// Calculate card aspect ratio based on width
  double _calculateAspectRatio(double width) {
    if (width > 900) return 0.75; // Taller cards on large screens
    return 0.85; // More compact on smaller screens
  }

  /// Build empty state widget
  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.video_library_outlined,
            size: 96,
            color: AppColors.textMuted.withOpacity(0.5),
          ),
          const SizedBox(height: 24),
          Text(
            'No Media Found',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          const Text(
            'Add a directory to start building your library',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => _scanDirectory(context, ref),
            icon: const Icon(Icons.folder_open),
            label: const Text('Add Directory'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            ),
          ),
        ],
      ),
    );
  }

  /// Scan a directory for media files
  Future<void> _scanDirectory(BuildContext context, WidgetRef ref) async {
    try {
      final result = await FilePicker.platform.getDirectoryPath();
      
      if (result == null) return; // User cancelled

      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          backgroundColor: AppColors.surface,
          content: Row(
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
              ),
              SizedBox(width: 24),
              Text('Scanning directory...'),
            ],
          ),
        ),
      );

      // Perform the scan
      final databaseService = ref.read(databaseServiceProvider);
      final count = await databaseService.scanDirectory(result);

      // Close loading dialog
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      // Refresh the library
      ref.invalidate(mediaLibraryProvider);
      ref.invalidate(libraryStatsProvider);

      // Show success message
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added $count media files'),
            backgroundColor: AppColors.surfaceHighlight,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      // Close loading dialog if open
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      // Show error
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error scanning directory: $e'),
            backgroundColor: AppColors.accent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Navigate to player screen with selected media
  void _openMediaPlayer(BuildContext context, WidgetRef ref, MediaItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PlayerScreen(mediaItem: item),
      ),
    );
  }
}

/// Media card widget for grid display
///
/// Shows thumbnail placeholder, title, and progress indicator.
class _MediaCard extends StatelessWidget {
  final MediaItem mediaItem;
  final VoidCallback onTap;

  const _MediaCard({
    required this.mediaItem,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasProgress = mediaItem.hasResumePosition;
    final progressPercent = mediaItem.progressPercentage;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Thumbnail area
            Expanded(
              child: Container(
                color: AppColors.surfaceHighlight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Media type icon
                    Center(
                      child: Icon(
                        mediaItem.mediaType == MediaType.video
                            ? Icons.movie
                            : Icons.music_note,
                        size: 48,
                        color: AppColors.textMuted.withOpacity(0.5),
                      ),
                    ),
                    
                    // File extension badge
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          mediaItem.fileExtension.toUpperCase().replaceAll('.', ''),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    
                    // Resume badge
                    if (hasProgress)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.background.withOpacity(0.8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.play_circle_outline,
                                size: 12,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                mediaItem.formattedPosition,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    
                    // Play button overlay (shown on hover)
                    Positioned.fill(
                      child: Material(
                        color: Colors.transparent,
                        child: Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppColors.accent.withOpacity(0.9),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow,
                              size: 32,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            
            // Info area
            Container(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Title
                  Text(
                    mediaItem.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  
                  // Duration / Type info
                  Text(
                    mediaItem.formattedDuration ??
                        (mediaItem.mediaType == MediaType.video ? 'Video' : 'Audio'),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  
                  // Progress bar (if has resume position)
                  if (hasProgress) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: progressPercent,
                        backgroundColor: AppColors.progressBackground,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accent),
                        minHeight: 3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
