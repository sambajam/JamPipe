/// Idioma da interface do aplicativo.
enum AppLanguage { pt, en }

/// Idioma usado agora pelos formatadores, modelos e mensagens de erro.
///
/// O [SettingsController] atualiza este valor quando o idioma muda. O valor
/// inicial é português para manter o comportamento padrão do JamPipe.
AppLanguage currentAppLanguage = AppLanguage.pt;

AppStrings get currentStrings => AppStrings(currentAppLanguage);

/// Textos da interface nos idiomas suportados (português e inglês).
class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get isPt => language == AppLanguage.pt;

  String _t(String pt, String en) => isPt ? pt : en;

  // Abas da tela inicial.
  String get tabLive => _t('Ao vivo', 'Live');
  String get tabPodcasts => 'Podcasts';
  String get tabNews => _t('News', 'News');
  String get tabIt => 'IT';
  String get tabMusic => _t('Música', 'Music');
  String get tabGeopolitics => _t('Geopolítica', 'Geopolitics');
  String get tabArt => _t('Arte', 'Art');

  String get queryLive => _t('ao vivo', 'live');
  String get queryPodcasts => 'podcast';
  String get queryNews => _t('notícias', 'news');
  String get queryIt => _t('tecnologia', 'technology');
  String get queryMusic => _t('música', 'music');
  String get queryGeopolitics => _t('geopolítica', 'geopolitics');
  String get queryArt => _t('arte', 'art');

  // Busca e tela inicial.
  String get searchHint => _t('Buscar vídeos no YouTube', 'Search YouTube videos');
  String get clearSearch => _t('Limpar busca', 'Clear search');
  String get searchButton => _t('Buscar', 'Search');
  String get refresh => _t('Atualizar', 'Refresh');
  String get settings => _t('Configurações', 'Settings');
  String get feedEmptyTitle => _t('Nada por aqui agora', 'Nothing here right now');
  String get feedEmptyMessage => _t(
    'Esta seção não retornou vídeos. Escolha outra categoria.',
    'This section returned no videos. Choose another category.',
  );
  String get searchEmptyTitle => _t('Nenhum vídeo encontrado', 'No videos found');
  String searchEmptyMessage(String query) => _t(
    'Não achamos resultados para “$query”. Tente outras palavras.',
    'We found no results for “$query”. Try other words.',
  );
  String get searchResultsLabel => _t('RESULTADOS DA BUSCA', 'SEARCH RESULTS');
  String videoCount(int count) => isPt
      ? (count == 1 ? '1 vídeo' : '$count vídeos')
      : (count == 1 ? '1 video' : '$count videos');
  String get loadMoreError => _t(
    'Não foi possível carregar mais vídeos.',
    'Could not load more videos.',
  );
  String get retry => _t('Tentar novamente', 'Try again');
  String get footerEnd => _t(
    'Sem anúncios. Sem rastreamento. Só o vídeo.',
    'No ads. No tracking. Just video.',
  );

  // Player.
  String get playerPreparing => _t('Preparando o vídeo...', 'Preparing video...');
  String get playerSearchingQualities => _t(
    'Buscando as qualidades disponíveis com o NewPipe Extractor.',
    'Finding available qualities with NewPipe Extractor.',
  );
  String get exitFullscreen => _t('Sair da tela cheia', 'Exit fullscreen');
  String get cannotPlay => _t('Não foi possível reproduzir', 'Could not play');
  String get playbackInterrupted => _t(
    'A reprodução foi interrompida.',
    'Playback was interrupted.',
  );
  String get pause => _t('Pausar', 'Pause');
  String get play => _t('Reproduzir', 'Play');
  String get closePlayer => _t('Fechar player', 'Close player');
  String get fullscreen => _t('Tela cheia', 'Fullscreen');
  String get channelLabel => _t('CANAL', 'CHANNEL');
  String get unknownChannel => _t('Canal desconhecido', 'Unknown channel');
  String get qualityLabel => _t('Qualidade', 'Quality');
  String get showLess => _t('Mostrar menos', 'Show less');
  String get showMore => _t('Mostrar mais', 'Show more');
  String get upNext => _t('Próximos vídeos', 'Up next');
  String get playerFooter => _t(
    'Reprodução direta, sem anúncios. O JamPipe não faz login nem rastreia você.',
    'Direct playback, no ads. JamPipe does not sign in or track you.',
  );
  String playbackFormatError(String label) => _t(
    'O formato $label não respondeu. Tente outra qualidade.',
    'Format $label did not respond. Try another quality.',
  );
  String get autoQuality => _t('Automático (HLS)', 'Auto (HLS)');
  String get formatVideo => _t('Vídeo', 'Video');

  // Formatadores.
  String get liveBadge => _t('AO VIVO', 'LIVE');
  String get untitledVideo => _t('Vídeo sem título', 'Untitled video');
  String get viewsOne => _t('1 visualização', '1 view');
  String viewsMany(String compact) => _t('$compact visualizações', '$compact views');
  String compactThousand(String number) => _t('$number mil', '${number}K');
  String compactMillion(String number) => _t('$number mi', '${number}M');
  String compactBillion(String number) => _t('$number bi', '${number}B');

  // Configurações.
  String get settingsTitle => _t('Configurações', 'Settings');
  String get appSection => _t('Aplicativo', 'App');
  String get appLanguageLabel => _t('Idioma do aplicativo', 'App language');
  String get appLanguageHint => _t(
    'Muda os textos do JamPipe.',
    'Changes the JamPipe interface text.',
  );
  String get contentFiltersSection => _t('Filtros de conteúdo', 'Content filters');
  String get contentFiltersHint => _t(
    'Os filtros valem para as abas e para a busca.',
    'Filters apply to the tabs and to search.',
  );
  String get regionLabel => _t('Região', 'Region');
  String get contentLanguageLabel => _t('Idioma do conteúdo', 'Content language');
  String get genreLabel => _t('Gênero', 'Genre');
  String get yearLabel => _t('Ano', 'Year');
  String get anyLabel => _t('Qualquer', 'Any');
  String get anyLanguageLabel => _t('Qualquer idioma', 'Any language');
  String get clearFilters => _t('Limpar filtros', 'Clear filters');

  static const List<String> regions = <String>[
    'BR',
    'US',
    'PT',
    'GB',
    'ES',
    'MX',
    'AR',
    'FR',
    'DE',
    'IT',
    'JP',
    'CA',
    'AU',
    'IN',
  ];

  static const Map<String, String> contentLanguageNames = <String, String>{
    'pt': 'Português',
    'en': 'English',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'it': 'Italiano',
    'ja': '日本語',
    'ko': '한국어',
    'ru': 'Русский',
    'hi': 'हिन्दी',
    'ar': 'العربية',
  };

  static const List<String> genres = <String>[
    '',
    'music',
    'news',
    'technology',
    'education',
    'sports',
    'entertainment',
    'science',
    'documentary',
    'comedy',
    'travel',
    'cooking',
    'automotive',
    'fashion',
    'fitness',
  ];

  String regionName(String code) {
    const names = <String, List<String>>{
      'BR': <String>['Brasil', 'Brazil'],
      'US': <String>['Estados Unidos', 'United States'],
      'PT': <String>['Portugal', 'Portugal'],
      'GB': <String>['Reino Unido', 'United Kingdom'],
      'ES': <String>['Espanha', 'Spain'],
      'MX': <String>['México', 'Mexico'],
      'AR': <String>['Argentina', 'Argentina'],
      'FR': <String>['França', 'France'],
      'DE': <String>['Alemanha', 'Germany'],
      'IT': <String>['Itália', 'Italy'],
      'JP': <String>['Japão', 'Japan'],
      'CA': <String>['Canadá', 'Canada'],
      'AU': <String>['Austrália', 'Australia'],
      'IN': <String>['Índia', 'India'],
    };
    final pair = names[code];
    if (pair == null) return code;
    return isPt ? pair[0] : pair[1];
  }

  String genreName(String key) {
    switch (key) {
      case 'music':
        return _t('Música', 'Music');
      case 'news':
        return _t('Notícias', 'News');
      case 'technology':
        return _t('Tecnologia', 'Technology');
      case 'education':
        return _t('Educação', 'Education');
      case 'sports':
        return _t('Esportes', 'Sports');
      case 'entertainment':
        return _t('Entretenimento', 'Entertainment');
      case 'science':
        return _t('Ciência', 'Science');
      case 'documentary':
        return _t('Documentário', 'Documentary');
      case 'comedy':
        return _t('Comédia', 'Comedy');
      case 'travel':
        return _t('Viagem', 'Travel');
      case 'cooking':
        return _t('Culinária', 'Cooking');
      case 'automotive':
        return _t('Automóveis', 'Automotive');
      case 'fashion':
        return _t('Moda', 'Fashion');
      case 'fitness':
        return _t('Fitness', 'Fitness');
      default:
        return anyLabel;
    }
  }

  /// Palavra colocada na busca do YouTube para filtrar pelo gênero.
  String genreTerm(String key) {
    switch (key) {
      case 'music':
        return 'music';
      case 'news':
        return 'news';
      case 'technology':
        return 'technology';
      case 'education':
        return 'education';
      case 'sports':
        return 'sports';
      case 'entertainment':
        return 'entertainment';
      case 'science':
        return 'science';
      case 'documentary':
        return 'documentary';
      case 'comedy':
        return 'comedy';
      case 'travel':
        return 'travel';
      case 'cooking':
        return 'cooking';
      case 'automotive':
        return 'cars';
      case 'fashion':
        return 'fashion';
      case 'fitness':
        return 'fitness';
      default:
        return '';
    }
  }

  // Mensagens de erro.
  String get errLoadVideosTitle =>
      _t('Não foi possível carregar os vídeos', 'Could not load videos');
  String get errSearchVideosTitle =>
      _t('Não foi possível buscar vídeos', 'Could not search videos');
  String get errOpenVideoTitle =>
      _t('Não foi possível abrir este vídeo', 'Could not open this video');
  String get errNoFormatTitle =>
      _t('Nenhum formato disponível', 'No format available');
  String get errNoFormatDetails => _t(
    'O JamPipe não encontrou um formato com vídeo e áudio para este conteúdo.',
    'JamPipe found no format with video and audio for this content.',
  );
  String get errModuleTitle =>
      _t('Módulo nativo indisponível', 'Native module unavailable');
  String get errModuleDetails => _t(
    'O JamPipe não conseguiu acessar o módulo nativo do YouTube. '
        'Reinstale o aplicativo e tente novamente.',
    'JamPipe could not access the native YouTube module. '
        'Reinstall the app and try again.',
  );
  String get errUnknown => _t('Erro desconhecido.', 'Unknown error.');
  String get errAgeTitle => _t(
    'Vídeo com restrição de idade',
    'Age-restricted video',
  );
  String get errAgeDetails => _t(
    'O YouTube exige login para este vídeo. O JamPipe não faz login nem usa sua conta.',
    'YouTube requires sign-in for this video. JamPipe does not sign in or use your account.',
  );
  String get errBotTitle =>
      _t('O YouTube pediu uma verificação', 'YouTube asked for verification');
  String get errBotDetails => _t(
    'O YouTube bloqueou esta conexão neste momento. '
        'Tente de novo em alguns minutos ou troque de rede (Wi-Fi ou dados móveis).',
    'YouTube blocked this connection right now. '
        'Try again in a few minutes or change network (Wi-Fi or mobile data).',
  );
  String get errNoStreamTitle => _t(
    'Este vídeo não tem formato disponível',
    'This video has no available format',
  );
  String get errNoStreamDetails => _t(
    'O JamPipe não encontrou um formato com vídeo e áudio para este conteúdo. '
        'Tente outro vídeo.',
    'JamPipe found no format with video and audio for this content. '
        'Try another video.',
  );
  String get errUnavailableTitle => _t('Vídeo indisponível', 'Video unavailable');
  String get errUnavailableDetails => _t(
    'O vídeo pode ser privado, ter sido removido ou não estar disponível na sua região.',
    'The video may be private, removed, or not available in your region.',
  );
  String get errSectionTitle => _t('Seção indisponível', 'Section unavailable');
  String get errSectionDetails => _t(
    'O YouTube não oferece esta seção na sua região agora. Escolha outra categoria.',
    'YouTube does not offer this section in your region right now. Choose another category.',
  );
  String get errNetworkTitle =>
      _t('Sem conexão com o YouTube', 'No connection to YouTube');
  String get errNetworkDetails => _t(
    'Verifique sua internet e tente novamente.',
    'Check your internet and try again.',
  );
}
