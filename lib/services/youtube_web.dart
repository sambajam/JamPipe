import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/video_item.dart';
import '../utils/app_strings.dart';

/// Extrator do YouTube em Dart puro, usado no iOS e na extração do vídeo.
///
/// O NewPipe Extractor é feito em Kotlin (JVM) e só roda no Android. O JamPipe
/// fala direto com a mesma API interna do YouTube que o NewPipe usa
/// (InnerTube): busca e seções com o cliente WEB e vídeo com vários clientes
/// oficiais (ANDROID_VR, ANDROID, IOS, VISIONOS), que entregam MP4 progressivo
/// (vídeo + áudio) ou a playlist HLS que o player nativo toca direto.
/// Família de endereços de rede usada para falar com o YouTube.
///
/// No celular o bloqueio "confirme que você não é um robô" costuma valer só
/// para uma família (muitas vezes o IPv6). Por isso o JamPipe repete o pedido
/// pelo IPv4 quando leva esse bloqueio.
enum _IpFamily { any, ipv4 }

class _HttpStatusException implements Exception {
  const _HttpStatusException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Um cliente do aplicativo oficial do YouTube (InnerTube) usado na extração.
class _InnerTubeClient {
  const _InnerTubeClient({
    required this.id,
    required this.number,
    required this.version,
    required this.userAgent,
    required this.client,
  });

  final String id;
  final int number;
  final String version;
  final String userAgent;
  final Map<String, Object> client;

  Map<String, dynamic> context() => <String, dynamic>{
    'client': <String, dynamic>{...client, 'hl': 'pt', 'gl': 'BR'},
  };

  Map<String, String> headers() => <String, String>{
    'User-Agent': userAgent,
    'X-Youtube-Client-Name': '$number',
    'X-Youtube-Client-Version': version,
    'Origin': 'https://www.youtube.com',
  };
}

class YoutubeWeb {
  const YoutubeWeb._();

  /// Chave pública do app web do YouTube (a mesma usada pelo NewPipe e yt-dlp).
  static const String _apiKey = 'AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8';

  /// Id de visitante da sessão (visitorData).
  ///
  /// O YouTube responde `LOGIN_REQUIRED` ("confirme que você não é um robô")
  /// a pedidos de player sem este id. Por isso o JamPipe pega um no começo e
  /// manda em todos os pedidos.
  static String? _visitorData;

  static const String _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; rv:91.0) Gecko/20100101 Firefox/91.0';
  static const String _webClientVersion = '2.20260805.01.00';

  /// Clientes tentados na extração do vídeo, em ordem.
  ///
  /// ANDROID_VR e ANDROID devolvem MP4 progressivo (360p, itag 18). IOS e
  /// VISIONOS devolvem HLS adaptativo. Se um deles receber o bloqueio de robô
  /// ou uma resposta de erro, o JamPipe tenta o próximo.
  static const List<_InnerTubeClient> _playerClients = <_InnerTubeClient>[
    _InnerTubeClient(
      id: 'ANDROID_VR',
      number: 28,
      version: '1.60.19',
      userAgent:
          'com.google.android.apps.youtube.vr.oculus/1.60.19 '
          '(Linux; U; Android 12; en_US; Quest 3 Build/SQ3A.220605.009.A1) gzip',
      client: <String, Object>{
        'clientName': 'ANDROID_VR',
        'clientVersion': '1.60.19',
        'androidSdkVersion': 32,
        'deviceMake': 'Oculus',
        'deviceModel': 'Quest 3',
        'osName': 'Android',
        'osVersion': '12',
      },
    ),
    _InnerTubeClient(
      id: 'ANDROID',
      number: 3,
      version: '21.26.364',
      userAgent:
          'com.google.android.youtube/21.26.364 (Linux; U; Android 11) gzip',
      client: <String, Object>{
        'clientName': 'ANDROID',
        'clientVersion': '21.26.364',
        'androidSdkVersion': 30,
        'osName': 'Android',
        'osVersion': '11',
      },
    ),
    _InnerTubeClient(
      id: 'IOS',
      number: 5,
      version: '21.26.4',
      userAgent:
          'com.google.ios.youtube/21.26.4 '
          '(iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
      client: <String, Object>{
        'clientName': 'IOS',
        'clientVersion': '21.26.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.3.2.22D82',
      },
    ),
    _InnerTubeClient(
      id: 'VISIONOS',
      number: 101,
      version: '1.02',
      userAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
      client: <String, Object>{
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
      },
    ),
  ];

