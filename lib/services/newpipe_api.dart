import 'dart:io';

import 'package:flutter/services.dart';

import '../models/video_detail.dart';
import '../models/video_item.dart';
import 'youtube_web.dart';

/// Erro já explicado em português para mostrar na interface.
class JamPipeException implements Exception {
  const JamPipeException(this.title, this.details);

  final String title;
  final String details;

  @override
  String toString() => '$title: $details';
}

/// Ponte entre o Flutter e o YouTube.
///
/// No Android usa o NewPipe Extractor (Kotlin) pelo MethodChannel.
/// No iOS usa o extrator em Dart [YoutubeWeb], porque o NewPipe Extractor
/// depende da JVM e não roda no iPhone.
class NewPipeApi {
  const NewPipeApi._();

  static const MethodChannel _channel = MethodChannel(
    'com.jampipe.app/newpipe',
  );

  static bool get _useNativeChannel => Platform.isAndroid;

  static Future<HomeFeed> home(String kiosk) async {
    try {
      final Map<String, dynamic> map;
      if (_useNativeChannel) {
        final result = await _channel.invokeMethod<Map<Object?, Object?>>(
          'home',
          {'kiosk': kiosk},
        );
        map = _toStringMap(result);
      } else {
        map = await YoutubeWeb.home(kiosk);
      }
      return HomeFeed.fromMap(map);
    } catch (error) {
      throw _explain(error, 'Não foi possível carregar os vídeos');
    }
  }

  static Future<List<VideoItem>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <VideoItem>[];
    try {
      final Map<String, dynamic> map;
      if (_useNativeChannel) {
        final result = await _channel.invokeMethod<Map<Object?, Object?>>(
          'search',
          {'query': trimmed},
        );
        map = _toStringMap(result);
      } else {
        map = await YoutubeWeb.search(trimmed);
      }
      return parseVideoItems(map['items']);
    } catch (error) {
      throw _explain(error, 'Não foi possível buscar vídeos');
    }
  }

  static Future<VideoDetail> extract(String url) async {
    try {
      // A extração do vídeo usa sempre o extrator Dart, que tenta vários
      // clientes oficiais (ANDROID_VR, ANDROID, IOS, VISIONOS) e repete pelo
      // IPv4 quando leva o bloqueio "confirme que você não é um robô".
      // O cliente padrão do NewPipe Extractor no Android pedia login
      // ("Sign in to confirm you're not a bot"), então ele não é usado aqui.
      final map = await YoutubeWeb.extract(url);
      final detail = VideoDetail.fromMap(map);
      if (detail.streams.isEmpty) {
        throw const JamPipeException(
          'Nenhum formato disponível',
          'O JamPipe não encontrou um formato com vídeo e áudio para este conteúdo.',
        );
      }
      return detail;
    } on JamPipeException {
      rethrow;
    } catch (error) {
      throw _explain(error, 'Não foi possível abrir este vídeo');
    }
  }

  static Map<String, dynamic> _toStringMap(Map<Object?, Object?>? map) {
    if (map == null) return <String, dynamic>{};
    return map.map((key, value) => MapEntry(key.toString(), value));
  }

  static JamPipeException _explain(Object error, String fallbackTitle) {
    if (error is JamPipeException) return error;

    if (error is MissingPluginException) {
      return const JamPipeException(
        'Módulo nativo indisponível',
        'O JamPipe não conseguiu acessar o módulo nativo do YouTube. '
            'Reinstale o aplicativo e tente novamente.',
      );
    }

    final raw = error is PlatformException
        ? (error.message ?? error.code)
        : error.toString();
    final message = raw.trim().isEmpty ? 'Erro desconhecido.' : raw.trim();
    final lower = message.toLowerCase();

    if ((lower.contains('age') && lower.contains('restrict')) ||
        lower.contains('confirm your age') ||
        lower.contains('age-restricted') ||
        lower.contains('confirmar sua idade') ||
        lower.contains('confirme sua idade')) {
      return const JamPipeException(
        'Vídeo com restrição de idade',
        'O YouTube exige login para este vídeo. O JamPipe não faz login nem usa sua conta.',
      );
    }
    if (lower.contains('sign in to confirm') ||
        lower.contains('not a bot') ||
        lower.contains('não é um bot') ||
        lower.contains('nao e um bot') ||
        lower.contains('robô') ||
        lower.contains('robo') ||
        lower.contains('captcha') ||
        lower.contains('429') ||
        lower.contains('verificação') ||
        lower.contains('limite de solicitações')) {
      return const JamPipeException(
        'O YouTube pediu uma verificação',
        'O YouTube bloqueou esta conexão neste momento. '
            'Tente de novo em alguns minutos ou troque de rede (Wi-Fi ou dados móveis).',
      );
    }
    if (lower.contains('no streaming data') ||
        lower.contains('no video streams') ||
        lower.contains('no audio streams')) {
      return const JamPipeException(
        'Este vídeo não tem formato disponível',
        'O JamPipe não encontrou um formato com vídeo e áudio para este conteúdo. '
            'Tente outro vídeo.',
      );
    }
    if (lower.contains('content not available') ||
        lower.contains('not available') ||
        lower.contains('unavailable') ||
        lower.contains('private video') ||
        lower.contains('has been removed')) {
      return const JamPipeException(
        'Vídeo indisponível',
        'O vídeo pode ser privado, ter sido removido ou não estar disponível na sua região.',
      );
    }
    if (lower.contains('no kiosk found')) {
      return const JamPipeException(
        'Seção indisponível',
        'O YouTube não oferece esta seção na sua região agora. Escolha outra categoria.',
      );
    }
    if (lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('failed to connect') ||
        lower.contains('unable to resolve host') ||
        lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('unknownhost')) {
      return const JamPipeException(
        'Sem conexão com o YouTube',
        'Verifique sua internet e tente novamente.',
      );
    }

    return JamPipeException(fallbackTitle, message);
  }
}
