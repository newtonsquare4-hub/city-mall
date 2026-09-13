import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../core/app_theme.dart';

class FeedVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final bool play;
  final VoidCallback? onError;

  const FeedVideoPlayer({
    super.key,
    required this.videoUrl,
    required this.play,
    this.onError,
  });

  @override
  State<FeedVideoPlayer> createState() => _FeedVideoPlayerState();
}

class _FeedVideoPlayerState extends State<FeedVideoPlayer> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _isMuted = true;

  @override
  void initState() {
    super.initState();
    _initializeController();
  }

  Future<void> _initializeController() async {
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
    
    try {
      await _controller.initialize();
      _controller.setLooping(true);
      _controller.setVolume(_isMuted ? 0 : 1);
      
      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
        if (widget.play) {
          _controller.play();
        }
      }
    } catch (e) {
      debugPrint('Video player error: $e');
      if (mounted) {
        setState(() {
          _hasError = true;
        });
        if (widget.onError != null) {
          widget.onError!();
        }
      }
    }
  }

  @override
  void didUpdateWidget(FeedVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isInitialized) {
      if (widget.play && !oldWidget.play) {
        _controller.play();
      } else if (!widget.play && oldWidget.play) {
        _controller.pause();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
      _controller.setVolume(_isMuted ? 0 : 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.grey.shade100,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, color: Colors.grey, size: 40),
            SizedBox(height: 8),
            Text('Couldn\'t load video', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      );
    }

    if (!_isInitialized) {
      return Container(
        color: Colors.grey.shade50,
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppTheme.primary.withOpacity(0.3),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _toggleMute,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _controller.value.size.width,
                height: _controller.value.size.height,
                child: VideoPlayer(_controller),
              ),
            ),
          ),
          Positioned(
            bottom: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