  /// kioskId -> [browseId, params, nome da seção].
  /// São os mesmos identificadores públicos usados pelo NewPipe Extractor.
  static const Map<String, List<String>> _kiosks = <String, List<String>>{
    'live': <String>[
      'UC4R8DWoMoI7CAwX8_LjQHig',
      'EgdsaXZldGFikgEDCKEK',
      'Ao vivo',
    ],
    'trending_podcasts_episodes': <String>[
      'FEpodcasts_destination',
      'qgcCCAM%3D',
      'Podcasts',
    ],
  };

  /// Vídeos de uma seção do YouTube (ao vivo ou podcasts).
  static Future<Map<String, dynamic>> home(String kioskId) async {
    final kiosk = _kiosks[kioskId] ?? _kiosks['live']!;
    final json = await _postJson(
      'browse',
      _webContext(),
      <String, dynamic>{'browseId': kiosk[0], 'params': kiosk[1]},
      _webHeaders(),
    );

    final items = <VideoItem>[];
    final seen = <String>{};
    for (final renderer in _collect(json, const <String>{
      'videoRenderer',
      'gridVideoRenderer',
    })) {
      final item = _itemFromRenderer(renderer);
      if (item != null && seen.add(item.url)) items.add(item);
    }
    return <String, dynamic>{
      'section': kiosk[2],
      'items': items.map(_itemToMap).toList(growable: false),
    };
  }

  /// Busca somente vídeos, sem canais, playlists ou anúncios.
  ///
  /// Com [continuation] (o `nextPage` da página anterior), carrega a próxima
  /// página da mesma busca. O resultado traz `nextPage` para continuar.
  static Future<Map<String, dynamic>> search(
    String query, {
    String? continuation,
    String hl = 'pt',
    String gl = 'BR',
  }) async {
    final trimmed = query.trim();
    final page = continuation?.trim() ?? '';
    if (trimmed.isEmpty && page.isEmpty) {
      return <String, dynamic>{
        'query': '',
        'items': const <Map<String, dynamic>>[],
        'nextPage': null,
      };
    }

    final json = await _postJson(
      'search',
      _webContext(hl: hl, gl: gl),
      page.isNotEmpty
          ? <String, dynamic>{'continuation': page}
          : <String, dynamic>{'query': trimmed, 'params': 'EgIQAQ%3D%3D'},
      _webHeaders(hl: hl),
    );

    final items = <VideoItem>[];
    final seen = <String>{};
    for (final renderer in _collect(json, const <String>{'videoRenderer'})) {
      final item = _itemFromRenderer(renderer);
      if (item != null && seen.add(item.url)) items.add(item);
    }
    return <String, dynamic>{
      'query': trimmed,
      'items': items.map(_itemToMap).toList(growable: false),
      'nextPage': _continuationToken(json),
    };
  }

  /// Primeiro marcador de continuação da resposta (próxima página).
  static String? _continuationToken(Map<String, dynamic> json) {
    for (final command in _collect(json, const <String>{'continuationCommand'})) {
      final token = _text(command['token']).trim();
      if (token.isNotEmpty) return token;
    }
    return null;
  }

