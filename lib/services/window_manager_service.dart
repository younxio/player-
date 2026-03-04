/// =============================================================================
/// WINDOW MANAGER SERVICE - DESKTOP HARDWARE HOOKING
/// =============================================================================
///
/// Manages window state for desktop platforms using window_manager package.
///
/// Features:
/// - Immersive fullscreen (hiding title bar)
/// - Always on top mode
/// - Aspect ratio locking
/// - Window resizing constraints
///
/// Platform: Windows Desktop First

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Window aspect ratio presets for video content
enum WindowAspectRatio {
  /// Free resizing
  free,

  /// 16:9 (standard widescreen)
  ratio16_9(16 / 9),

  /// 21:9 (ultrawide)
  ratio21_9(21 / 9),

  /// 4:3 (classic TV)
  ratio4_3(4 / 3),

  /// 1:1 (square)
  ratio1_1(1),

  /// 9:16 (vertical video)
  ratio9_16(9 / 16);

  final double? _ratio;

  const WindowAspectRatio([this._ratio]);

  double? get value => _ratio;

  /// Get display name
  String get displayName {
    return switch (this) {
      WindowAspectRatio.free => 'Free',
      WindowAspectRatio.ratio16_9 => '16:9',
      WindowAspectRatio.ratio21_9 => '21:9',
      WindowAspectRatio.ratio4_3 => '4:3',
      WindowAspectRatio.ratio1_1 => '1:1',
      WindowAspectRatio.ratio9_16 => '9:16',
    };
  }
}

/// Window state model
class WindowState {
  final bool isFullscreen;
  final bool isAlwaysOnTop;
  final bool isMinimized;
  final WindowAspectRatio aspectRatio;
  final Size? size;
  final Offset? position;

  const WindowState({
    this.isFullscreen = false,
    this.isAlwaysOnTop = false,
    this.isMinimized = false,
    this.aspectRatio = WindowAspectRatio.free,
    this.size,
    this.position,
  });

  WindowState copyWith({
    bool? isFullscreen,
    bool? isAlwaysOnTop,
    bool? isMinimized,
    WindowAspectRatio? aspectRatio,
    Size? size,
    Offset? position,
  }) {
    return WindowState(
      isFullscreen: isFullscreen ?? this.isFullscreen,
      isAlwaysOnTop: isAlwaysOnTop ?? this.isAlwaysOnTop,
      isMinimized: isMinimized ?? this.isMinimized,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      size: size ?? this.size,
      position: position ?? this.position,
    );
  }
}

/// Window manager service for desktop platforms
///
/// Provides hardware-level window control for immersive playback experience.
class WindowManagerService {
  // Singleton instance
  static final WindowManagerService _instance = WindowManagerService._internal();
  factory WindowManagerService() => _instance;
  WindowManagerService._internal();

  bool _isInitialized = false;
  WindowState _state = const WindowState();

  /// Current window state
  WindowState get state => _state;

  /// Stream of window state changes
  final _stateController = StreamController<WindowState>.broadcast();
  Stream<WindowState> get stateStream => _stateController.stream;

  /// Initialize window manager
  ///
  /// Must be called before using other methods.
  /// Safe to call multiple times.
  Future<void> initialize() async {
    if (_isInitialized) return;

    await windowManager.ensureInitialized();

    // Set default window properties
    await windowManager.setMinimumSize(const Size(800, 600));
    await windowManager.setTitle('Cinematic Media Player');

    // Listen to window events
    windowManager.addListener(_WindowListener(this));

    _isInitialized = true;
  }

  /// Enter immersive fullscreen
  ///
  /// Hides title bar and taskbar for true fullscreen experience.
  Future<void> enterFullscreen() async {
    if (!_isInitialized) await initialize();

    await windowManager.setFullScreen(true);
    _state = _state.copyWith(isFullscreen: true);
    _stateController.add(_state);
  }

  /// Exit fullscreen
  Future<void> exitFullscreen() async {
    if (!_isInitialized) return;

    await windowManager.setFullScreen(false);
    _state = _state.copyWith(isFullscreen: false);
    _stateController.add(_state);
  }

  /// Toggle fullscreen
  Future<void> toggleFullscreen() async {
    if (_state.isFullscreen) {
      await exitFullscreen();
    } else {
      await enterFullscreen();
    }
  }

  /// Set always on top mode
  Future<void> setAlwaysOnTop(bool value) async {
    if (!_isInitialized) await initialize();

    await windowManager.setAlwaysOnTop(value);
    _state = _state.copyWith(isAlwaysOnTop: value);
    _stateController.add(_state);
  }

  /// Toggle always on top
  Future<void> toggleAlwaysOnTop() async {
    await setAlwaysOnTop(!_state.isAlwaysOnTop);
  }

  /// Set aspect ratio and resize window
  ///
  /// Locks the window to a specific aspect ratio.
  Future<void> setAspectRatio(WindowAspectRatio ratio) async {
    if (!_isInitialized) await initialize();

    if (ratio == WindowAspectRatio.free) {
      await windowManager.setAspectRatio(0); // Disable constraint
    } else if (ratio.value != null) {
      await windowManager.setAspectRatio(ratio.value!);
    }

    _state = _state.copyWith(aspectRatio: ratio);
    _stateController.add(_state);
  }

  /// Resize window to match video dimensions
  ///
  /// Calculates new size based on video aspect ratio while keeping
  /// within reasonable bounds.
  Future<void> resizeToVideo(int videoWidth, int videoHeight,
      {double maxWidth = 1920}) async {
    if (!_isInitialized) await initialize();

    final videoAspect = videoWidth / videoHeight;

    // Calculate new size
    double newWidth = maxWidth;
    double newHeight = newWidth / videoAspect;

    // Keep within reasonable height
    if (newHeight > 1080) {
      newHeight = 1080;
      newWidth = newHeight * videoAspect;
    }

    // Ensure minimum size
    if (newWidth < 640) newWidth = 640;
    if (newHeight < 480) newHeight = 480;

    await windowManager.setSize(Size(newWidth, newHeight));
  }

  /// Minimize window
  Future<void> minimize() async {
    if (!_isInitialized) return;
    await windowManager.minimize();
  }

  /// Close window
  Future<void> close() async {
    if (!_isInitialized) return;
    await windowManager.close();
  }

  /// Get current window position and size
  Future<void> refreshState() async {
    if (!_isInitialized) return;

    final size = await windowManager.getSize();
    final position = await windowManager.getPosition();

    _state = _state.copyWith(size: size, position: position);
    _stateController.add(_state);
  }

  /// Dispose resources
  void dispose() {
    windowManager.removeListener(_WindowListener(this));
    _stateController.close();
  }
}

/// Window event listener
class _WindowListener extends WindowListener {
  final WindowManagerService _service;

  _WindowListener(this._service);

  @override
  void onWindowResize() {
    _service.refreshState();
  }

  @override
  void onWindowMove() {
    _service.refreshState();
  }

  @override
  void onWindowEnterFullScreen() {
    _service._state = _service._state.copyWith(isFullscreen: true);
    _service._stateController.add(_service._state);
  }

  @override
  void onWindowLeaveFullScreen() {
    _service._state = _service._state.copyWith(isFullscreen: false);
    _service._stateController.add(_service._state);
  }

  @override
  void onWindowMinimize() {
    _service._state = _service._state.copyWith(isMinimized: true);
    _service._stateController.add(_service._state);
  }

  @override
  void onWindowRestore() {
    _service._state = _service._state.copyWith(isMinimized: false);
    _service._stateController.add(_service._state);
  }
}
