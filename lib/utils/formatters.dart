// Formata números e durações no padrão brasileiro, sem depender de pacotes extras.

String _oneDecimal(double value) {
  final fixed = value.toStringAsFixed(1);
  return fixed.endsWith('.0')
      ? fixed.substring(0, fixed.length - 2)
      : fixed.replaceAll('.', ',');
}

/// 950 -> "950"; 1234 -> "1,2 mil"; 2300000 -> "2,3 mi".
String compactCount(int value) {
  if (value < 0) return '';
  if (value < 1000) return '$value';
  if (value < 1000000) return '${_oneDecimal(value / 1000)} mil';
  if (value < 1000000000) return '${_oneDecimal(value / 1000000)} mi';
  return '${_oneDecimal(value / 1000000000)} bi';
}

String formatViews(int value) {
  if (value < 0) return '';
  if (value == 1) return '1 visualização';
  return '${compactCount(value)} visualizações';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

/// 95 -> "1:35"; 3725 -> "1:02:05"; -1 -> "AO VIVO".
String formatDuration(int seconds) {
  if (seconds < 0) return 'AO VIVO';
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  if (hours > 0) return '$hours:${_twoDigits(minutes)}:${_twoDigits(secs)}';
  return '$minutes:${_twoDigits(secs)}';
}

String formatClock(Duration duration) {
  if (duration.isNegative) return '0:00';
  return formatDuration(duration.inSeconds);
}

/// Miniatura e metadados de um vídeo em uma linha curta.
String videoMetaLine({required int viewCount, required String uploadDate}) {
  final parts = <String>[
    if (viewCount >= 0 && formatViews(viewCount).isNotEmpty)
      formatViews(viewCount),
    if (uploadDate.trim().isNotEmpty) uploadDate.trim(),
  ];
  return parts.join(' • ');
}