  /// Extrai título, canal, descrição, formatos e vídeos relacionados.
  static Future<Map<String, dynamic>> extract(String url) async {
    final videoId = _videoIdFromUrl(url);
    if (videoId == null) {
      throw Exception('Link do vídeo inválido.');
    }

    final player = await _fetchPlayer(videoId);

    final details = _map(player['videoDetails']);
    final streaming = _map(player['streamingData']);
    final streams = <Map<String, dynamic>>[];

    // HLS toca direto no player nativo do iPhone (AVPlayer), com qualidade
    // adaptativa, quando o YouTube oferece a playlist.
    final hls = streaming['hlsManifestUrl'];
    if (hls is String && hls.isNotEmpty) {
      streams.add(<String, dynamic>{
        'url': hls,
        'quality': 'Automático',
        'format': 'HLS',
        'height': 0,
        'fps': 0,
        'bitrate': 0,
        'delivery': 'HLS',
      });
    }

    // Formatos progressivos já têm vídeo e áudio numa única URL.
    final formats = streaming['formats'];
    if (formats is List) {
      final progressive = <Map<String, dynamic>>[];
      for (final raw in formats) {
        final format = _map(raw);
        final streamUrl = format['url'];
        final mime = _text(format['mimeType']);
        if (streamUrl is! String || streamUrl.isEmpty) continue;
        if (mime.startsWith('audio/')) continue;

        final height =
            (format['height'] as num?)?.toInt() ??
            int.tryParse(
              RegExp(r'(\d{3,4})p').firstMatch(_text(format['qualityLabel']))?.group(1) ??
                  '',
            ) ??
            0;
        final quality = _text(format['qualityLabel']).trim();
        final mimeLower = mime.toLowerCase();
        final formatName = mimeLower.contains('webm')
            ? 'WEBM'
            : (mimeLower.contains('mp4') ? 'MPEG_4' : 'UNKNOWN');

        progressive.add(<String, dynamic>{
          'url': streamUrl,
          'quality': quality.isNotEmpty ? quality : '${height}p',
          'format': formatName,
          'height': height,
          'fps': (format['fps'] as num?)?.toInt() ?? 0,
          'bitrate': (format['bitrate'] as num?)?.toInt() ?? 0,
          'delivery': 'PROGRESSIVE_HTTP',
        });
      }
      progressive.sort(
        (a, b) => (b['height'] as int).compareTo(a['height'] as int),
      );
      final seen = <String>{};
      for (final option in progressive) {
        if (seen.add('${option['height']}-${option['format']}')) {
          streams.add(option);
        }
      }
    }

    if (streams.isEmpty) {
      throw Exception('No streaming data found for this video.');
    }

    // Transmissão ao vivo: o YouTube manda lengthSeconds = 0 e isLive = true.
    // O app mostra "AO VIVO" quando a duração é negativa.
    final rawDuration = int.tryParse(_text(details['lengthSeconds'])) ?? 0;
    final live =
        details['isLive'] == true ||
        (details['isLiveContent'] == true && rawDuration <= 0);
    final duration = live && rawDuration <= 0 ? -1 : rawDuration;

    final related = await _related(videoId);
    final microformat = _map(
      _map(player['microformat'])['playerMicroformatRenderer'],
    );
    final uploadDate = _formatDate(
      _text(microformat['uploadDate']).isNotEmpty
          ? _text(microformat['uploadDate'])
          : _text(microformat['publishDate']),
    );

    return <String, dynamic>{
      'url': 'https://www.youtube.com/watch?v=$videoId',
      'title': _text(details['title']).trim().isNotEmpty
          ? _text(details['title']).trim()
          : currentStrings.untitledVideo,
      'uploader': _text(details['author']).trim(),
      'views': int.tryParse(_text(details['viewCount'])) ?? 0,
      'duration': duration,
      'uploadDate': uploadDate,
      'description': _text(details['shortDescription']),
      'thumbnail':
          _bestThumbnail(details['thumbnail']) ??
          'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
      'streams': streams,
      'related': related.map(_itemToMap).toList(growable: false),
    };
  }

