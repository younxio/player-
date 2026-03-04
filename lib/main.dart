/// =============================================================================
/// MAIN ENTRY POINT - MEDIA PLAYER V1.0
/// =============================================================================
/// 
/// This is the core entry point for the Cinematic Media Player application.
/// It initializes the media_kit engine (VLC-grade playback) and sets up
/// the Riverpod state management architecture.
///
/// Architecture: Presentation -> State -> Service (Clean Layer)
/// Platform: Windows/Desktop First
/// Theme: Cinematic Dark (#0D0D0D background, #E94560 accent)
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'screens/library_screen.dart';
import 'theme/app_theme.dart';

/// Application entry point
/// 
/// IMPORTANT: MediaKit.ensureInitialized() MUST be called before runApp()
/// to initialize the native libraries for hardware-accelerated playback.
void main() {
  // Ensure Flutter bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize media_kit - Mandatory for VLC-grade format support
  // This loads the native video libraries for hardware acceleration
  MediaKit.ensureInitialized();
  
  // Launch the application within ProviderScope for Riverpod state management
  runApp(
    const ProviderScope(
      child: MediaPlayerApp(),
    ),
  );
}

/// Root application widget
/// 
/// Configures the MaterialApp with:
/// - Custom dark theme (cinematic aesthetic)
/// - Library screen as home
/// - Optimized for desktop playback
class MediaPlayerApp extends StatelessWidget {
  const MediaPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cinematic Media Player',
      debugShowCheckedModeBanner: false,
      
      // Apply custom cinematic dark theme
      theme: AppTheme.darkTheme,
      
      // Set home to library screen for media browsing
      home: const LibraryScreen(),
    );
  }
}