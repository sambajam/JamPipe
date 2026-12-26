import 'package:flutter_test/flutter_test.dart';
import 'package:jampipe/models/video_detail.dart';
import 'package:jampipe/models/video_item.dart';
import 'package:jampipe/utils/formatters.dart';

void main() {
  group('formatDuration', () {
    test('formata minutos e segundos', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(9), '0:09');
      expect(formatDuration(95), '1:35');
      expect(formatDuration(600), '10:00');
    });

    test('formata horas', () {
      expect(formatDuration(3600), '1:00:00');
      expect(formatDuration(3725), '1:02:05');
    });

    test('mostra AO VIVO quando a duração é negativa', () {
      expect(formatDuration(-1), 'AO VIVO');
    });
  });

  group('contagem de visualizações', () {
    test('usa mil, mi e bi', () {
      expect(compactCount(950), '950');
      expect(compactCount(1234), '1,2 mil');
      expect(compactCount(1500000), '1,5 mi');
      expect(compactCount(2300000000), '2,3 bi');
    });

    test('monta a linha de metadados sem partes vazias', () {
      expect(
        videoMetaLine(viewCount: 1234, uploadDate: 'há 2 dias'),
        '1,2 mil visualizações • há 2 dias',
      );
      expect(videoMetaLine(viewCount: -1, uploadDate: ''), '');
    });
  });

  group('modelos', () {
    test('VideoItem aceita campos ausentes', () {
      final video = VideoItem.fromMap({'url': 'https://example.com/v'});
      expect(video.title, 'Vídeo sem título');
      expect(video.durationSeconds, 0);
      expect(video.uploader, '');
    });

    test('VideoDetail lê formatos e relacionados', () {
      final detail = VideoDetail.fromMap({
        'title': 'Teste',
        'duration': 95,
        'streams': [
          {
            'url': 'https://example.com/720.mp4',
            'quality': '720p',
            'format': 'MPEG_4',
            'height': 720,
            'fps': 30,
            'bitrate': 1500000,
            'delivery': 'PROGRESSIVE_HTTP',
          },
          {
            'url': 'https://example.com/master.m3u8',
            'format': 'HLS',
            'height': 0,
          },
        ],
        'related': [
          {'url': 'https://example.com/outro', 'title': 'Outro vídeo'},
        ],
      });

      expect(detail.streams, hasLength(2));
      expect(detail.streams.first.label, '720p • MP4');
      expect(detail.streams.last.label, 'Automático (HLS)');
      expect(detail.related.single.title, 'Outro vídeo');
    });
  });
}
