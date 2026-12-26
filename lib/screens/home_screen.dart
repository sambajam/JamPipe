import 'package:material_ui/material_ui.dart';

import '../models/video_item.dart';
import '../services/newpipe_api.dart';
import '../theme.dart';
import '../widgets/jam_logo.dart';
import '../widgets/status_view.dart';
import '../widgets/video_card.dart';
import 'player_screen.dart';

class _Kiosk {
  const _Kiosk(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;
}

// Seções que retornaram vídeos no teste com o NewPipe Extractor v0.27.2.
// "Música" e "Filmes e séries" vinham vazias e por isso ficaram de fora.
const List<_Kiosk> _kiosks = <_Kiosk>[
  _Kiosk('live', 'Ao vivo', Icons.sensors_rounded),
  _Kiosk('trending_gaming', 'Games', Icons.sports_esports_rounded),
  _Kiosk('trending_podcasts_episodes', 'Podcasts', Icons.podcasts_rounded),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String _selectedKiosk = _kiosks.first.id;

  bool _feedLoading = true;
  JamPipeException? _feedError;
  List<VideoItem> _feedItems = const <VideoItem>[];
  String _feedSection = '';
  int _feedRequest = 0;

  String? _searchQuery;
  bool _searchLoading = false;
  JamPipeException? _searchError;
  List<VideoItem> _searchResults = const <VideoItem>[];
  int _searchRequest = 0;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchTextChanged);
    Future<void>.microtask(_loadFeed);
  }

  @override
  void dispose() {
    _feedRequest++;
    _searchRequest++;
    _searchController.removeListener(_onSearchTextChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchTextChanged() {
    // Em modo de busca o botão da direita não muda com a digitação.
    if (_searchQuery == null && mounted) setState(() {});
  }

  _Kiosk get _currentKiosk =>
      _kiosks.firstWhere((kiosk) => kiosk.id == _selectedKiosk);

  Future<void> _loadFeed() async {
    final request = ++_feedRequest;
    setState(() {
      _feedLoading = true;
      _feedError = null;
      _feedItems = const <VideoItem>[];
      _feedSection = '';
    });

    try {
      final feed = await NewPipeApi.home(_selectedKiosk);
      if (!mounted || request != _feedRequest) return;
      setState(() {
        _feedItems = feed.items;
        _feedSection = feed.section;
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
    });

    try {
      final results = await NewPipeApi.search(query);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _searchResults = results;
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
    });
  }

  void _selectKiosk(_Kiosk kiosk) {
    if (kiosk.id == _selectedKiosk || _feedLoading) return;
    setState(() => _selectedKiosk = kiosk.id);
    _loadFeed();
  }

  void _openVideo(VideoItem video) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => PlayerScreen(video: video)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                _buildHeader(),
                if (_searchQuery == null) ...[
                  const SizedBox(height: 14),
                  _buildKioskChips(),
                ],
                const SizedBox(height: 6),
                Expanded(
                  child: _searchQuery != null
                      ? _buildSearchContent()
                      : _buildFeedContent(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final searching = _searchQuery != null;
    final canSubmit = _searchController.text.trim().isNotEmpty;

    Widget? suffixIcon;
    if (searching) {
      suffixIcon = IconButton(
        tooltip: 'Limpar busca',
        onPressed: _clearSearch,
        icon: const Icon(Icons.close_rounded),
        color: JamColors.muted,
      );
    } else if (canSubmit) {
      suffixIcon = IconButton(
        tooltip: 'Buscar',
        onPressed: () => _runSearch(_searchController.text),
        icon: const Icon(Icons.arrow_forward_rounded),
        color: JamColors.primary,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const JamLogo(size: 36),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: JamColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: JamColors.border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: JamColors.success,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'Sem anúncios',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: JamColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Vídeos do YouTube, direto ao ponto.',
            style: TextStyle(fontSize: 13, color: JamColors.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            onSubmitted: _runSearch,
            onTapOutside: (_) => _searchFocus.unfocus(),
            cursorColor: JamColors.primary,
            style: const TextStyle(fontSize: 15, color: JamColors.text),
            decoration: InputDecoration(
              hintText: 'Buscar vídeos no YouTube',
              hintStyle: const TextStyle(fontSize: 15, color: JamColors.muted),
              filled: true,
              fillColor: JamColors.surface,
              prefixIcon: Icon(
                Icons.search_rounded,
                color: searching ? JamColors.primary : JamColors.muted,
              ),
              suffixIcon: suffixIcon,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: JamColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: JamColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: JamColors.primary,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKioskChips() {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _kiosks.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final kiosk = _kiosks[index];
          final selected = kiosk.id == _selectedKiosk;
          return ChoiceChip(
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => _selectKiosk(kiosk),
            avatar: Icon(
              kiosk.icon,
              size: 16,
              color: selected ? JamColors.onPrimary : JamColors.muted,
            ),
            label: Text(kiosk.label),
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

  Widget _buildFeedContent() {
    if (_feedLoading) return _buildSkeleton();

    final error = _feedError;
    if (error != null) {
      return JamErrorView(
        title: error.title,
        details: error.details,
        onRetry: _loadFeed,
      );
    }

    final title = _feedSection.isNotEmpty ? _feedSection : _currentKiosk.label;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Atualizar',
                onPressed: _loadFeed,
                icon: const Icon(Icons.refresh_rounded, size: 22),
                color: JamColors.muted,
              ),
            ],
          ),
        ),
        Expanded(
          child: _feedItems.isEmpty
              ? const JamEmptyView(
                  title: 'Nada por aqui agora',
                  message: 'Esta seção não retornou vídeos. Escolha outra categoria.',
                  icon: Icons.video_library_outlined,
                )
              : _buildVideoList(
                  _feedItems,
                  key: ValueKey('feed-$_selectedKiosk'),
                ),
        ),
      ],
    );
  }

  Widget _buildSearchContent() {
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
        title: 'Nenhum vídeo encontrado',
        message:
            'Não achamos resultados para “${_searchQuery ?? ''}”. '
            'Tente outras palavras.',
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
                    const Text(
                      'RESULTADOS DA BUSCA',
                      style: TextStyle(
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
                _searchResults.length == 1
                    ? '1 vídeo'
                    : '${_searchResults.length} vídeos',
                style: const TextStyle(fontSize: 12, color: JamColors.muted),
              ),
            ],
          ),
        ),
        Expanded(
          child: _buildVideoList(
            _searchResults,
            key: ValueKey('search-$_searchQuery'),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoList(List<VideoItem> items, {required Key key}) {
    return ListView.builder(
      key: key,
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == items.length) return _buildFooter();
        final video = items[index];
        return VideoCard(video: video, onTap: () => _openVideo(video));
      },
    );
  }

  Widget _buildFooter() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: Text(
        'Sem anúncios. Sem rastreamento. Só o vídeo.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11.5, color: JamColors.muted),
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
