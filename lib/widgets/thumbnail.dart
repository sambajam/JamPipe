import 'package:material_ui/material_ui.dart';

import '../models/video_item.dart';
import '../theme.dart';
import '../utils/formatters.dart';

/// Miniatura 16:9 com duração (ou selo "AO VIVO") no canto.
class VideoThumbnail extends StatelessWidget {
  const VideoThumbnail({super.key, required this.video});

  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final showBadge = video.isLive || video.durationSeconds > 0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: JamColors.surfaceHigh),
            if (video.thumbnail.isNotEmpty)
              Image.network(
                video.thumbnail,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => const Center(
                  child: Icon(
                    Icons.image_not_supported_outlined,
                    color: JamColors.muted,
                    size: 26,
                  ),
                ),
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const SizedBox.shrink();
                },
              ),
            if (showBadge)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: video.isLive
                        ? JamColors.danger
                        : Colors.black.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    formatDuration(video.durationSeconds),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
