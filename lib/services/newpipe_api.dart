import 'dart:io';

import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import '../models/video_detail.dart';
import '../models/video_item.dart';
import '../utils/app_strings.dart';
import 'settings_controller.dart';
import 'youtube_web.dart';

/// Erro já explicado para mostrar na interface, no idioma escolhido.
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
      throw _explain(error, currentStrings.errLoadVideosTitle);
    }
  }

  static Future<List<VideoItem>> search(String query) async {
    final page = await searchPage(query);
    return page.items;
  }

  /// Uma página de resultados da busca. Use [page] (o `nextPage` anterior)
  /// para carregar mais vídeos da mesma busca.
  static Future<HomeFeed> searchPage(
    String query, {
    String? page,
    String? section,
    ContentFilters? filters,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return HomeFeed(
        section: section ?? '',
        items: const <VideoItem>[],
      );
    }
    final strings = currentStrings;
    final active = filters ?? SettingsController.instance.filters;
    final effectiveQuery = active.applyToQuery(trimmed, strings);
    final language = active.requestLanguage(strings);
    final region = active.region;
    try {
      final Map<String, dynamic> map;
      if (_useNativeChannel) {
        final result = await _channel.invokeMethod<Map<Object?, Object?>>(
          'search',
          {
            'query': effectiveQuery,
            'page': page,
            'language': language,
            'region': region,
          },
        );
        map = _toStringMap(result);
      } else {
        map = await YoutubeWeb.search(
          effectiveQuery,
          continuation: page,
          hl: language,
          gl: region,
        );
      }
      final feed = HomeFeed.fromMap(map);
      return HomeFeed(
        section: section ?? feed.section,
        items: feed.items,
        nextPage: feed.nextPage,
      );
    } catch (error) {
      throw _explain(error, strings.errSearchVideosTitle);
    }
  }

  /// Vídeos de uma categoria da tela inicial (mesma busca, com paginação).
  static Future<HomeFeed> feed(
    String query, {
    String? page,
    String? section,
    ContentFilters? filters,
  }) => searchPage(query, page: page, section: section, filters: filters);

  static Future<VideoDetail> extract(String url) async {
    final strings = currentStrings;
    try {
      // A extração do vídeo usa sempre o extrator Dart, que tenta vários
      // clientes oficiais (ANDROID_VR, ANDROID, IOS, VISIONOS) e repete pelo
      // IPv4 quando leva o bloqueio "confirme que você não é um robô".
      // O cliente padrão do NewPipe Extractor no Android pedia login
      // ("Sign in to confirm you're not a bot"), então ele não é usado aqui.
      final map = await YoutubeWeb.extract(url);
      final detail = VideoDetail.fromMap(map);
      if (detail.streams.isEmpty) {
        throw JamPipeException(
          strings.errNoFormatTitle,
          strings.errNoFormatDetails,
        );
      }
      return detail;
    } on JamPipeException {
      rethrow;
    } catch (error) {
      throw _explain(error, strings.errOpenVideoTitle);
    }
  }

  static Map<String, dynamic> _toStringMap(Map<Object?, Object?>? map) {
    if (map == null) return <String, dynamic>{};
    return map.map((key, value) => MapEntry(key.toString(), value));
  }

  static JamPipeException _explain(Object error, String fallbackTitle) {
    if (error is JamPipeException) return error;

    final strings = currentStrings;

    if (error is MissingPluginException) {
      return JamPipeException(
        strings.errModuleTitle,
        strings.errModuleDetails,
      );
    }

    final raw = error is PlatformException
        ? (error.message ?? error.code)
        : error.toString();
    final message = raw.trim().isEmpty ? strings.errUnknown : raw.trim();
    final lower = message.toLowerCase();

    if ((lower.contains('age') && lower.contains('restrict')) ||
        lower.contains('confirm your age') ||
        lower.contains('age-restricted') ||
        lower.contains('confirmar sua idade') ||
        lower.contains('confirme sua idade')) {
      return JamPipeException(strings.errAgeTitle, strings.errAgeDetails);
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
      return JamPipeException(strings.errBotTitle, strings.errBotDetails);
    }
    if (lower.contains('no streaming data') ||
        lower.contains('no video streams') ||
        lower.contains('no audio streams')) {
      return JamPipeException(
        strings.errNoStreamTitle,
        strings.errNoStreamDetails,
      );
    }
    if (lower.contains('content not available') ||
        lower.contains('not available') ||
        lower.contains('unavailable') ||
        lower.contains('private video') ||
        lower.contains('has been removed') ||
        lower.contains('em seu país') ||
        lower.contains('in your country') ||
        lower.contains('país pelo usuário') ||
        lower.contains('country by the user')) {
      return JamPipeException(
        strings.errUnavailableTitle,
        strings.errUnavailableDetails,
      );
    }
    if (lower.contains('no kiosk found')) {
      return JamPipeException(
        strings.errSectionTitle,
        strings.errSectionDetails,
      );
    }
    if (lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('failed to connect') ||
        lower.contains('unable to resolve host') ||
        lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('unknownhost')) {
      return JamPipeException(strings.errNetworkTitle, strings.errNetworkDetails);
    }

    return JamPipeException(fallbackTitle, message);
  }
}
