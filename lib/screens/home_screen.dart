import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/app_settings.dart';
import '../models/video_item.dart';
import '../services/newpipe_api.dart';
import '../services/playback_session.dart';
import '../services/settings_controller.dart';
import '../theme.dart';
import '../utils/app_strings.dart';
import '../widgets/jam_logo.dart';
import '../widgets/status_view.dart';
import '../widgets/video_card.dart';
import 'player_screen.dart';
import 'settings_screen.dart';

class _FeedTab {
  const _FeedTab(this.id, this.icon);

  final String id;
  final IconData icon;

  String label(AppStrings s) {
    switch (id) {
      case 'live':
        return s.tabLive;
      case 'podcasts':
        return s.tabPodcasts;
      case 'news':
        return s.tabNews;
      case 'it':
        return s.tabIt;
      case 'music':
        return s.tabMusic;
      case 'geopolitics':
        return s.tabGeopolitics;
      default:
        return s.tabArt;
    }
  }

  String query(AppStrings s) {
    switch (id) {
      case 'live':
        return s.queryLive;
      case 'podcasts':
        return s.queryPodcasts;
      case 'news':
        return s.queryNews;
      case 'it':
        return s.queryIt;
      case 'music':
        return s.queryMusic;
      case 'geopolitics':
        return s.queryGeopolitics;
      default:
        return s.queryArt;
    }
  }
}

