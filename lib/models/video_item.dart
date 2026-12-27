import '../utils/app_strings.dart';

/// Resumo de um vídeo que aparece na tela inicial, na busca ou nos relacionados.
class VideoItem {
  const VideoItem({
    required this.url,
    required this.title,
    required this.uploader,
    required this.thumbnail,
    required this.durationSeconds,
    required this.viewCount,
    required this.uploadDate,
  });

  final String url;
  final String title;
  final String uploader;
  final String thumbnail;
  final int durationSeconds;
  final int viewCount;
  final String uploadDate;

  bool get isLive => durationSeconds < 0;

  factory VideoItem.fromMap(Map<String, dynamic> map) {
    return VideoItem(
      url: (map['url'] as String?) ?? '',
      title: (map['title'] as String?) ?? currentStrings.untitledVideo,
      uploader: (map['uploader'] as String?) ?? '',
      thumbnail: (map['thumbnail'] as String?) ?? '',
      durationSeconds: (map['duration'] as num?)?.toInt() ?? 0,
      viewCount: (map['views'] as num?)?.toInt() ?? 0,
      uploadDate: (map['uploadDate'] as String?) ?? '',
    );
  }
}

/// Uma página de vídeos (seção da tela inicial ou resultado de busca).
///
/// [nextPage] é o marcador da próxima página. Quando é nulo, não há mais
/// conteúdo para carregar.
class HomeFeed {
  const HomeFeed({
    required this.section,
    required this.items,
    this.nextPage,
  });

  final String section;
  final List<VideoItem> items;
  final String? nextPage;

  bool get hasMore => nextPage != null && nextPage!.isNotEmpty;

  factory HomeFeed.fromMap(Map<String, dynamic> map) {
    final next = (map['nextPage'] as String?)?.trim();
    return HomeFeed(
      section: (map['section'] as String?) ?? '',
      items: parseVideoItems(map['items']),
      nextPage: next == null || next.isEmpty ? null : next,
    );
  }
}

List<VideoItem> parseVideoItems(Object? raw) {
  if (raw is! List) return const <VideoItem>[];
  return raw
      .whereType<Map>()
      .map((item) => VideoItem.fromMap(Map<String, dynamic>.from(item)))
      .toList(growable: false);
}
