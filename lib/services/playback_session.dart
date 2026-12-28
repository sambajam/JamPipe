import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/video_detail.dart';
import '../models/video_item.dart';
import '../utils/app_strings.dart';
import 'newpipe_api.dart';

/// Sessão de reprodução do JamPipe.
///
/// O player não pertence à tela do vídeo: fica aqui, vivo enquanto o
/// aplicativo estiver aberto. Assim o vídeo continua tocando quando a janela
/// do player é fechada, quando o app vai para segundo plano e com a tela
/// apagada. A tela inicial mostra um mini player quando o player está fechado.
class PlaybackSession extends ChangeNotifier {
  PlaybackSession._();

  static final PlaybackSession instance = PlaybackSession._();

  static const String _playerUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; rv:91.0) Gecko/20100101 Firefox/91.0';
  static const MethodChannel _powerChannel = MethodChannel(
    'com.jampipe.app/newpipe',
  );

  VideoItem? _video;
  VideoDetail? _detail;
  JamPipeException? _loadError;
  String? _playbackError;
  bool _loadingDetail = false;
  bool _initializingPlayer = false;
  int _selectedStream = 0;
  VideoPlayerController? _controller;
  int _request = 0;
  bool _awakeHeld = false;
  bool _lastPlaying = false;
  int _visibleScreens = 0;

  VideoItem? get video => _video;
  VideoDetail? get detail => _detail;
  JamPipeException? get loadError => _loadError;
  String? get playbackError => _playbackError;
  bool get loadingDetail => _loadingDetail;
  bool get initializingPlayer => _initializingPlayer;
  int get selectedStream => _selectedStream;
  VideoPlayerController? get controller => _controller;

  /// Mostra o mini player na tela inicial quando nenhuma tela do player está
  /// aberta.
  bool get showMiniPlayer =>
      _visibleScreens == 0 && _controller != null && _video != null;

  /// Chamado pela tela do player ao abrir.
  void attach() {
    _visibleScreens++;
    // Fora do quadro atual para não avisar outras telas durante um build.
    scheduleMicrotask(notifyListeners);
  }

  /// Chamado pela tela do player ao fechar. Não para o vídeo.
  void detach() {
    if (_visibleScreens > 0) _visibleScreens--;
    notifyListeners();
  }

  /// Carrega o vídeo se ele ainda não for o da sessão.
  Future<void> openIfNeeded(VideoItem video) {
    final current = _video;
    if (current != null &&
        current.url == video.url &&
        (_controller != null || _loadingDetail)) {
      return Future<void>.value();
    }
    return open(video);
  }

  Future<void> open(VideoItem video) async {
    final request = ++_request;
    await _disposeController();
    _video = video;
    _detail = null;
    _loadError = null;
    _playbackError = null;
    _loadingDetail = true;
    _initializingPlayer = false;
    _selectedStream = 0;
    notifyListeners();

    try {
      final detail = await NewPipeApi.extract(video.url);
      if (request != _request) return;
      _detail = detail;
      _loadingDetail = false;
      _selectedStream = 0;
      notifyListeners();

      // Tenta a melhor qualidade e, se ela falhar, a próxima.
      final attempts = detail.streams.length < 2 ? detail.streams.length : 2;
      for (var index = 0; index < attempts; index++) {
        final started = await _startStream(index, autoPlay: true);
        if (started || request != _request) break;
      }
    } on JamPipeException catch (error) {
      if (request != _request) return;
      _loadError = error;
      _loadingDetail = false;
      notifyListeners();
    }
  }

  Future<void> retryLoad() async {
    final video = _video;
    if (video == null) return;
    await open(video);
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
    final request = _request;
    _selectedStream = index;
    _initializingPlayer = true;
    _playbackError = null;
    notifyListeners();

    final previous = _controller;
    _controller = null;
    if (previous != null) {
      previous.removeListener(_onControllerChanged);
      await previous.dispose();
    }

    final controller = VideoPlayerController.networkUrl(
      Uri.parse(option.url),
      httpHeaders: const {'User-Agent': _playerUserAgent},
      // Sem esta opção o video_player pausa o vídeo quando o app vai para
      // segundo plano. O JamPipe mantém o áudio tocando com a tela apagada,
      // com o app minimizado e com a janela fechada (no Android o serviço em
      // primeiro plano segura o processo; no iOS o áudio é modo de fundo).
      videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
    );

    try {
      await controller.initialize();
      if (request != _request) {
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

      if (request != _request) {
        await controller.dispose();
        return false;
      }
      _controller = controller;
      _initializingPlayer = false;
      _lastPlaying = controller.value.isPlaying;
      controller.addListener(_onControllerChanged);
      notifyListeners();
      _syncAwake(controller);
      return true;
    } catch (error) {
      debugPrint('JamPipe player: falha em ${option.label}: $error');
      await controller.dispose();
      if (request != _request) return false;
      _playbackError = currentStrings.playbackFormatError(option.label);
      _initializingPlayer = false;
      if (_controller == null) _releaseAwake();
      notifyListeners();
      return false;
    }
  }

  Future<void> switchStream(int index) async {
    if (initializingPlayer || index == _selectedStream) return;
    final controller = _controller;
    final position = controller?.value.position;
    final wasPlaying = controller?.value.isPlaying ?? false;
    await _startStream(index, startAt: position, autoPlay: wasPlaying);
  }

  Future<void> retryPlayback() async {
    await _startStream(_selectedStream, autoPlay: true);
  }

  Future<void> togglePlay() async {
    final controller = _controller;
    if (controller == null) return;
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

  Future<void> stop() async {
    _request++;
    await _disposeController();
    _video = null;
    _detail = null;
    _loadError = null;
    _playbackError = null;
    _loadingDetail = false;
    _initializingPlayer = false;
    _selectedStream = 0;
    notifyListeners();
  }

  Future<void> _disposeController() async {
    final previous = _controller;
    _controller = null;
    _lastPlaying = false;
    if (previous != null) {
      previous.removeListener(_onControllerChanged);
      await previous.dispose();
    }
    _releaseAwake();
  }

  /// Mantém a CPU ligada, o app em primeiro plano e a sessão de áudio ativa
  /// enquanto o vídeo toca.
  void _syncAwake(VideoPlayerController controller) {
    if (_controller != controller) return;
    final playing = controller.value.isPlaying;
    if (playing == _awakeHeld) return;
    _awakeHeld = playing;
    _powerChannel
        .invokeMethod<void>('setAwake', <String, Object>{'enabled': playing})
        .catchError((_) {});
  }

  void _releaseAwake() {
    if (!_awakeHeld) return;
    _awakeHeld = false;
    _powerChannel
        .invokeMethod<void>('setAwake', <String, Object>{'enabled': false})
        .catchError((_) {});
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null) return;
    _syncAwake(controller);
    final playing = controller.value.isPlaying;
    if (playing != _lastPlaying) {
      _lastPlaying = playing;
      notifyListeners();
    }
  }
}
