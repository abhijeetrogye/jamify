import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:jamify/data/chat_service.dart';
import 'package:jamify/data/clock_service.dart';
import 'package:jamify/data/local/app_database.dart';

/// Delete for everyone, view once, clear chat and search work on the local copy of the chat.
void main() {
  late AppDatabase db;
  late ChatService chat;
  late SupabaseClient client;

  Map<String, dynamic> row(
    String id, {
    String user = 'other',
    String text = 'hello',
    bool viewOnce = false,
    String type = 'text',
  }) => {
    'id': id,
    'room_id': 'room1',
    'user_id': user,
    'text': text,
    'kind': 'user',
    'type': type,
    'view_once': viewOnce,
    'created_at': '2026-11-28T10:00:00Z',
  };

  Map<String, dynamic> event(String messageId, String kind, String user) => {
    'message_id': messageId,
    'kind': kind,
    'user_id': user,
    'created_at': '2026-11-28T10:05:00Z',
  };

  setUp(() {
    client = SupabaseClient('http://localhost:54321', 'anon-key');
    db = AppDatabase.inMemory();
    chat = ChatService(db: db, client: client, clock: ClockService(client));
  });

  tearDown(() async {
    await db.close();
    await client.dispose();
  });

  Future<LocalMessage> get(String id) =>
      (db.select(db.localMessages)..where((m) => m.id.equals(id))).getSingle();

  test(
    'a delete event from the sender turns the message into a tombstone',
    () async {
      await chat.applyRemote(row('m1', text: 'secret'));
      await chat.applyEvent(event('m1', 'delete', 'other'));
      final m = await get('m1');
      expect(m.deletedMs, isNotNull);
      expect(m.body, isEmpty);
      expect(ChatService.previewText(m), 'This message was deleted');
    },
  );

  test('a delete event from someone else is ignored', () async {
    await chat.applyRemote(row('m1', text: 'keep me'));
    await chat.applyEvent(event('m1', 'delete', 'intruder'));
    final m = await get('m1');
    expect(m.deletedMs, isNull);
    expect(m.body, 'keep me');
  });

  test('a late copy of a deleted message does not bring it back', () async {
    await chat.applyRemote(row('m1', text: 'secret'));
    await chat.applyEvent(event('m1', 'delete', 'other'));
    await chat.applyRemote(row('m1', text: 'secret'));
    expect((await get('m1')).deletedMs, isNotNull);
    expect((await get('m1')).body, isEmpty);
  });

  test('view once photos are flagged and shown as such in previews', () async {
    await chat.applyRemote(
      row('p1', text: 'Photo', viewOnce: true, type: 'image'),
    );
    final m = await get('p1');
    expect(m.viewOnce, isTrue);
    expect(ChatService.previewText(m), 'Photo (view once)');
  });

  test('an open event by this phone marks the photo opened', () async {
    // The signed-out test client has no user id, so "me" is null: use the sender path instead.
    await chat.applyRemote(
      row('p1', text: 'Photo', viewOnce: true, type: 'image'),
    );
    await chat.markViewOnceOpened(await get('p1'));
    expect((await get('p1')).openedMs, isNotNull);
  });

  test(
    'clear chat removes sent messages but keeps ones still waiting to send',
    () async {
      await chat.applyRemote(row('m1'));
      await chat.applyRemote(row('m2'));
      await chat.queueMessage('room1', 'not sent yet');
      await chat.clearChat('room1');
      final left = await db.select(db.localMessages).get();
      expect(left, hasLength(1));
      expect(left.single.status, 'pending');
    },
  );

  test(
    'search finds text case-insensitively and skips deleted and view once',
    () async {
      await chat.applyRemote(row('m1', text: 'Meet at the Station'));
      await chat.applyRemote(row('m2', text: 'nothing here'));
      await chat.applyRemote(
        row('m3', text: 'station photo', viewOnce: true, type: 'image'),
      );
      await chat.applyRemote(row('m4', text: 'old station note'));
      await chat.applyEvent(event('m4', 'delete', 'other'));

      final found = await chat.search('room1', 'station');
      expect(found.map((m) => m.id), ['m1']);
      expect(await chat.search('room1', '  '), isEmpty);
    },
  );

  test('search treats percent and underscore as plain characters', () async {
    await chat.applyRemote(row('m1', text: '100% sure'));
    await chat.applyRemote(row('m2', text: 'plain text'));
    expect((await chat.search('room1', '100%')).map((m) => m.id), ['m1']);
    expect(await chat.search('room1', '_'), isEmpty);
  });
}
