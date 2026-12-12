import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/sync/sync_events_client.dart';

void main() {
  group('SseFrameParser', () {
    test('interpreta eventos connected e data_changed corretamente', () {
      final parser = SseFrameParser();
      final events = parser.addChunk(
        'event: connected\n'
        'data: {"serverTime":"2026-12-12T12:00:00.000Z"}\n\n'
        ': ping\n\n'
        'event: data_changed\n'
        'data: {"entity":"transaction","source":"mcp","serverTime":"2026-12-12T12:00:05.000Z"}\n\n',
      );

      expect(events, hasLength(2));
      expect(events[0].isConnected, isTrue);
      expect(events[0].serverTime, '2026-12-12T12:00:00.000Z');

      expect(events[1].isDataChanged, isTrue);
      expect(events[1].entity, 'transaction');
      expect(events[1].source, 'mcp');
      expect(events[1].serverTime, '2026-12-12T12:00:05.000Z');
    });

    test('reconstroi frames fragmentados em multiplos chunks', () {
      final parser = SseFrameParser();
      expect(parser.addChunk('event: data_'), isEmpty);
      expect(parser.addChunk('changed\r\ndata: {"entity":'), isEmpty);

      final events = parser.addChunk('"credit_card","source":"mcp"}\r\n\r\n');
      expect(events, hasLength(1));
      expect(events.first.isDataChanged, isTrue);
      expect(events.first.entity, 'credit_card');
      expect(events.first.source, 'mcp');
    });

    test('ignora comentarios e linhas vazias sem data', () {
      final parser = SseFrameParser();
      final events = parser.addChunk(': ping\n\n: keepalive\n\n\n');
      expect(events, isEmpty);
    });
  });
}
