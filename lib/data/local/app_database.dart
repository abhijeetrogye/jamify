import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// Messages on this device: our outbox plus everything received (architecture 9.1).
/// status: pending | sent | failed. Times are epoch milliseconds.
class LocalMessages extends Table {
  TextColumn get id => text()();
  TextColumn get roomId => text()();
  TextColumn get userId => text()();
  TextColumn get body => text()();
  TextColumn get kind => text().withDefault(const Constant('user'))();
  TextColumn get status => text().withDefault(const Constant('sent'))();
  TextColumn get failureReason => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get nextAttemptAtMs => integer().nullable()();
  IntColumn get createdLocalMs => integer()();
  IntColumn get serverCreatedMs => integer().nullable()();
  IntColumn get expiresMs => integer().nullable()();
  BoolColumn get ackPending => boolean().withDefault(const Constant(false))();
  BoolColumn get readPending => boolean().withDefault(const Constant(false))();

  // Media (schema 2). type: text | image | file | voice. The file itself lives in the
  // private 'chat-media' bucket at [mediaPath]; [localPath] is the copy on this phone.
  TextColumn get type => text().withDefault(const Constant('text'))();
  TextColumn get mediaPath => text().nullable()();
  TextColumn get mediaName => text().nullable()();
  TextColumn get mediaMime => text().nullable()();
  IntColumn get mediaSize => integer().nullable()();
  IntColumn get mediaWidth => integer().nullable()();
  IntColumn get mediaHeight => integer().nullable()();
  IntColumn get mediaDurationMs => integer().nullable()();

  /// Comma separated 0..31 levels, about 48 of them, to draw a voice note's waveform.
  TextColumn get waveform => text().nullable()();
  TextColumn get localPath => text().nullable()();

  /// Voice notes: this phone has played it (the dot next to the waveform).
  BoolColumn get played => boolean().withDefault(const Constant(false))();

  /// The message this one answers (schema 3). The quote is drawn from this phone's copy.
  TextColumn get replyToId => text().nullable()();

  /// Photo that can be opened once (schema 4).
  BoolColumn get viewOnce => boolean().withDefault(const Constant(false))();

  /// View once: when this phone opened it (the receiver), or when someone did (the sender).
  IntColumn get openedMs => integer().nullable()();

  /// Deleted for everyone (schema 4). The text and file are gone; a tombstone shows instead.
  IntColumn get deletedMs => integer().nullable()();

  /// Last successful edit, epoch milliseconds (schema 5). Null until the sender edits.
  IntColumn get editedMs => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One reaction per person per message (schema 3). An empty emoji means removed.
class LocalReactions extends Table {
  TextColumn get messageId => text()();
  TextColumn get userId => text()();
  TextColumn get roomId => text()();
  TextColumn get emoji => text()();
  IntColumn get updatedMs => integer()();

  @override
  Set<Column> get primaryKey => {messageId, userId};
}

@DriftDatabase(tables: [LocalMessages, LocalReactions])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens the on-device database file.
  static Future<AppDatabase> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'jamify.sqlite'));
    return AppDatabase(NativeDatabase.createInBackground(file));
  }

  /// In-memory database for tests.
  static AppDatabase inMemory() => AppDatabase(NativeDatabase.memory());

  /// Makes open message queries read the file again. A push can write from another
  /// isolate; this connection's watchers would otherwise keep the old rows.
  void refreshMessageWatchers() {
    notifyUpdates({TableUpdate.onTable(localMessages)});
  }

  /// Removes every message and reaction. Used when signing out, so the next account on this
  /// phone never sees the previous one's chats.
  Future<void> wipe() async {
    await delete(localMessages).go();
    await delete(localReactions).go();
  }

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // Keeps every existing chat; media columns start empty.
        await m.addColumn(localMessages, localMessages.type);
        await m.addColumn(localMessages, localMessages.mediaPath);
        await m.addColumn(localMessages, localMessages.mediaName);
        await m.addColumn(localMessages, localMessages.mediaMime);
        await m.addColumn(localMessages, localMessages.mediaSize);
        await m.addColumn(localMessages, localMessages.mediaWidth);
        await m.addColumn(localMessages, localMessages.mediaHeight);
        await m.addColumn(localMessages, localMessages.mediaDurationMs);
        await m.addColumn(localMessages, localMessages.waveform);
        await m.addColumn(localMessages, localMessages.localPath);
        await m.addColumn(localMessages, localMessages.played);
      }
      if (from < 3) {
        await m.addColumn(localMessages, localMessages.replyToId);
        await m.createTable(localReactions);
      }
      if (from < 4) {
        await m.addColumn(localMessages, localMessages.viewOnce);
        await m.addColumn(localMessages, localMessages.openedMs);
        await m.addColumn(localMessages, localMessages.deletedMs);
      }
      if (from < 5) {
        await m.addColumn(localMessages, localMessages.editedMs);
      }
    },
  );
}