// Cada aba é uma busca por tema no YouTube. Assim todas têm conteúdo
// disponível e carregam mais vídeos sem limite (rolagem infinita).
const List<_FeedTab> _tabs = <_FeedTab>[
  _FeedTab('live', Icons.sensors_rounded),
  _FeedTab('podcasts', Icons.podcasts_rounded),
  _FeedTab('news', Icons.newspaper_rounded),
  _FeedTab('it', Icons.memory_rounded),
  _FeedTab('music', Icons.music_note_rounded),
  _FeedTab('geopolitics', Icons.public_rounded),
  _FeedTab('art', Icons.palette_rounded),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _listController = ScrollController();

  String _selectedTab = _tabs.first.id;

  bool _feedLoading = true;
  JamPipeException? _feedError;
  List<VideoItem> _feedItems = const <VideoItem>[];
  String? _feedNextPage;
  bool _feedLoadingMore = false;
  bool _feedMoreError = false;
  int _feedRequest = 0;

  String? _searchQuery;
  bool _searchLoading = false;
  JamPipeException? _searchError;
  List<VideoItem> _searchResults = const <VideoItem>[];
  String? _searchNextPage;
  bool _searchLoadingMore = false;
  bool _searchMoreError = false;
  int _searchRequest = 0;

  bool _searchFocused = false;

  ContentFilters? _appliedFilters;
  AppLanguage? _appliedLanguage;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchTextChanged);
    _searchFocus.addListener(_onSearchFocusChanged);
    _listController.addListener(_onScroll);
    Future<void>.microtask(_loadFeed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = SettingsScope.of(context);
    final filters = controller.filters;
    final language = controller.language;
    if (_appliedFilters == null) {
      _appliedFilters = filters;
      _appliedLanguage = language;
      return;
    }
    if (filters == _appliedFilters && language == _appliedLanguage) return;
    _appliedFilters = filters;
    _appliedLanguage = language;
    Future<void>.microtask(() {
      if (!mounted) return;
      if (_searchQuery != null) {
        _runSearch(_searchQuery!);
      } else {
        _loadFeed();
      }
    });
  }

  @override
  void dispose() {
    _feedRequest++;
    _searchRequest++;
    _listController.removeListener(_onScroll);
    _listController.dispose();
    _searchController.removeListener(_onSearchTextChanged);
    _searchController.dispose();
    _searchFocus.removeListener(_onSearchFocusChanged);
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchTextChanged() {
    // Em modo de busca o botão da direita não muda com a digitação.
    if (_searchQuery == null && mounted) setState(() {});
  }

  void _onSearchFocusChanged() {
    if (_searchFocused == _searchFocus.hasFocus || !mounted) return;
    setState(() => _searchFocused = _searchFocus.hasFocus);
  }

  _FeedTab get _currentTab =>
      _tabs.firstWhere((tab) => tab.id == _selectedTab);

  /// Carrega mais vídeos quando a lista chega perto do fim.
  void _onScroll() {
    if (!_listController.hasClients) return;
    final position = _listController.position;
    if (!position.hasContentDimensions) return;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= position.maxScrollExtent - 500) {
      if (_searchQuery != null) {
        _loadMoreSearch();
      } else {
        _loadMoreFeed();
      }
    }
  }

  Future<void> _loadFeed() async {
    final request = ++_feedRequest;
    final tab = _currentTab;
    final strings = currentStrings;
    setState(() {
      _feedLoading = true;
      _feedError = null;
      _feedItems = const <VideoItem>[];
      _feedNextPage = null;
      _feedLoadingMore = false;
      _feedMoreError = false;
    });

    try {
      final feed = await NewPipeApi.feed(
        tab.query(strings),
        section: tab.label(strings),
      );
      if (!mounted || request != _feedRequest) return;
      setState(() {
        _feedItems = feed.items;
        _feedNextPage = feed.nextPage;
        _feedLoading = false;
      });
    } on JamPipeException catch (error) {
      if (!mounted || request != _feedRequest) return;
      setState(() {
        _feedError = error;
        _feedLoading = false;
      });
    }
  }

  Future<void> _loadMoreFeed() async {
    final page = _feedNextPage;
    if (_feedLoading || _feedLoadingMore || page == null || _feedMoreError) {
      return;
    }
    final request = _feedRequest;
    final tab = _currentTab;
    final strings = currentStrings;
    final known = _feedItems.map((item) => item.url).toSet();
    setState(() => _feedLoadingMore = true);

    try {
      final feed = await NewPipeApi.feed(
        tab.query(strings),
        page: page,
        section: tab.label(strings),
      );
      if (!mounted || request != _feedRequest) return;
      setState(() {
        for (final item in feed.items) {
          if (known.add(item.url)) _feedItems = <VideoItem>[..._feedItems, item];
        }
        _feedNextPage = feed.nextPage;
        _feedLoadingMore = false;
        _feedMoreError = false;
      });
    } on JamPipeException {
      if (!mounted || request != _feedRequest) return;
      setState(() {
        _feedLoadingMore = false;
        _feedMoreError = true;
      });
    }
  }

  Future<void> _runSearch(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      if (_searchQuery != null) _clearSearch();
      return;
    }

    final request = ++_searchRequest;
    _searchFocus.unfocus();
    setState(() {
      _searchQuery = query;
      _searchLoading = true;
      _searchError = null;
      _searchResults = const <VideoItem>[];
      _searchNextPage = null;
      _searchLoadingMore = false;
      _searchMoreError = false;
    });

    try {
      final results = await NewPipeApi.searchPage(query);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searchResults = results.items;
        _searchNextPage = results.nextPage;
        _searchLoading = false;
      });
    } on JamPipeException catch (error) {
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searchError = error;
        _searchLoading = false;
      });
    }
  }

  Future<void> _loadMoreSearch() async {
    final query = _searchQuery;
    final page = _searchNextPage;
    if (query == null ||
        _searchLoading ||
        _searchLoadingMore ||
        page == null ||
        _searchMoreError) {
      return;
    }
    final request = _searchRequest;
    final known = _searchResults.map((item) => item.url).toSet();
    setState(() => _searchLoadingMore = true);

    try {
      final results = await NewPipeApi.searchPage(query, page: page);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        for (final item in results.items) {
          if (known.add(item.url)) {
            _searchResults = <VideoItem>[..._searchResults, item];
          }
        }
        _searchNextPage = results.nextPage;
        _searchLoadingMore = false;
        _searchMoreError = false;
      });
    } on JamPipeException {
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searchLoadingMore = false;
        _searchMoreError = true;
      });
    }
  }

  void _clearSearch() {
    _searchRequest++;
    _searchFocus.unfocus();
    _searchController.removeListener(_onSearchTextChanged);
    _searchController.clear();
    _searchController.addListener(_onSearchTextChanged);
    setState(() {
      _searchQuery = null;
      _searchLoading = false;
      _searchError = null;
      _searchResults = const <VideoItem>[];
      _searchNextPage = null;
      _searchLoadingMore = false;
      _searchMoreError = false;
    });
  }

  void _selectTab(_FeedTab tab) {
    if (tab.id == _selectedTab || _feedLoading) return;
    setState(() => _selectedTab = tab.id);
    _loadFeed();
  }

  void _openVideo(VideoItem video) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PlayerScreen(video: video)));
  }

  void _openSettings() {
    _searchFocus.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = SettingsScope.of(context);
    final strings = controller.strings;
    final filtersActive = controller.filters.isActive;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                _buildHeader(strings, controller, filtersActive),
                if (_searchQuery == null) ...[
                  const SizedBox(height: 8),
                  _buildTabChips(strings),
                ],
                const SizedBox(height: 4),
                Expanded(
                  child: _searchQuery != null
                      ? _buildSearchContent(strings)
                      : _buildFeedContent(strings),
                ),
                ListenableBuilder(
                  listenable: PlaybackSession.instance,
                  builder: (context, _) {
                    final session = PlaybackSession.instance;
                    if (!session.showMiniPlayer) return const SizedBox.shrink();
                    return _MiniPlayerBar(session: session);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    AppStrings strings,
    SettingsController controller,
    bool filtersActive,
  ) {
    final searching = _searchQuery != null;
    // Ao tocar na busca (ou mostrar resultados), o campo ocupa toda a largura
    // e cresce em linhas para que o texto digitado apareça por inteiro.
    final expanded = searching || _searchFocused;
    final canSubmit = _searchController.text.trim().isNotEmpty;

    Widget? suffixIcon;
    if (searching) {
      suffixIcon = IconButton(
        tooltip: strings.clearSearch,
        onPressed: _clearSearch,
        icon: const Icon(Icons.close_rounded),
        color: JamColors.muted,
      );
    } else if (canSubmit) {
      suffixIcon = IconButton(
        tooltip: strings.searchButton,
        onPressed: () => _runSearch(_searchController.text),
        icon: const Icon(Icons.arrow_forward_rounded),
        color: JamColors.primary,
      );
    }

    return Padding(
      padding: expanded
          ? const EdgeInsets.fromLTRB(8, 8, 4, 0)
          : const EdgeInsets.fromLTRB(12, 8, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!expanded) ...[
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: JamLogo(size: 30),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              textInputAction: TextInputAction.search,
              maxLines: expanded ? 4 : 1,
              minLines: 1,
              keyboardType: TextInputType.text,
              onSubmitted: _runSearch,
              onTapOutside: (_) => _searchFocus.unfocus(),
              cursorColor: JamColors.primary,
              style: const TextStyle(fontSize: 14.5, color: JamColors.text),
              decoration: InputDecoration(
                isDense: true,
                hintText: strings.searchHint,
                hintStyle: const TextStyle(
                  fontSize: 14.5,
                  color: JamColors.muted,
                ),
                filled: true,
                fillColor: JamColors.surface,
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: searching ? JamColors.primary : JamColors.muted,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 38,
                  minHeight: 38,
                ),
                suffixIcon: suffixIcon,
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 38,
                  minHeight: 38,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: JamColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: JamColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(
                    color: JamColors.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          _buildSettingsButton(strings, filtersActive),
        ],
      ),
    );
  }

  Widget _buildSettingsButton(AppStrings strings, bool filtersActive) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          tooltip: strings.settings,
          onPressed: _openSettings,
          icon: const Icon(Icons.settings_rounded, size: 22),
          color: JamColors.muted,
        ),
        if (filtersActive)
          Positioned(
            right: 11,
            top: 11,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: JamColors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTabChips(AppStrings strings) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = _tabs[index];
          final selected = tab.id == _selectedTab;
          return ChoiceChip(
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => _selectTab(tab),
            avatar: Icon(
              tab.icon,
              size: 16,
              color: selected ? JamColors.onPrimary : JamColors.muted,
            ),
            label: Text(tab.label(strings)),
            labelStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? JamColors.onPrimary : JamColors.muted,
            ),
            selectedColor: JamColors.primary,
            backgroundColor: JamColors.surface,
            side: BorderSide(
              color: selected ? Colors.transparent : JamColors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          );
        },
      ),
    );
  }

  Widget _buildFeedContent(AppStrings strings) {
    if (_feedLoading) return _buildSkeleton();

    final error = _feedError;
    if (error != null) {
      return JamErrorView(
        title: error.title,
        details: error.details,
        onRetry: _loadFeed,
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _currentTab.label(strings),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: strings.refresh,
                onPressed: _loadFeed,
                icon: const Icon(Icons.refresh_rounded, size: 22),
                color: JamColors.muted,
              ),
            ],
          ),
        ),
        Expanded(
          child: _feedItems.isEmpty
              ? JamEmptyView(
                  title: strings.feedEmptyTitle,
                  message: strings.feedEmptyMessage,
                  icon: Icons.video_library_outlined,
                )
              : _buildVideoList(
                  _feedItems,
                  strings: strings,
                  key: ValueKey('feed-$_selectedTab'),
                  loadingMore: _feedLoadingMore,
                  moreError: _feedMoreError,
                  hasMore: _feedNextPage != null,
                  onRetryMore: () {
                    setState(() => _feedMoreError = false);
                    _loadMoreFeed();
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSearchContent(AppStrings strings) {
    if (_searchLoading) return _buildSkeleton();

    final error = _searchError;
    if (error != null) {
      return JamErrorView(
        title: error.title,
        details: error.details,
        onRetry: () => _runSearch(_searchQuery ?? ''),
      );
    }

    if (_searchResults.isEmpty) {
      return JamEmptyView(
        title: strings.searchEmptyTitle,
        message: strings.searchEmptyMessage(_searchQuery ?? ''),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.searchResultsLabel,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        color: JamColors.muted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '“$_searchQuery”',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                strings.videoCount(_searchResults.length),
                style: const TextStyle(fontSize: 12, color: JamColors.muted),
              ),
            ],
          ),
        ),
        Expanded(
          child: _buildVideoList(
            _searchResults,
            strings: strings,
            key: ValueKey('search-$_searchQuery'),
            loadingMore: _searchLoadingMore,
            moreError: _searchMoreError,
            hasMore: _searchNextPage != null,
            onRetryMore: () {
              setState(() => _searchMoreError = false);
              _loadMoreSearch();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildVideoList(
    List<VideoItem> items, {
    required AppStrings strings,
    required Key key,
    required bool loadingMore,
    required bool moreError,
    required bool hasMore,
    required VoidCallback onRetryMore,
  }) {
    return ListView.builder(
      key: key,
      controller: _listController,
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == items.length) {
          return _buildFooter(
            strings: strings,
            loadingMore: loadingMore,
            moreError: moreError,
            hasMore: hasMore,
            onRetryMore: onRetryMore,
          );
        }
        final video = items[index];
        return VideoCard(video: video, onTap: () => _openVideo(video));
      },
    );
  }

  Widget _buildFooter({
    required AppStrings strings,
    required bool loadingMore,
    required bool moreError,
    required bool hasMore,
    required VoidCallback onRetryMore,
  }) {
    if (moreError) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: Column(
          children: [
            Text(
              strings.loadMoreError,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: JamColors.muted),
            ),
            TextButton.icon(
              onPressed: onRetryMore,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(strings.retry),
            ),
          ],
        ),
      );
    }
    if (loadingMore || hasMore) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: Text(
        strings.footerEnd,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11.5, color: JamColors.muted),
      ),
    );
  }

  Widget _buildSkeleton() {
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.all(Radius.circular(99)),
            child: LinearProgressIndicator(
              minHeight: 2.5,
              backgroundColor: JamColors.surfaceHigh,
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 6,
            itemBuilder: (_, _) => const _SkeletonCard(),
          ),
        ),
      ],
    );
  }
}