  /// Pede os dados do vídeo ao YouTube, tentando vários clientes oficiais.
  ///
  /// Antes de tudo o JamPipe pega um visitorData (se ainda não tem). Depois
  /// tenta cada cliente na rede do aparelho. Se todos levarem o bloqueio
  /// "confirme que você não é um robô", repete a lista só pelo IPv4, porque
  /// o bloqueio costuma valer só para uma família de endereço.
  static Future<Map<String, dynamic>> _fetchPlayer(String videoId) async {
    final body = <String, dynamic>{
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    };
    var botBlocked = false;
    var emptyOk = false;
    Object? hardError;
    Object? lastError;

    await _ensureVisitorData();

    for (final family in const <_IpFamily>[_IpFamily.any, _IpFamily.ipv4]) {
      if (family == _IpFamily.ipv4) {
        if (!botBlocked) break;
        await _ensureVisitorData(family: family);
      }
      for (final client in _playerClients) {
        var retriedWithFreshVisitor = false;
        while (true) {
          final visitorBefore = _visitorData;
          final Map<String, dynamic> player;
          try {
            player = await _postJson(
              'player',
              client.context(),
              body,
              client.headers(),
              family: family,
            );
          } on _HttpStatusException catch (error) {
            lastError = Exception(error.message);
            break;
          } catch (error) {
            if (family == _IpFamily.ipv4) {
              // Sem rota IPv4 (por exemplo, rede só IPv6): tenta o próximo
              // cliente.
              lastError = error;
              break;
            }
            rethrow;
          }

          final playability = _map(player['playabilityStatus']);
          final state = _text(playability['status']);
          final reason = _text(playability['reason']).trim();

          if (state == 'OK') {
            // Só aceita a resposta se ela trouxer um formato que o player toca.
            // Em transmissões ao vivo, por exemplo, o cliente IOS devolve só
            // adaptiveFormats sem URL (ou sem HLS), e o app antes ficava com
            // esse cliente e mostrava "sem formato disponível". Nesse caso
            // tenta o próximo cliente, que pode entregar o HLS.
            if (_hasUsableStreams(_map(player['streamingData']))) return player;
            emptyOk = true;
            break;
          }
          if (_isBotCheck(reason)) {
            botBlocked = true;
            // O YouTube às vezes devolve um visitorData novo junto com a
            // recusa. Tenta este cliente mais uma vez com o id novo.
            final fresh = _visitorData;
            if (!retriedWithFreshVisitor &&
                fresh != null &&
                fresh.isNotEmpty &&
                fresh != visitorBefore) {
              retriedWithFreshVisitor = true;
              continue;
            }
            break;
          }
          // Vídeo indisponível, com idade, privado etc.: guarda o motivo e
          // tenta outro cliente, porque alguns recusam vídeos infantis.
          hardError ??= Exception(
            reason.isNotEmpty
                ? reason
                : 'Este vídeo não está disponível ($state).',
          );
          break;
        }
      }
    }

    if (botBlocked) {
      throw Exception(
        'O YouTube pediu uma verificação para esta conexão '
        '(confirme que você não é um robô).',
      );
    }
    if (hardError != null) throw hardError;
    if (emptyOk) throw Exception('No streaming data found for this video.');
    throw lastError ??
        Exception('Não foi possível falar com o YouTube agora.');
  }

  /// Pega um visitorData do YouTube, se o app ainda não tiver um.
  ///
  /// Sem este id o player costuma responder "confirme que você não é um
  /// robô". Se a chamada falhar, o app segue sem o id e ainda tenta os
  /// clientes.
  static Future<void> _ensureVisitorData({
    _IpFamily family = _IpFamily.any,
  }) async {
    if (_visitorData != null && _visitorData!.isNotEmpty) return;
    try {
      await _postJson(
        'visitor_id',
        _webContext(),
        const <String, dynamic>{},
        _webHeaders(),
        family: family,
        query: const <String, String>{'key': _apiKey},
      );
    } catch (_) {
      // Sem visitorData: os pedidos ainda são feitos, sem o id.
    }
  }

  /// A resposta tem HLS ou algum MP4 progressivo com URL.
  static bool _hasUsableStreams(Map<String, dynamic> streaming) {
    final hls = streaming['hlsManifestUrl'];
    if (hls is String && hls.trim().isNotEmpty) return true;
    final formats = streaming['formats'];
    if (formats is List) {
      for (final raw in formats) {
        final format = _map(raw);
        final url = format['url'];
        final mime = _text(format['mimeType']);
        if (url is String && url.trim().isNotEmpty && !mime.startsWith('audio/')) {
          return true;
        }
      }
    }
    return false;
  }

  /// O YouTube respondeu com o bloqueio "confirme que você não é um robô".
  static bool _isBotCheck(String reason) {
    final lower = reason.toLowerCase();
    return lower.contains('not a bot') ||
        lower.contains('não é um bot') ||
        lower.contains('nao e um bot') ||
        lower.contains('robô') ||
        lower.contains('robo') ||
        lower.contains('captcha');
  }

  /// Próximos vídeos (relacionados), sem bloquear a reprodução se falhar.
  static Future<List<VideoItem>> _related(String videoId) async {
    try {
      final json = await _postJson(
        'next',
        _webContext(),
        <String, dynamic>{'videoId': videoId},
        _webHeaders(),
      );
      final items = <VideoItem>[];
      final seen = <String>{videoId};

      for (final renderer in _collect(json, const <String>{'videoRenderer'})) {
        final item = _itemFromRenderer(renderer);
        if (item != null && seen.add(item.url)) items.add(item);
      }
      for (final lockup in _collect(json, const <String>{'lockupViewModel'})) {
        final item = _itemFromLockup(lockup);
        if (item != null && seen.add(item.url)) items.add(item);
      }
      return items.take(20).toList(growable: false);
    } catch (_) {
      return const <VideoItem>[];
    }
  }

