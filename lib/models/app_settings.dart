import '../utils/app_strings.dart';

/// Filtros aplicados às abas da tela inicial e à busca.
///
/// A região e o idioma do conteúdo vão no contexto dos pedidos ao YouTube.
/// O gênero e o ano entram como palavras na consulta, porque o YouTube não
/// oferece um filtro direto por gênero ou por um ano específico.
class ContentFilters {
  const ContentFilters({
    this.region = 'BR',
    this.contentLanguage = '',
    this.genre = '',
    this.year = '',
  });

  /// Código do país usado como região do YouTube (por exemplo, BR ou US).
  final String region;

  /// Idioma dos vídeos (pt, en...). Vazio usa o idioma do aplicativo.
  final String contentLanguage;

  /// Chave do gênero escolhido. Vazio não filtra.
  final String genre;

  /// Ano desejado (por exemplo, 2025). Vazio não filtra.
  final String year;

  bool get isActive =>
      region != 'BR' ||
      contentLanguage.isNotEmpty ||
      genre.isNotEmpty ||
      year.isNotEmpty;

  /// Idioma usado nos pedidos ao YouTube.
  String requestLanguage(AppStrings strings) =>
      contentLanguage.isNotEmpty ? contentLanguage : (strings.isPt ? 'pt' : 'en');

  /// Consulta final enviada ao YouTube, com gênero e ano quando existem.
  String applyToQuery(String rawQuery, AppStrings strings) {
    final parts = <String>[];
    final trimmed = rawQuery.trim();
    if (trimmed.isNotEmpty) parts.add(trimmed);
    final term = strings.genreTerm(genre);
    if (term.isNotEmpty) parts.add(term);
    if (year.trim().isNotEmpty) parts.add(year.trim());
    return parts.join(' ');
  }

  ContentFilters copyWith({
    String? region,
    String? contentLanguage,
    String? genre,
    String? year,
  }) {
    return ContentFilters(
      region: region ?? this.region,
      contentLanguage: contentLanguage ?? this.contentLanguage,
      genre: genre ?? this.genre,
      year: year ?? this.year,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'region': region,
    'contentLanguage': contentLanguage,
    'genre': genre,
    'year': year,
  };

  factory ContentFilters.fromJson(Map<String, dynamic> map) {
    return ContentFilters(
      region:
          (map['region'] as String?) ??
          (map['regiao'] as String?) ??
          'BR',
      contentLanguage:
          (map['contentLanguage'] as String?) ??
          (map['content_language'] as String?) ??
          '',
      genre: (map['genre'] as String?) ?? '',
      year: (map['year'] as String?)?.toString() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ContentFilters &&
      other.region == region &&
      other.contentLanguage == contentLanguage &&
      other.genre == genre &&
      other.year == year;

  @override
  int get hashCode => Object.hash(region, contentLanguage, genre, year);
}

/// Preferências do aplicativo: idioma da interface e filtros de conteúdo.
class AppSettings {
  const AppSettings({
    this.language = AppLanguage.pt,
    this.filters = const ContentFilters(),
  });

  final AppLanguage language;
  final ContentFilters filters;

  AppSettings copyWith({AppLanguage? language, ContentFilters? filters}) {
    return AppSettings(
      language: language ?? this.language,
      filters: filters ?? this.filters,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'language': language.name,
    'filters': filters.toJson(),
  };

  factory AppSettings.fromJson(Map<String, dynamic> map) {
    final rawLanguage = (map['language'] as String?)?.toLowerCase();
    final rawFilters = map['filters'];
    return AppSettings(
      language: rawLanguage == 'en' ? AppLanguage.en : AppLanguage.pt,
      filters: rawFilters is Map
          ? ContentFilters.fromJson(Map<String, dynamic>.from(rawFilters))
          : const ContentFilters(),
    );
  }
}
