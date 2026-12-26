import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/video_item.dart';

/// Extrator do YouTube em Dart puro, usado no iOS.
///
/// O NewPipe Extractor é feito em Kotlin (JVM) e só roda no Android. No iOS,
/// o JamPipe fala direto com a mesma API interna do YouTube que o NewPipe usa
/// (InnerTube): busca e seções com o cliente WEB e vídeo com o cliente de
/// óculos VR, que entrega MP4 progressivo (vídeo + áudio) e, quando existe,
/// a playlist HLS que o player nativo do iPhone toca direto.
class YoutubeWeb {
  const YoutubeWeb._();

  static const String _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; rv:91.0) Gecko/20100101 Firefox/91.0';
  static const String _webClientVersion = '2.20260805.01.00';
  static const String _vrClientName = 'ANDROID_VR';
  static const String _vrClientVersion = '1.60.19';
  static const String _vrUserAgent =
      'com.google.android.apps.youtube.vr.oculus/1.60.19 '
      '(Linux; U; Android 12; en_US; Quest 3 Build/SQ3A.220605.009.A1) gzip';

  /// kioskId -> [browseId, params, nome da seção].
  /// São os mesmos identificadores públicos usados pelo NewPipe Extractor.
  static const Map<String, List<String>> _kiosks = <String, List<String>>{
    'live': <String>[
      'UC4R8DWoMoI7CAwX8_LjQHig',
      'EgdsaXZldGFikgEDCKEK',
      'Ao vivo',
    ],
    'trending_gaming': <String>[
      'UCOpNcN46UbXVtpKMrmU4Abg',
      'Egh0cmVuZGluZw%3D%3D',
      'Games',
    ],
    'trending_podcasts_episodes': <String>[
      'FEpodcasts_destination',
      'qgcCCAM%3D',
      'Podcasts',
    ],
  };

  /// Vídeos de uma seção do YouTube (ao vivo, games ou podcasts).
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
  static Future<Map<String, dynamic>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return <String, dynamic>{
        'query': '',
        'items': const <Map<String, dynamic>>[],
      };
    }

    final json = await _postJson(
      'search',
      _webContext(),
      <String, dynamic>{'query': trimmed, 'params': 'EgIQAQ%3D%3D'},
      _webHeaders(),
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
    };
  }

  /// Extrai título, canal, descrição, formatos e vídeos relacionados.
  static Future<Map<String, dynamic>> extract(String url) async {
    final videoId = _videoIdFromUrl(url);
    if (videoId == null) {
      throw Exception('Link do vídeo inválido.');
    }

    final player = await _postJson(
      'player',
      _vrContext(),
      <String, dynamic>{
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      },
      _vrHeaders(),
    );

    final playability = _map(player['playabilityStatus']);
    final state = _text(playability['status']);
    if (state != 'OK') {
      final reason = _text(playability['reason']).trim();
      throw Exception(
        reason.isNotEmpty ? reason : 'Este vídeo não está disponível ($state).',
      );
    }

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
          : 'Vídeo sem título',
      'uploader': _text(details['author']).trim(),
      'views': int.tryParse(_text(details['viewCount'])) ?? 0,
      'duration': int.tryParse(_text(details['lengthSeconds'])) ?? 0,
      'uploadDate': uploadDate,
      'description': _text(details['shortDescription']),
      'thumbnail':
          _bestThumbnail(details['thumbnail']) ??
          'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
      'streams': streams,
      'related': related.map(_itemToMap).toList(growable: false),
    };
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
      title: title.isEmpty ? 'Vídeo sem título' : title,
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
      title: title.isEmpty ? 'Vídeo sem título' : title,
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

  static Map<String, dynamic> _webContext() => <String, dynamic>{
    'client': <String, dynamic>{
      'hl': 'pt',
      'gl': 'BR',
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

  static Map<String, String> _webHeaders() => <String, String>{
    'User-Agent': _webUserAgent,
    'X-Youtube-Client-Name': '1',
    'X-Youtube-Client-Version': _webClientVersion,
    'Origin': 'https://www.youtube.com',
    'Referer': 'https://www.youtube.com/',
  };

  static Map<String, dynamic> _vrContext() => <String, dynamic>{
    'client': <String, dynamic>{
      'clientName': _vrClientName,
      'clientVersion': _vrClientVersion,
      'androidSdkVersion': 32,
      'deviceMake': 'Oculus',
      'deviceModel': 'Quest 3',
      'osName': 'Android',
      'osVersion': '12',
      'hl': 'pt',
      'gl': 'BR',
    },
  };

  static Map<String, String> _vrHeaders() => <String, String>{
    'User-Agent': _vrUserAgent,
    'X-Youtube-Client-Name': '28',
    'X-Youtube-Client-Version': _vrClientVersion,
    'Origin': 'https://www.youtube.com',
  };

  static Future<Map<String, dynamic>> _postJson(
    String endpoint,
    Map<String, dynamic> context,
    Map<String, dynamic> body,
    Map<String, String> headers,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final uri = Uri.parse(
        'https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false',
      );
      final request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 25));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'pt-BR,pt;q=0.9');
      headers.forEach((name, value) => request.headers.set(name, value));
      request.add(utf8.encode(jsonEncode(<String, dynamic>{
        'context': context,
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
        throw Exception(
          'O YouTube pediu uma verificação (limite de solicitações).',
        );
      }
      if (response.statusCode != 200) {
        throw Exception('O YouTube respondeu com erro ${response.statusCode}.');
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw Exception('Resposta inválida do YouTube.');
      }
      return Map<String, dynamic>.from(decoded);
    } finally {
      client.close(force: true);
    }
  }
}