  // ---------------------------------------------------------------------------
  // Leitura dos dados do YouTube
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _itemToMap(VideoItem item) =>
      <String, dynamic>{
        'url': item.url,
        'title': item.title,
        'uploader': item.uploader,
        'thumbnail': item.thumbnail,
        'duration': item.durationSeconds,
        'views': item.viewCount,
        'uploadDate': item.uploadDate,
      };

  static VideoItem? _itemFromRenderer(Map<String, dynamic> renderer) {
    final id = _text(renderer['videoId']).trim();
    if (id.isEmpty) return null;

    final title = _text(renderer['title']).trim();
    var uploader = _text(renderer['ownerText']).trim();
    if (uploader.isEmpty) uploader = _text(renderer['longBylineText']).trim();
    if (uploader.isEmpty) uploader = _text(renderer['shortBylineText']).trim();

    var duration = -1;
    final length = _text(renderer['lengthText']).trim();
    if (length.isNotEmpty) {
      duration = _parseClock(length);
    } else {
      final overlays = renderer['thumbnailOverlays'];
      if (overlays is List) {
        for (final rawOverlay in overlays) {
          final status = _map(
            _map(rawOverlay)['thumbnailOverlayTimeStatusRenderer'],
          );
          final style = _text(status['style']);
          if (style == 'LIVE' || style == 'UPCOMING') {
            duration = -1;
            break;
          }
          final parsed = _parseClock(_text(status['text']));
          if (parsed > 0) {
            duration = parsed;
            break;
          }
        }
      }
    }

    return VideoItem(
      url: 'https://www.youtube.com/watch?v=$id',
      title: title.isEmpty ? currentStrings.untitledVideo : title,
      uploader: uploader,
      thumbnail:
          _bestThumbnail(renderer['thumbnail']) ??
          'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      durationSeconds: duration,
      viewCount: _parseCount(_text(renderer['viewCountText'])),
      uploadDate: _text(renderer['publishedTimeText']).trim(),
    );
  }

  /// Formato novo dos relacionados (lockupViewModel).
  static VideoItem? _itemFromLockup(Map<String, dynamic> lockup) {
    if (_text(lockup['contentType']) != 'LOCKUP_CONTENT_TYPE_VIDEO') {
      return null;
    }
    final id = _text(lockup['contentId']).trim();
    if (id.isEmpty) return null;

    final metadata = _map(
      _map(lockup['metadata'])['lockupMetadataViewModel'],
    );
    final title = _text(metadata['title']).trim();
    final contentMetadata = _map(
      _map(metadata['metadata'])['contentMetadataViewModel'],
    );
    final rows = contentMetadata['metadataRows'];
    final parts = <String>[];
    if (rows is List) {
      for (final row in rows) {
        final rowParts = _map(row)['metadataParts'];
        if (rowParts is List) {
          for (final part in rowParts) {
            final text = _text(_map(part)['text']).trim();
            if (text.isNotEmpty) parts.add(text);
          }
        }
      }
    }
    final uploader = parts.isNotEmpty ? parts.removeAt(0) : '';
    var views = 0;
    var published = '';
    for (final part in parts) {
      final lower = part.toLowerCase();
      final looksLikeDate =
          lower.startsWith('há ') ||
          lower.contains('atrás') ||
          lower.contains('streamed') ||
          lower.contains('transmitido') ||
          lower.contains('premiered') ||
          lower.contains('estreou');
      if (looksLikeDate) {
        if (published.isEmpty) published = part;
      } else if (views == 0) {
        views = _parseCount(part);
      }
    }

    final thumbnailVm = _map(
      _map(lockup['contentImage'])['thumbnailViewModel'],
    );
    final sources = _map(thumbnailVm['image'])['sources'];
    final image = sources is List
        ? _bestThumbnail(<String, dynamic>{'thumbnails': sources})
        : null;

    var duration = -1;
    final overlays = thumbnailVm['overlays'];
    if (overlays is List) {
      for (final rawOverlay in overlays) {
        final bottom = _map(
          _map(rawOverlay)['thumbnailBottomOverlayViewModel'],
        );
        final badges = bottom['badges'];
        if (badges is! List) continue;
        for (final rawBadge in badges) {
          final badge = _map(
            _map(rawBadge)['thumbnailBadgeViewModel'],
          );
          final style = _text(badge['badgeStyle']);
          if (style.contains('LIVE')) {
            duration = -1;
            break;
          }
          final parsed = _parseClock(_text(badge['text']));
          if (parsed > 0) {
            duration = parsed;
            break;
          }
        }
        if (duration > 0) break;
      }
    }

    return VideoItem(
      url: 'https://www.youtube.com/watch?v=$id',
      title: title.isEmpty ? currentStrings.untitledVideo : title,
      uploader: uploader,
      thumbnail: image ?? 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      durationSeconds: duration,
      viewCount: views,
      uploadDate: published,
    );
  }

