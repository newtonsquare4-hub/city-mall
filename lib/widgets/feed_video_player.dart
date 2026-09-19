import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../core/app_theme.dart';

class FeedVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final bool play;
  final VoidCallback? onError;
  final bool showControls;

  const FeedVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.play,
    this.onError,
    this.showControls = true,
  });

  @override
  State<FeedVideoPlayer> createState() => _FeedVideoPlayerState();
}

class _FeedVideoPlayerState extends State<FeedVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _isBuffering = true;
  bool _isVisibleEnough = false;

  // Global mute for session
  static bool _globalMuted = true;
  bool get _isMuted => _globalMuted;

  // Global single-active
  static String? _activeUrl;
  static final Set<_FeedVideoPlayerState> _instances = {};

  @override
  void initState() {
    super.initState();
    _instances.add(this);
    // Lazy: don't init immediately, wait for visibility > 0.1
    // But if widget.play is true initially (first item), init now
    if (widget.play) {
      _activeUrl = widget.videoUrl;
      _ensureInitialized();
    }
  }

  Future<void> _ensureInitialized() async {
    if (_isInitialized || _hasError || _controller != null) return;
    if (widget.videoUrl.isEmpty) {
      if (mounted) setState(() { _hasError = true; });
      widget.onError?.call();
      return;
    }
    if (!mounted) return;
    setState(() { _isBuffering = true; });
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
    _controller = controller;
    controller.addListener(_listener);
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_globalMuted ? 0 : 1.0);
      if (mounted) setState(() { _isInitialized = true; _isBuffering = false; });
      _syncPlayState();
    } catch (e) {
      debugPrint('FeedVideoPlayer init error: $e');
      if (mounted) {
        setState(() { _hasError = true; _isBuffering = false; });
        widget.onError?.call();
      }
    }
  }

  void _listener() {
    if (!mounted || _controller == null) return;
    final v = _controller!.value;
    if (v.isBuffering != _isBuffering) {
      if (mounted) setState(() => _isBuffering = v.isBuffering);
    }
    if (v.hasError && !_hasError) {
      if (mounted) setState(() { _hasError = true; });
      widget.onError?.call();
    }
  }

  void _handleVisibility(double fraction) {
    final shouldBeActive = fraction > 0.65;
    final shouldPause = fraction < 0.30;
    if (shouldBeActive) {
      // Become active if not already
      if (_activeUrl != widget.videoUrl) {
        _activeUrl = widget.videoUrl;
        // Notify all instances to sync
        for (final inst in _instances) {
          if (inst != this) inst._syncPlayState();
        }
      }
      _ensureInitialized().then((_) {
        if (mounted) _syncPlayState();
      });
      if (mounted) setState(() => _isVisibleEnough = true);
    } else if (shouldPause) {
      if (_activeUrl == widget.videoUrl) {
        _activeUrl = null;
        for (final inst in _instances) {
          inst._syncPlayState();
        }
      }
      if (mounted) setState(() => _isVisibleEnough = false);
      _syncPlayState();
    }
    // Also ensure lazy init when near viewport (>0.1)
    if (fraction > 0.10 && !_isInitialized && !_hasError && _controller == null) {
      _ensureInitialized();
    }
  }

  void _syncPlayState() {
    if (!mounted || _controller == null || !_isInitialized) return;
    // Play if this is active URL and also widget.play or visibility says active
    // We respect both: if Home passes play true, that also makes it active
    final bool isActive = _activeUrl == widget.videoUrl || widget.play;
    // But if widget.play is false and not active, pause
    // For pure visibility mode, active check is enough; we also check widget.play as fallback
    final shouldPlay = isActive && _isVisibleEnough;
    // Also allow Home's explicit play to override visibility (for initial)
    final homeWantsPlay = widget.play;
    final finalShouldPlay = shouldPlay || (homeWantsPlay && _isVisibleEnough);
    // If multiple visible, only active should play
    if (_activeUrl != null && _activeUrl != widget.videoUrl) {
      if (_controller!.value.isPlaying) _controller!.pause();
      return;
    }
    if (finalShouldPlay) {
      if (!_controller!.value.isPlaying) _controller!.play();
    } else {
      if (_controller!.value.isPlaying) _controller!.pause();
    }
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(FeedVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _controller?.removeListener(_listener);
      _controller?.dispose();
      _controller = null;
      _isInitialized = false;
      _hasError = false;
      if (widget.play) {
        _activeUrl = widget.videoUrl;
      }
      _ensureInitialized();
      return;
    }
    // Home's play flag changed
    if (widget.play != oldWidget.play) {
      if (widget.play) {
        _activeUrl = widget.videoUrl;
        for (final inst in _instances) {
          if (inst != this) inst._syncPlayState();
        }
      } else if (_activeUrl == widget.videoUrl) {
        _activeUrl = null;
      }
    }
    _syncPlayState();
  }

  @override
  void dispose() {
    _instances.remove(this);
    if (_activeUrl == widget.videoUrl) _activeUrl = null;
    _controller?.removeListener(_listener);
    _controller?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    if (_controller == null || !_isInitialized) return;
    if (mounted) {
      setState(() {
        _globalMuted = !_globalMuted;
        // Apply to all instances
        for (final inst in _instances) {
          inst._controller?.setVolume(_globalMuted ? 0 : 1.0);
        }
      });
    }
  }

  void _retry() {
    if (mounted) setState(() { _hasError = false; _isInitialized = false; });
    _controller?.dispose();
    _controller = null;
    _ensureInitialized();
  }

  void _togglePlayPause() {
    if (_controller == null || !_isInitialized) return;
    if (_controller!.value.isPlaying) {
      _controller!.pause();
      if (_activeUrl == widget.videoUrl) {
        _activeUrl = null;
        for (final inst in _instances) inst._syncPlayState();
      }
    } else {
      _activeUrl = widget.videoUrl;
      for (final inst in _instances) inst._syncPlayState();
      _controller!.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (_hasError) {
      content = Container(
        color: Colors.grey.shade100,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.grey, size: 40),
            SizedBox(height: 8),
            Text("Couldn't load video", style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      );
      // Wrap error with retry
      content = Stack(
        alignment: Alignment.center,
        children: [
          content,
          Positioned(
            bottom: 12,
            child: TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded, size: 16, color: AppTheme.primary),
              label: const Text('Retry', style: TextStyle(color: AppTheme.primary, fontSize: 12, fontWeight: FontWeight.w700)),
              style: TextButton.styleFrom(backgroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
            ),
          ),
        ],
      );
    } else if (!_isInitialized || _controller == null) {
      content = Container(
        color: Colors.grey.shade50,
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppTheme.primary.withOpacity(0.3),
          ),
        ),
      );
    } else {
      content = GestureDetector(
        onTap: widget.showControls ? _toggleMute : null,
        onDoubleTap: _togglePlayPause,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _controller!.value.size.width,
                  height: _controller!.value.size.height,
                  child: VideoPlayer(_controller!),
                ),
              ),
            ),
            if (_isBuffering)
              Container(
                color: Colors.black26,
                child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
              ),
            if (!_controller!.value.isPlaying && !_isBuffering)
              Container(
                decoration: BoxDecoration(color: Colors.black.withOpacity(0.25), shape: BoxShape.circle),
                padding: const EdgeInsets.all(10),
                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 28),
              ),
            if (widget.showControls)
              Positioned(
                bottom: 12,
                right: 12,
                child: GestureDetector(
                  onTap: _toggleMute,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: Colors.black.withOpacity(0.55), shape: BoxShape.circle),
                    child: Icon(_globalMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white, size: 16),
                  ),
                ),
              ),
            if (widget.showControls)
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black.withOpacity(0.45), borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.videocam_rounded, color: Colors.white, size: 12),
                    const SizedBox(width: 4),
                    Text(_globalMuted ? 'Tap for sound' : 'Sound on', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ],
        ),
      );
    }

    return VisibilityDetector(
      key: Key('feed_video_${widget.videoUrl}'),
      onVisibilityChanged: (info) => _handleVisibility(info.visibleFraction),
      child: content,
    );
  }
}
