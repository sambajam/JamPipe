import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/video_detail.dart';
import '../models/video_item.dart';
import '../services/newpipe_api.dart';
import '../theme.dart';
import '../utils/app_strings.dart';
import '../utils/formatters.dart';
import '../widgets/jam_logo.dart';
import '../widgets/status_view.dart';
import '../widgets/video_card.dart';

/// Player do JamPipe: extrai os formatos com o NewPipe Extractor e toca com o
/// player nativo do Android (ExoPlayer, via pacote video_player).
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.video});

  final VideoItem video;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  static const String _playerUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; rv:91.0) Gecko/20100101 Firefox/91.0';

  VideoPlayerController? _controller;
  VideoDetail? _detail;
  JamPipeException? _loadError;
  String? _playbackError;
  bool _loadingDetail = true;
  bool _initializingPlayer = false;
  int _selectedStream = 0;
  bool _descriptionExpanded = false;
  bool _fullscreen = false;

  double? _dragMs;
  bool _wasPlayingBeforeDrag = false;
  int _playerRequest = 0;
  bool _awakeHeld = false;

  static const MethodChannel _powerChannel = MethodChannel(
    'com.jampipe.app/newpipe',
  );

  /// Mantém a CPU ligada e o app em primeiro plano enquanto o vídeo toca:
  /// continua com a tela apagada e com o app fechado (segundo plano).
  void _syncAwake(VideoPlayerController controller) {
    if (_controller != controller) return;
    final playing = controller.value.isPlaying;
    if (playing == _awakeHeld) return;
    _awakeHeld = playing;
    _powerChannel.invokeMethod<void>('setAwake', playing).catchError((_) {});
  }

  void _releaseAwake() {
    if (!_awakeHeld) return;
    _awakeHeld = false;
    _powerChannel.invokeMethod<void>('setAwake', false).catchError((_) {});
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _playerRequest++;
    _releaseAwake();
    final controller = _controller;
    _controller = null;
    controller?.dispose();
    if (_fullscreen) _restorePortraitSystemUi();
    super.dispose();
  }

  Future<void> _load() async {
    _loadError = null;
    _playbackError = null;
    _descriptionExpanded = false;

    try {
      final detail = await NewPipeApi.extract(widget.video.url);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loadingDetail = false;
        _selectedStream = 0;
      });

      // Tenta a melhor qualidade e, se ela falhar, a próxima.
      final attempts = detail.streams.length < 2 ? detail.streams.length : 2;
      for (var index = 0; index < attempts; index++) {
        final started = await _startStream(index, autoPlay: true);
        if (started || !mounted) break;
      }
    } on JamPipeException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _loadingDetail = false;
      });
    }
  }

  void _retryLoad() {
    setState(() {
      _loadingDetail = true;
      _loadError = null;
      _playbackError = null;
    });
    _load();
  }

  Future<bool> _startStream(
    int index, {
    Duration? startAt,
    required bool autoPlay,
  }) async {
    final detail = _detail;
    if (detail == null || index < 0 || index >= detail.streams.length) {
      return false;
    }
    final option = detail.streams[index];
    final request = ++_playerRequest;
    setState(() {
      _selectedStream = index;
      _initializingPlayer = true;
      _playbackError = null;
      _dragMs = null;
    });

    final previous = _controller;
    _controller = null;
    if (previous != null) await previous.dispose();

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(option.url),
      httpHeaders: const {'User-Agent': _playerUserAgent},
      // Sem esta opção o video_player pausa o vídeo quando o app vai para
      // segundo plano. O JamPipe mantém o áudio tocando com a tela apagada,
      // com o app minimizado e com a janela fechada (no Android o serviço em
      // primeiro plano segura o processo; no iOS o audio é modo de fundo).
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
    );

    try {
      await controller.initialize();
      if (!mounted || request != _playerRequest) {
        await controller.dispose();
        return false;
      }

      await controller.setLooping(false);
      if (startAt != null && startAt > Duration.zero) {
        final duration = controller.value.duration;
        final target = duration > Duration.zero && startAt > duration
            ? Duration.zero
            : startAt;
        await controller.seekTo(target);
      }
      if (autoPlay) await controller.play();

      if (!mounted || request != _playerRequest) {
        await controller.dispose();
        return false;
      }
      controller.addListener(() => _syncAwake(controller));
      setState(() {
        _controller = controller;
        _initializingPlayer = false;
      });
      _syncAwake(controller);
      return true;
    } catch (error) {
      debugPrint('JamPipe player: falha em ${option.label}: $error');
      await controller.dispose();
      if (!mounted || request != _playerRequest) return false;
      setState(() {
        _playbackError = currentStrings.playbackFormatError(option.label);
        _initializingPlayer = false;
      });
      return false;
    }
  }

  Future<void> _switchStream(int index) async {
    if (_initializingPlayer || index == _selectedStream) return;
    final controller = _controller;
    final position = controller?.value.position;
    final wasPlaying = controller?.value.isPlaying ?? false;
    await _startStream(index, startAt: position, autoPlay: wasPlaying);
  }

  Future<void> _retryPlayback() async {
    await _startStream(_selectedStream, autoPlay: true);
  }

  Future<void> _togglePlay(VideoPlayerController controller) async {
    final value = controller.value;
    if (value.isPlaying) {
      await controller.pause();
      return;
    }
    if (value.duration > Duration.zero && value.position >= value.duration) {
      await controller.seekTo(Duration.zero);
    }
    await controller.play();
  }

  Future<void> _setFullscreen(bool enabled) async {
    if (enabled) {
      setState(() => _fullscreen = true);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await _restorePortraitSystemUi();
      if (mounted) setState(() => _fullscreen = false);
    }
  }

  Future<void> _restorePortraitSystemUi() async {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _openRelated(VideoItem video) async {
    await _controller?.pause();
    if (!mounted) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PlayerScreen(video: video)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _setFullscreen(false);
      },
      child: _fullscreen ? _buildFullscreen() : _buildNormal(),
    );
  }

  Widget _buildFullscreen() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(child: _buildVideoSurface(fullscreen: true)),
    );
  }

  Widget _buildNormal() {
    final detail = _detail;
    final error = _loadError;

    Widget body;
    if (_loadingDetail && detail == null) {
      body = _buildLoading();
    } else if (error != null) {
      body = _buildLoadError(error);
    } else if (detail == null) {
      body = _buildLoading();
    } else {
      body = _buildPlayerContent(detail);
    }

    return Scaffold(
      appBar: AppBar(title: const JamLogo(size: 26), titleSpacing: 0),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: body,
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(
                    currentStrings.playerPreparing,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.video.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                currentStrings.playerSearchingQualities,
                style: const TextStyle(fontSize: 13, color: JamColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoadError(JamPipeException error) {
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: Colors.black,
            child: Center(
              child: Icon(
                Icons.videocam_off_outlined,
                color: Colors.white.withValues(alpha: 0.25),
                size: 50,
              ),
            ),
          ),
        ),
        Expanded(
          child: JamErrorView(
            title: error.title,
            details: error.details,
            onRetry: _retryLoad,
            icon: Icons.error_outline_rounded,
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerContent(VideoDetail detail) {
    final meta = videoMetaLine(
      viewCount: detail.views,
      uploadDate: detail.uploadDate,
    );

    return Column(
      children: [
        AspectRatio(aspectRatio: 16 / 9, child: _buildVideoSurface()),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 16, bottom: 28),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  detail.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
              ),
              if (meta.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    meta,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: JamColors.muted,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildChannelRow(detail.uploader),
              ),
              if (detail.streams.length > 1) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildQualitySelector(detail.streams),
                ),
              ],
              if (detail.description.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildDescription(detail.description.trim()),
                ),
              ],
              if (detail.related.isNotEmpty) ...[
                const SizedBox(height: 22),
                                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.play_circle_outline_rounded,
                            size: 19,
                            color: JamColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            currentStrings.upNext,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                for (final item in detail.related.take(12))
                  VideoCard(video: item, onTap: () => _openRelated(item)),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                child: Text(
                  currentStrings.playerFooter,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: JamColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVideoSurface({bool fullscreen = false}) {
    final controller = _controller;
    final padding = MediaQuery.paddingOf(context);

    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: controller != null && controller.value.isInitialized
                ? AspectRatio(
                    aspectRatio: controller.value.aspectRatio > 0
                        ? controller.value.aspectRatio
                        : 16 / 9,
                    child: VideoPlayer(controller),
                  )
                : Icon(
                    Icons.movie_rounded,
                    color: Colors.white.withValues(alpha: 0.08),
                    size: 64,
                  ),
          ),
          if (controller != null && controller.value.isInitialized)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (context, playerValue, _) {
                if (playerValue.hasError) {
                  return _buildPlaybackErrorOverlay(
                    playerValue.errorDescription ??
                        currentStrings.playbackInterrupted,
                  );
                }
                return _buildControls(controller, playerValue, fullscreen);
              },
            )
          else if (_initializingPlayer)
            const Center(child: CircularProgressIndicator())
          else if (_playbackError != null)
            _buildPlaybackErrorOverlay(_playbackError!),
          if (fullscreen)
            Positioned(
              top: padding.top + 8,
              left: padding.left + 8,
              child: IconButton(
                tooltip: currentStrings.exitFullscreen,
                onPressed: () => _setFullscreen(false),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.55),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.fullscreen_exit_rounded),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlaybackErrorOverlay(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: JamColors.danger,
              size: 28,
            ),
            const SizedBox(height: 6),
            Text(
              currentStrings.cannotPlay,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: JamColors.muted,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _retryPlayback,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(currentStrings.retry),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls(
    VideoPlayerController controller,
    VideoPlayerValue playerValue,
    bool fullscreen,
  ) {
    final duration = playerValue.duration;
    final hasDuration = duration > Duration.zero;
    final maxMs = hasDuration ? duration.inMilliseconds : 1;
    final rawPosition = _dragMs != null
        ? Duration(milliseconds: _dragMs!.round())
        : playerValue.position;
    final shownPosition = rawPosition > duration && hasDuration
        ? duration
        : rawPosition;
    final sliderValue = (_dragMs ?? shownPosition.inMilliseconds.toDouble())
        .clamp(0, maxMs)
        .toDouble();

    final detail = _detail;
    final isLiveLabel =
        detail != null && detail.durationSeconds < 0 && !hasDuration;
    final timeLabel = hasDuration
        ? '${formatClock(shownPosition)} / ${formatClock(duration)}'
        : (isLiveLabel
              ? currentStrings.liveBadge
              : formatClock(shownPosition));

    return Stack(
      fit: StackFit.expand,
      children: [
        if (playerValue.isBuffering)
          const Center(
            child: SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Colors.white,
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.86),
                ],
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(4, fullscreen ? 30 : 18, 6, 2),
              child: Row(
                children: [
                  IconButton(
                    tooltip: playerValue.isPlaying
                        ? currentStrings.pause
                        : currentStrings.play,
                    onPressed: () => _togglePlay(controller),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    icon: Icon(
                      playerValue.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  Text(
                    timeLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2.5,
                        activeTrackColor: JamColors.primary,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: JamColors.primary,
                        disabledActiveTrackColor: JamColors.primary.withValues(
                          alpha: 0.5,
                        ),
                        disabledInactiveTrackColor: Colors.white12,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 5,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 11,
                        ),
                      ),
                      child: Slider(
                        value: sliderValue,
                        max: maxMs.toDouble(),
                        onChanged: hasDuration
                            ? (newValue) {
                                if (_dragMs == null) {
                                  _wasPlayingBeforeDrag = playerValue.isPlaying;
                                  if (playerValue.isPlaying) {
                                    controller.pause();
                                  }
                                }
                                setState(() => _dragMs = newValue);
                              }
                            : null,
                        onChangeEnd: hasDuration
                            ? (newValue) async {
                                await controller.seekTo(
                                  Duration(milliseconds: newValue.round()),
                                );
                                if (_wasPlayingBeforeDrag) {
                                  await controller.play();
                                }
                                if (mounted) {
                                  setState(() => _dragMs = null);
                                }
                              }
                            : null,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: fullscreen
                        ? currentStrings.exitFullscreen
                        : currentStrings.fullscreen,
                    onPressed: () => _setFullscreen(!fullscreen),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    icon: Icon(
                      fullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      color: Colors.white,
                      size: 23,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelRow(String uploader) {
    final name = uploader.trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: JamColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JamColors.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: JamColors.primary.withValues(alpha: 0.16),
            child: Text(
              initial,
              style: const TextStyle(
                color: JamColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  currentStrings.channelLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: JamColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name.isEmpty ? currentStrings.unknownChannel : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQualitySelector(List<VideoStreamOption> streams) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: JamColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JamColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.high_quality_rounded,
                size: 18,
                color: JamColors.primary,
              ),
              const SizedBox(width: 7),
              Text(
                currentStrings.qualityLabel,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var index = 0; index < streams.length; index++)
                ChoiceChip(
                  selected: index == _selectedStream,
                  showCheckmark: false,
                  onSelected: (selected) {
                    if (selected) _switchStream(index);
                  },
                  label: Text(streams[index].label),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: index == _selectedStream
                        ? JamColors.onPrimary
                        : JamColors.muted,
                  ),
                  selectedColor: JamColors.primary,
                  backgroundColor: JamColors.surfaceHigh,
                  side: BorderSide(
                    color: index == _selectedStream
                        ? Colors.transparent
                        : JamColors.border,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDescription(String description) {
    final isLong =
        description.length > 260 || '\n'.allMatches(description).length > 3;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: JamColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: JamColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            description,
            maxLines: _descriptionExpanded ? null : 5,
            overflow: _descriptionExpanded
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: JamColors.text.withValues(alpha: 0.9),
            ),
          ),
          if (isLong)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  setState(() => _descriptionExpanded = !_descriptionExpanded);
                },
                style: TextButton.styleFrom(
                  foregroundColor: JamColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 0,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(
                  _descriptionExpanded
                      ? currentStrings.showLess
                      : currentStrings.showMore,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
