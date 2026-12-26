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
      title: (map['title'] as String?) ?? 'Vídeo sem título',
      uploader: (map['uploader'] as String?) ?? '',
      thumbnail: (map['thumbnail'] as String?) ?? '',
      durationSeconds: (map['duration'] as num?)?.toInt() ?? 0,
      viewCount: (map['views'] as num?)?.toInt() ?? 0,
      uploadDate: (map['uploadDate'] as String?) ?? '',
    );
  }
}

/// Uma seção da tela inicial (ao vivo, música, games...).
class HomeFeed {
  const HomeFeed({required this.section, required this.items});

  final String section;
  final List<VideoItem> items;

  factory HomeFeed.fromMap(Map<String, dynamic> map) {
    return HomeFeed(
      section: (map['section'] as String?) ?? '',
      items: parseVideoItems(map['items']),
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
