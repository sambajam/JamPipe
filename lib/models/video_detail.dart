import '../utils/app_strings.dart';
import 'video_item.dart';

/// Um formato de vídeo com áudio que o player consegue abrir diretamente.
class VideoStreamOption {
  const VideoStreamOption({
    required this.url,
    required this.quality,
    required this.format,
    required this.height,
    required this.fps,
    required this.bitrate,
    required this.delivery,
  });

  final String url;
  final String quality;
  final String format;
  final int height;
  final int fps;
  final int bitrate;
  final String delivery;

  bool get isHls => format.toUpperCase() == 'HLS';

  /// Texto curto para o seletor de qualidade, por exemplo "720p • MP4".
  String get label {
    final strings = currentStrings;
    if (isHls) return strings.autoQuality;
    final resolution = height > 0
        ? '${height}p'
        : (quality.trim().isNotEmpty ? quality.trim() : strings.formatVideo);
    const formatNames = <String, String>{
      'MPEG_4': 'MP4',
      'WEBM': 'WEBM',
      'THREEGPP': '3GP',
      'MPEG_TS': 'TS',
    };
    final formatName =
        formatNames[format.toUpperCase()] ?? format.toUpperCase();
    return '$resolution • $formatName';
  }

  factory VideoStreamOption.fromMap(Map<String, dynamic> map) {
    return VideoStreamOption(
      url: (map['url'] as String?) ?? '',
      quality: (map['quality'] as String?) ?? '',
      format: (map['format'] as String?) ?? '',
      height: (map['height'] as num?)?.toInt() ?? 0,
      fps: (map['fps'] as num?)?.toInt() ?? 0,
      bitrate: (map['bitrate'] as num?)?.toInt() ?? 0,
      delivery: (map['delivery'] as String?) ?? '',
    );
  }
}

/// Tudo o que a tela de reprodução precisa para um vídeo.
class VideoDetail {
  const VideoDetail({
    required this.url,
    required this.title,
    required this.uploader,
    required this.views,
    required this.durationSeconds,
    required this.uploadDate,
    required this.description,
    required this.thumbnail,
    required this.streams,
    required this.related,
  });

  final String url;
  final String title;
  final String uploader;
  final int views;
  final int durationSeconds;
  final String uploadDate;
  final String description;
  final String thumbnail;
  final List<VideoStreamOption> streams;
  final List<VideoItem> related;

  factory VideoDetail.fromMap(Map<String, dynamic> map) {
    final rawStreams = map['streams'];
    return VideoDetail(
      url: (map['url'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Vídeo sem título',
      uploader: (map['uploader'] as String?) ?? '',
      views: (map['views'] as num?)?.toInt() ?? 0,
      durationSeconds: (map['duration'] as num?)?.toInt() ?? 0,
      uploadDate: (map['uploadDate'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      thumbnail: (map['thumbnail'] as String?) ?? '',
      streams: rawStreams is List
          ? rawStreams
                .whereType<Map>()
                .map(
                  (item) => VideoStreamOption.fromMap(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const <VideoStreamOption>[],
      related: parseVideoItems(map['related']),
    );
  }
}