/// Barra compacta que aparece quando o player foi fechado e o vídeo continua
/// tocando. Tocar no título reabre o player; o X para a reprodução.
class _MiniPlayerBar extends StatelessWidget {
  const _MiniPlayerBar({required this.session});

  final PlaybackSession session;

  @override
  Widget build(BuildContext context) {
    final controller = session.controller!;
    final video = session.video!;
    final strings = currentStrings;

    return Container(
      decoration: const BoxDecoration(
        color: JamColors.surface,
        border: Border(top: BorderSide(color: JamColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final duration = value.duration.inMilliseconds;
              final progress = duration > 0
                  ? (value.position.inMilliseconds / duration).clamp(
                      0.0,
                      1.0,
                    )
                  : 0.0;
              return LinearProgressIndicator(
                value: progress,
                minHeight: 2,
                backgroundColor: JamColors.surfaceHigh,
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 2, 4),
            child: Row(
              children: [
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: controller,
                  builder: (context, value, _) => IconButton(
                    tooltip: value.isPlaying ? strings.pause : strings.play,
                    onPressed: session.togglePlay,
                    icon: Icon(
                      value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: JamColors.primary,
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PlayerScreen(video: video),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        video.title.isEmpty
                            ? strings.untitledVideo
                            : video.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: strings.closePlayer,
                  onPressed: session.stop,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: JamColors.muted,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.6,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 148,
              height: 83,
              decoration: BoxDecoration(
                color: JamColors.surfaceHigh,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  _SkeletonBar(widthFactor: 0.95, height: 12),
                  SizedBox(height: 7),
                  _SkeletonBar(widthFactor: 0.7, height: 12),
                  SizedBox(height: 11),
                  _SkeletonBar(widthFactor: 0.5, height: 10, dim: true),
                  SizedBox(height: 6),
                  _SkeletonBar(widthFactor: 0.65, height: 10, dim: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({
    required this.widthFactor,
    required this.height,
    this.dim = false,
  });

  final double widthFactor;
  final double height;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: dim ? JamColors.surface : JamColors.surfaceHigh,
          borderRadius: BorderRadius.circular(99),
        ),
      ),
    );
  }
}