  /// Percorre o JSON e devolve todos os mapas guardados sob as chaves dadas.
  static List<Map<String, dynamic>> _collect(Object? node, Set<String> keys) {
    final found = <Map<String, dynamic>>[];
    void walk(Object? current) {
      if (current is Map) {
        for (final entry in current.entries) {
          final value = entry.value;
          if (keys.contains(entry.key.toString()) && value is Map) {
            found.add(Map<String, dynamic>.from(value));
          }
          walk(value);
        }
      } else if (current is List) {
        for (final item in current) {
          walk(item);
        }
      }
    }

    walk(node);
    return found;
  }

  static Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  static String _text(Object? node) {
    if (node is String) return node;
    if (node is Map) {
      final simple = node['simpleText'];
      if (simple is String) return simple;
      final content = node['content'];
      if (content is String) return content;
      final runs = node['runs'];
      if (runs is List) {
        return runs
            .map(
              (run) =>
                  run is Map && run['text'] is String ? run['text'] as String : '',
            )
            .join();
      }
    }
    return '';
  }

  static String? _bestThumbnail(Object? thumbnail) {
    final list = _map(thumbnail)['thumbnails'];
    if (list is! List || list.isEmpty) return null;
    String? best;
    var bestDistance = 1 << 30;
    for (final entry in list) {
      final map = _map(entry);
      final url = map['url'];
      if (url is! String || url.isEmpty) continue;
      final width = (map['width'] as num?)?.toInt() ?? 0;
      final height = (map['height'] as num?)?.toInt() ?? 0;
      if (width > 0 && height > 0 && width < height) continue;
      final distance = width > 0 ? (width - 640).abs() : 1 << 29;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = url;
      }
    }
    return best;
  }

  static int _parseClock(String text) {
    final match = RegExp(r'(\d+(?::\d+){1,2})').firstMatch(text);
    if (match == null) return 0;
    var seconds = 0;
    for (final part in match.group(1)!.split(':')) {
      seconds = seconds * 60 + (int.tryParse(part) ?? 0);
    }
    return seconds;
  }

  static int _parseCount(String raw) {
    final text = raw
        .toLowerCase()
        .replaceAll('\u00a0', ' ')
        .replaceAll('\u202f', ' ');
    final match = RegExp(
      r'([\d.,]+)\s*(milh(?:ão|ões)|bilh(?:ão|ões)|mil|mi|bi)?',
    ).firstMatch(text);
    if (match == null) return 0;
    final unit = match.group(2);
    var number = match.group(1)!;
    var multiplier = 1.0;
    if (unit != null) {
      if (unit.startsWith('milh')) {
        multiplier = 1000000;
      } else if (unit == 'mil') {
        multiplier = 1000;
      } else if (unit == 'mi') {
        multiplier = 1000000;
      } else if (unit == 'bi' || unit.startsWith('bilh')) {
        multiplier = 1000000000;
      }
      number = number.replaceAll('.', '').replaceAll(',', '.');
    } else {
      number = number.replaceAll(RegExp(r'[^\d]'), '');
    }
    final value = double.tryParse(number);
    if (value == null) return 0;
    return (value * multiplier).round();
  }

  static String _formatDate(String raw) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw.trim());
    if (match == null) return raw.trim();
    return '${match.group(3)}/${match.group(2)}/${match.group(1)}';
  }

  static String? _videoIdFromUrl(String url) {
    final trimmed = url.trim();
    if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(trimmed)) return trimmed;
    final match = RegExp(
      r'(?:v=|youtu\.be/|/shorts/|/embed/|/live/|/v/)([A-Za-z0-9_-]{11})',
    ).firstMatch(trimmed);
    return match?.group(1);
  }

  // ---------------------------------------------------------------------------
  // Comunicação com o YouTube
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> _webContext({
    String hl = 'pt',
    String gl = 'BR',
  }) => <String, dynamic>{
    'client': <String, dynamic>{
      'hl': hl,
      'gl': gl,
      'clientName': 'WEB',
      'clientVersion': _webClientVersion,
      'originalUrl': 'https://www.youtube.com',
      'platform': 'DESKTOP',
      'utcOffsetMinutes': 0,
    },
    'request': <String, dynamic>{
      'internalExperimentFlags': <Object>[],
      'useSsl': true,
    },
    'user': <String, dynamic>{'lockedSafetyMode': false},
  };

  static Map<String, String> _webHeaders({String hl = 'pt'}) => <String, String>{
    'User-Agent': _webUserAgent,
    'X-Youtube-Client-Name': '1',
    'X-Youtube-Client-Version': _webClientVersion,
    'Origin': 'https://www.youtube.com',
    'Referer': 'https://www.youtube.com/',
    'Accept-Language': _acceptLanguage(hl),
  };

  static String _acceptLanguage(String hl) {
    switch (hl) {
      case 'pt':
        return 'pt-BR,pt;q=0.9';
      case 'en':
        return 'en-US,en;q=0.9';
      default:
        return '$hl;q=0.9';
    }
  }

  /// Abre a conexão somente com endereços IPv4 (sem IPv6).
  ///
  /// O `connectionFactory` do `HttpClient` não faz o TLS sozinho: a conexão
  /// segura (HTTPS) é feita aqui, com o nome do servidor para o SNI e para a
  /// validação do certificado.
  static Future<ConnectionTask<Socket>> _ipv4ConnectionFactory(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async {
    final addresses = await InternetAddress.lookup(
      uri.host,
      type: InternetAddressType.IPv4,
    );
    if (addresses.isEmpty) {
      throw SocketException('Sem endereço IPv4 para ${uri.host}');
    }
    final raw = await Socket.startConnect(addresses.first, uri.port);
    if (uri.scheme != 'https') {
      return ConnectionTask.fromSocket(raw.socket, raw.cancel);
    }
    final secure = raw.socket.then<Socket>(
      (socket) => SecureSocket.secure(socket, host: uri.host),
    );
    return ConnectionTask.fromSocket<Socket>(secure, raw.cancel);
  }

  static Future<Map<String, dynamic>> _postJson(
    String endpoint,
    Map<String, dynamic> context,
    Map<String, dynamic> body,
    Map<String, String> headers, {
    _IpFamily family = _IpFamily.any,
    Map<String, String>? query,
  }) async {
    final visitor = _visitorData;
    final outContext = Map<String, dynamic>.from(context);
    final contextClient = outContext['client'];
    if (visitor != null && visitor.isNotEmpty && contextClient is Map) {
      outContext['client'] = <String, dynamic>{
        ...Map<String, dynamic>.from(contextClient),
        'visitorData': visitor,
      };
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    if (family == _IpFamily.ipv4) {
      client.connectionFactory = _ipv4ConnectionFactory;
    }
    try {
      final uri = Uri.parse(
        'https://www.youtube.com/youtubei/v1/$endpoint',
      ).replace(
        queryParameters: <String, String>{
          'prettyPrint': 'false',
          ...?query,
        },
      );
      final request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      final acceptLanguage =
          headers['Accept-Language'] ?? 'pt-BR,pt;q=0.9';
      request.headers.set(HttpHeaders.acceptLanguageHeader, acceptLanguage);
      headers.forEach((name, value) => request.headers.set(name, value));
      if (visitor != null && visitor.isNotEmpty) {
        request.headers.set('X-Goog-Visitor-Id', visitor);
      }
      request.add(utf8.encode(jsonEncode(<String, dynamic>{
        'context': outContext,
        ...body,
      })));

      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      final raw = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 429) {
        throw const _HttpStatusException(
          429,
          'O YouTube pediu uma verificação (limite de solicitações).',
        );
      }
      if (response.statusCode != 200) {
        throw _HttpStatusException(
          response.statusCode,
          'O YouTube respondeu com erro ${response.statusCode}.',
        );
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw Exception('Resposta inválida do YouTube.');
      }
      final result = Map<String, dynamic>.from(decoded);
      // Guarda o visitorData que o YouTube mandou (a sessão continua a mesma).
      final freshVisitor = _text(
        _map(result['responseContext'])['visitorData'],
      ).trim();
      if (freshVisitor.isNotEmpty) _visitorData = freshVisitor;
      return result;
    } finally {
      client.close(force: true);
    }
  }
}
