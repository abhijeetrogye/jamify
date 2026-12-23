// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LocalMessagesTable extends LocalMessages
    with TableInfo<$LocalMessagesTable, LocalMessage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roomIdMeta = const VerificationMeta('roomId');
  @override
  late final GeneratedColumn<String> roomId = GeneratedColumn<String>(
    'room_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('user'),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('sent'),
  );
  static const VerificationMeta _failureReasonMeta = const VerificationMeta(
    'failureReason',
  );
  @override
  late final GeneratedColumn<String> failureReason = GeneratedColumn<String>(
    'failure_reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _nextAttemptAtMsMeta = const VerificationMeta(
    'nextAttemptAtMs',
  );
  @override
  late final GeneratedColumn<int> nextAttemptAtMs = GeneratedColumn<int>(
    'next_attempt_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdLocalMsMeta = const VerificationMeta(
    'createdLocalMs',
  );
  @override
  late final GeneratedColumn<int> createdLocalMs = GeneratedColumn<int>(
    'created_local_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverCreatedMsMeta = const VerificationMeta(
    'serverCreatedMs',
  );
  @override
  late final GeneratedColumn<int> serverCreatedMs = GeneratedColumn<int>(
    'server_created_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _expiresMsMeta = const VerificationMeta(
    'expiresMs',
  );
  @override
  late final GeneratedColumn<int> expiresMs = GeneratedColumn<int>(
    'expires_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ackPendingMeta = const VerificationMeta(
    'ackPending',
  );
  @override
  late final GeneratedColumn<bool> ackPending = GeneratedColumn<bool>(
    'ack_pending',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("ack_pending" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _readPendingMeta = const VerificationMeta(
    'readPending',
  );
  @override
  late final GeneratedColumn<bool> readPending = GeneratedColumn<bool>(
    'read_pending',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read_pending" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('text'),
  );
  static const VerificationMeta _mediaPathMeta = const VerificationMeta(
    'mediaPath',
  );
  @override
  late final GeneratedColumn<String> mediaPath = GeneratedColumn<String>(
    'media_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaNameMeta = const VerificationMeta(
    'mediaName',
  );
  @override
  late final GeneratedColumn<String> mediaName = GeneratedColumn<String>(
    'media_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaMimeMeta = const VerificationMeta(
    'mediaMime',
  );
  @override
  late final GeneratedColumn<String> mediaMime = GeneratedColumn<String>(
    'media_mime',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaSizeMeta = const VerificationMeta(
    'mediaSize',
  );
  @override
  late final GeneratedColumn<int> mediaSize = GeneratedColumn<int>(
    'media_size',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaWidthMeta = const VerificationMeta(
    'mediaWidth',
  );
  @override
  late final GeneratedColumn<int> mediaWidth = GeneratedColumn<int>(
    'media_width',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaHeightMeta = const VerificationMeta(
    'mediaHeight',
  );
  @override
  late final GeneratedColumn<int> mediaHeight = GeneratedColumn<int>(
    'media_height',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mediaDurationMsMeta = const VerificationMeta(
    'mediaDurationMs',
  );
  @override
  late final GeneratedColumn<int> mediaDurationMs = GeneratedColumn<int>(
    'media_duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _waveformMeta = const VerificationMeta(
    'waveform',
  );
  @override
  late final GeneratedColumn<String> waveform = GeneratedColumn<String>(
    'waveform',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localPathMeta = const VerificationMeta(
    'localPath',
  );
  @override
  late final GeneratedColumn<String> localPath = GeneratedColumn<String>(
    'local_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _playedMeta = const VerificationMeta('played');
  @override
  late final GeneratedColumn<bool> played = GeneratedColumn<bool>(
    'played',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("played" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _replyToIdMeta = const VerificationMeta(
    'replyToId',
  );
  @override
  late final GeneratedColumn<String> replyToId = GeneratedColumn<String>(
    'reply_to_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _viewOnceMeta = const VerificationMeta(
    'viewOnce',
  );
  @override
  late final GeneratedColumn<bool> viewOnce = GeneratedColumn<bool>(
    'view_once',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("view_once" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _openedMsMeta = const VerificationMeta(
    'openedMs',
  );
  @override
  late final GeneratedColumn<int> openedMs = GeneratedColumn<int>(
    'opened_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deletedMsMeta = const VerificationMeta(
    'deletedMs',
  );
  @override
  late final GeneratedColumn<int> deletedMs = GeneratedColumn<int>(
    'deleted_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _editedMsMeta = const VerificationMeta(
    'editedMs',
  );
  @override
  late final GeneratedColumn<int> editedMs = GeneratedColumn<int>(
    'edited_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    roomId,
    userId,
    body,
    kind,
    status,
    failureReason,
    attempts,
    nextAttemptAtMs,
    createdLocalMs,
    serverCreatedMs,
    expiresMs,
    ackPending,
    readPending,
    type,
    mediaPath,
    mediaName,
    mediaMime,
    mediaSize,
    mediaWidth,
    mediaHeight,
    mediaDurationMs,
    waveform,
    localPath,
    played,
    replyToId,
    viewOnce,
    openedMs,
    deletedMs,
    editedMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalMessage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('room_id')) {
      context.handle(
        _roomIdMeta,
        roomId.isAcceptableOrUnknown(data['room_id']!, _roomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_roomIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('failure_reason')) {
      context.handle(
        _failureReasonMeta,
        failureReason.isAcceptableOrUnknown(
          data['failure_reason']!,
          _failureReasonMeta,
        ),
      );
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('next_attempt_at_ms')) {
      context.handle(
        _nextAttemptAtMsMeta,
        nextAttemptAtMs.isAcceptableOrUnknown(
          data['next_attempt_at_ms']!,
          _nextAttemptAtMsMeta,
        ),
      );
    }
    if (data.containsKey('created_local_ms')) {
      context.handle(
        _createdLocalMsMeta,
        createdLocalMs.isAcceptableOrUnknown(
          data['created_local_ms']!,
          _createdLocalMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdLocalMsMeta);
    }
    if (data.containsKey('server_created_ms')) {
      context.handle(
        _serverCreatedMsMeta,
        serverCreatedMs.isAcceptableOrUnknown(
          data['server_created_ms']!,
          _serverCreatedMsMeta,
        ),
      );
    }
    if (data.containsKey('expires_ms')) {
      context.handle(
        _expiresMsMeta,
        expiresMs.isAcceptableOrUnknown(data['expires_ms']!, _expiresMsMeta),
      );
    }
    if (data.containsKey('ack_pending')) {
      context.handle(
        _ackPendingMeta,
        ackPending.isAcceptableOrUnknown(data['ack_pending']!, _ackPendingMeta),
      );
    }
    if (data.containsKey('read_pending')) {
      context.handle(
        _readPendingMeta,
        readPending.isAcceptableOrUnknown(
          data['read_pending']!,
          _readPendingMeta,
        ),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    }
    if (data.containsKey('media_path')) {
      context.handle(
        _mediaPathMeta,
        mediaPath.isAcceptableOrUnknown(data['media_path']!, _mediaPathMeta),
      );
    }
    if (data.containsKey('media_name')) {
      context.handle(
        _mediaNameMeta,
        mediaName.isAcceptableOrUnknown(data['media_name']!, _mediaNameMeta),
      );
    }
    if (data.containsKey('media_mime')) {
      context.handle(
        _mediaMimeMeta,
        mediaMime.isAcceptableOrUnknown(data['media_mime']!, _mediaMimeMeta),
      );
    }
    if (data.containsKey('media_size')) {
      context.handle(
        _mediaSizeMeta,
        mediaSize.isAcceptableOrUnknown(data['media_size']!, _mediaSizeMeta),
      );
    }
    if (data.containsKey('media_width')) {
      context.handle(
        _mediaWidthMeta,
        mediaWidth.isAcceptableOrUnknown(data['media_width']!, _mediaWidthMeta),
      );
    }
    if (data.containsKey('media_height')) {
      context.handle(
        _mediaHeightMeta,
        mediaHeight.isAcceptableOrUnknown(
          data['media_height']!,
          _mediaHeightMeta,
        ),
      );
    }
    if (data.containsKey('media_duration_ms')) {
      context.handle(
        _mediaDurationMsMeta,
        mediaDurationMs.isAcceptableOrUnknown(
          data['media_duration_ms']!,
          _mediaDurationMsMeta,
        ),
      );
    }
    if (data.containsKey('waveform')) {
      context.handle(
        _waveformMeta,
        waveform.isAcceptableOrUnknown(data['waveform']!, _waveformMeta),
      );
    }
    if (data.containsKey('local_path')) {
      context.handle(
        _localPathMeta,
        localPath.isAcceptableOrUnknown(data['local_path']!, _localPathMeta),
      );
    }
    if (data.containsKey('played')) {
      context.handle(
        _playedMeta,
        played.isAcceptableOrUnknown(data['played']!, _playedMeta),
      );
    }
    if (data.containsKey('reply_to_id')) {
      context.handle(
        _replyToIdMeta,
        replyToId.isAcceptableOrUnknown(data['reply_to_id']!, _replyToIdMeta),
      );
    }
    if (data.containsKey('view_once')) {
      context.handle(
        _viewOnceMeta,
        viewOnce.isAcceptableOrUnknown(data['view_once']!, _viewOnceMeta),
      );
    }
    if (data.containsKey('opened_ms')) {
      context.handle(
        _openedMsMeta,
        openedMs.isAcceptableOrUnknown(data['opened_ms']!, _openedMsMeta),
      );
    }
    if (data.containsKey('deleted_ms')) {
      context.handle(
        _deletedMsMeta,
        deletedMs.isAcceptableOrUnknown(data['deleted_ms']!, _deletedMsMeta),
      );
    }
    if (data.containsKey('edited_ms')) {
      context.handle(
        _editedMsMeta,
        editedMs.isAcceptableOrUnknown(data['edited_ms']!, _editedMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalMessage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalMessage(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      roomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}room_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      failureReason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_reason'],
      ),
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      nextAttemptAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}next_attempt_at_ms'],
      ),
      createdLocalMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_local_ms'],
      )!,
      serverCreatedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_created_ms'],
      ),
      expiresMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_ms'],
      ),
      ackPending: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}ack_pending'],
      )!,
      readPending: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read_pending'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      mediaPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_path'],
      ),
      mediaName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_name'],
      ),
      mediaMime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_mime'],
      ),
      mediaSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_size'],
      ),
      mediaWidth: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_width'],
      ),
      mediaHeight: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_height'],
      ),
      mediaDurationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_duration_ms'],
      ),
      waveform: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}waveform'],
      ),
      localPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_path'],
      ),
      played: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}played'],
      )!,
      replyToId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reply_to_id'],
      ),
      viewOnce: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}view_once'],
      )!,
      openedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}opened_ms'],
      ),
      deletedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_ms'],
      ),
      editedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}edited_ms'],
      ),
    );
  }

  @override
  $LocalMessagesTable createAlias(String alias) {
    return $LocalMessagesTable(attachedDatabase, alias);
  }
}

class LocalMessage extends DataClass implements Insertable<LocalMessage> {
  final String id;
  final String roomId;
  final String userId;
  final String body;
  final String kind;
  final String status;
  final String? failureReason;
  final int attempts;
  final int? nextAttemptAtMs;
  final int createdLocalMs;
  final int? serverCreatedMs;
  final int? expiresMs;
  final bool ackPending;
  final bool readPending;
  final String type;
  final String? mediaPath;
  final String? mediaName;
  final String? mediaMime;
  final int? mediaSize;
  final int? mediaWidth;
  final int? mediaHeight;
  final int? mediaDurationMs;

  /// Comma separated 0..31 levels, about 48 of them, to draw a voice note's waveform.
  final String? waveform;
  final String? localPath;

  /// Voice notes: this phone has played it (the dot next to the waveform).
  final bool played;

  /// The message this one answers (schema 3). The quote is drawn from this phone's copy.
  final String? replyToId;

  /// Photo that can be opened once (schema 4).
  final bool viewOnce;

  /// View once: when this phone opened it (the receiver), or when someone did (the sender).
  final int? openedMs;

  /// Deleted for everyone (schema 4). The text and file are gone; a tombstone shows instead.
  final int? deletedMs;

  /// Last successful edit, epoch milliseconds (schema 5). Null until the sender edits.
  final int? editedMs;
  const LocalMessage({
    required this.id,
    required this.roomId,
    required this.userId,
    required this.body,
    required this.kind,
    required this.status,
    this.failureReason,
    required this.attempts,
    this.nextAttemptAtMs,
    required this.createdLocalMs,
    this.serverCreatedMs,
    this.expiresMs,
    required this.ackPending,
    required this.readPending,
    required this.type,
    this.mediaPath,
    this.mediaName,
    this.mediaMime,
    this.mediaSize,
    this.mediaWidth,
    this.mediaHeight,
    this.mediaDurationMs,
    this.waveform,
    this.localPath,
    required this.played,
    this.replyToId,
    required this.viewOnce,
    this.openedMs,
    this.deletedMs,
    this.editedMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['room_id'] = Variable<String>(roomId);
    map['user_id'] = Variable<String>(userId);
    map['body'] = Variable<String>(body);
    map['kind'] = Variable<String>(kind);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || failureReason != null) {
      map['failure_reason'] = Variable<String>(failureReason);
    }
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || nextAttemptAtMs != null) {
      map['next_attempt_at_ms'] = Variable<int>(nextAttemptAtMs);
    }
    map['created_local_ms'] = Variable<int>(createdLocalMs);
    if (!nullToAbsent || serverCreatedMs != null) {
      map['server_created_ms'] = Variable<int>(serverCreatedMs);
    }
    if (!nullToAbsent || expiresMs != null) {
      map['expires_ms'] = Variable<int>(expiresMs);
    }
    map['ack_pending'] = Variable<bool>(ackPending);
    map['read_pending'] = Variable<bool>(readPending);
    map['type'] = Variable<String>(type);
    if (!nullToAbsent || mediaPath != null) {
      map['media_path'] = Variable<String>(mediaPath);
    }
    if (!nullToAbsent || mediaName != null) {
      map['media_name'] = Variable<String>(mediaName);
    }
    if (!nullToAbsent || mediaMime != null) {
      map['media_mime'] = Variable<String>(mediaMime);
    }
    if (!nullToAbsent || mediaSize != null) {
      map['media_size'] = Variable<int>(mediaSize);
    }
    if (!nullToAbsent || mediaWidth != null) {
      map['media_width'] = Variable<int>(mediaWidth);
    }
    if (!nullToAbsent || mediaHeight != null) {
      map['media_height'] = Variable<int>(mediaHeight);
    }
    if (!nullToAbsent || mediaDurationMs != null) {
      map['media_duration_ms'] = Variable<int>(mediaDurationMs);
    }
    if (!nullToAbsent || waveform != null) {
      map['waveform'] = Variable<String>(waveform);
    }
    if (!nullToAbsent || localPath != null) {
      map['local_path'] = Variable<String>(localPath);
    }
    map['played'] = Variable<bool>(played);
    if (!nullToAbsent || replyToId != null) {
      map['reply_to_id'] = Variable<String>(replyToId);
    }
    map['view_once'] = Variable<bool>(viewOnce);
    if (!nullToAbsent || openedMs != null) {
      map['opened_ms'] = Variable<int>(openedMs);
    }
    if (!nullToAbsent || deletedMs != null) {
      map['deleted_ms'] = Variable<int>(deletedMs);
    }
    if (!nullToAbsent || editedMs != null) {
      map['edited_ms'] = Variable<int>(editedMs);
    }
    return map;
  }

  LocalMessagesCompanion toCompanion(bool nullToAbsent) {
    return LocalMessagesCompanion(
      id: Value(id),
      roomId: Value(roomId),
      userId: Value(userId),
      body: Value(body),
      kind: Value(kind),
      status: Value(status),
      failureReason: failureReason == null && nullToAbsent
          ? const Value.absent()
          : Value(failureReason),
      attempts: Value(attempts),
      nextAttemptAtMs: nextAttemptAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(nextAttemptAtMs),
      createdLocalMs: Value(createdLocalMs),
      serverCreatedMs: serverCreatedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(serverCreatedMs),
      expiresMs: expiresMs == null && nullToAbsent
          ? const Value.absent()
          : Value(expiresMs),
      ackPending: Value(ackPending),
      readPending: Value(readPending),
      type: Value(type),
      mediaPath: mediaPath == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaPath),
      mediaName: mediaName == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaName),
      mediaMime: mediaMime == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaMime),
      mediaSize: mediaSize == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaSize),
      mediaWidth: mediaWidth == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaWidth),
      mediaHeight: mediaHeight == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaHeight),
      mediaDurationMs: mediaDurationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaDurationMs),
      waveform: waveform == null && nullToAbsent
          ? const Value.absent()
          : Value(waveform),
      localPath: localPath == null && nullToAbsent
          ? const Value.absent()
          : Value(localPath),
      played: Value(played),
      replyToId: replyToId == null && nullToAbsent
          ? const Value.absent()
          : Value(replyToId),
      viewOnce: Value(viewOnce),
      openedMs: openedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(openedMs),
      deletedMs: deletedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedMs),
      editedMs: editedMs == null && nullToAbsent
          ? const Value.absent()
          : Value(editedMs),
    );
  }

  factory LocalMessage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalMessage(
      id: serializer.fromJson<String>(json['id']),
      roomId: serializer.fromJson<String>(json['roomId']),
      userId: serializer.fromJson<String>(json['userId']),
      body: serializer.fromJson<String>(json['body']),
      kind: serializer.fromJson<String>(json['kind']),
      status: serializer.fromJson<String>(json['status']),
      failureReason: serializer.fromJson<String?>(json['failureReason']),
      attempts: serializer.fromJson<int>(json['attempts']),
      nextAttemptAtMs: serializer.fromJson<int?>(json['nextAttemptAtMs']),
      createdLocalMs: serializer.fromJson<int>(json['createdLocalMs']),
      serverCreatedMs: serializer.fromJson<int?>(json['serverCreatedMs']),
      expiresMs: serializer.fromJson<int?>(json['expiresMs']),
      ackPending: serializer.fromJson<bool>(json['ackPending']),
      readPending: serializer.fromJson<bool>(json['readPending']),
      type: serializer.fromJson<String>(json['type']),
      mediaPath: serializer.fromJson<String?>(json['mediaPath']),
      mediaName: serializer.fromJson<String?>(json['mediaName']),
      mediaMime: serializer.fromJson<String?>(json['mediaMime']),
      mediaSize: serializer.fromJson<int?>(json['mediaSize']),
      mediaWidth: serializer.fromJson<int?>(json['mediaWidth']),
      mediaHeight: serializer.fromJson<int?>(json['mediaHeight']),
      mediaDurationMs: serializer.fromJson<int?>(json['mediaDurationMs']),
      waveform: serializer.fromJson<String?>(json['waveform']),
      localPath: serializer.fromJson<String?>(json['localPath']),
      played: serializer.fromJson<bool>(json['played']),
      replyToId: serializer.fromJson<String?>(json['replyToId']),
      viewOnce: serializer.fromJson<bool>(json['viewOnce']),
      openedMs: serializer.fromJson<int?>(json['openedMs']),
      deletedMs: serializer.fromJson<int?>(json['deletedMs']),
      editedMs: serializer.fromJson<int?>(json['editedMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'roomId': serializer.toJson<String>(roomId),
      'userId': serializer.toJson<String>(userId),
      'body': serializer.toJson<String>(body),
      'kind': serializer.toJson<String>(kind),
      'status': serializer.toJson<String>(status),
      'failureReason': serializer.toJson<String?>(failureReason),
      'attempts': serializer.toJson<int>(attempts),
      'nextAttemptAtMs': serializer.toJson<int?>(nextAttemptAtMs),
      'createdLocalMs': serializer.toJson<int>(createdLocalMs),
      'serverCreatedMs': serializer.toJson<int?>(serverCreatedMs),
      'expiresMs': serializer.toJson<int?>(expiresMs),
      'ackPending': serializer.toJson<bool>(ackPending),
      'readPending': serializer.toJson<bool>(readPending),
      'type': serializer.toJson<String>(type),
      'mediaPath': serializer.toJson<String?>(mediaPath),
      'mediaName': serializer.toJson<String?>(mediaName),
      'mediaMime': serializer.toJson<String?>(mediaMime),
      'mediaSize': serializer.toJson<int?>(mediaSize),
      'mediaWidth': serializer.toJson<int?>(mediaWidth),
      'mediaHeight': serializer.toJson<int?>(mediaHeight),
      'mediaDurationMs': serializer.toJson<int?>(mediaDurationMs),
      'waveform': serializer.toJson<String?>(waveform),
      'localPath': serializer.toJson<String?>(localPath),
      'played': serializer.toJson<bool>(played),
      'replyToId': serializer.toJson<String?>(replyToId),
      'viewOnce': serializer.toJson<bool>(viewOnce),
      'openedMs': serializer.toJson<int?>(openedMs),
      'deletedMs': serializer.toJson<int?>(deletedMs),
      'editedMs': serializer.toJson<int?>(editedMs),
    };
  }

  LocalMessage copyWith({
    String? id,
    String? roomId,
    String? userId,
    String? body,
    String? kind,
    String? status,
    Value<String?> failureReason = const Value.absent(),
    int? attempts,
    Value<int?> nextAttemptAtMs = const Value.absent(),
    int? createdLocalMs,
    Value<int?> serverCreatedMs = const Value.absent(),
    Value<int?> expiresMs = const Value.absent(),
    bool? ackPending,
    bool? readPending,
    String? type,
    Value<String?> mediaPath = const Value.absent(),
    Value<String?> mediaName = const Value.absent(),
    Value<String?> mediaMime = const Value.absent(),
    Value<int?> mediaSize = const Value.absent(),
    Value<int?> mediaWidth = const Value.absent(),
    Value<int?> mediaHeight = const Value.absent(),
    Value<int?> mediaDurationMs = const Value.absent(),
    Value<String?> waveform = const Value.absent(),
    Value<String?> localPath = const Value.absent(),
    bool? played,
    Value<String?> replyToId = const Value.absent(),
    bool? viewOnce,
    Value<int?> openedMs = const Value.absent(),
    Value<int?> deletedMs = const Value.absent(),
    Value<int?> editedMs = const Value.absent(),
  }) => LocalMessage(
    id: id ?? this.id,
    roomId: roomId ?? this.roomId,
    userId: userId ?? this.userId,
    body: body ?? this.body,
    kind: kind ?? this.kind,
    status: status ?? this.status,
    failureReason: failureReason.present
        ? failureReason.value
        : this.failureReason,
    attempts: attempts ?? this.attempts,
    nextAttemptAtMs: nextAttemptAtMs.present
        ? nextAttemptAtMs.value
        : this.nextAttemptAtMs,
    createdLocalMs: createdLocalMs ?? this.createdLocalMs,
    serverCreatedMs: serverCreatedMs.present
        ? serverCreatedMs.value
        : this.serverCreatedMs,
    expiresMs: expiresMs.present ? expiresMs.value : this.expiresMs,
    ackPending: ackPending ?? this.ackPending,
    readPending: readPending ?? this.readPending,
    type: type ?? this.type,
    mediaPath: mediaPath.present ? mediaPath.value : this.mediaPath,
    mediaName: mediaName.present ? mediaName.value : this.mediaName,
    mediaMime: mediaMime.present ? mediaMime.value : this.mediaMime,
    mediaSize: mediaSize.present ? mediaSize.value : this.mediaSize,
    mediaWidth: mediaWidth.present ? mediaWidth.value : this.mediaWidth,
    mediaHeight: mediaHeight.present ? mediaHeight.value : this.mediaHeight,
    mediaDurationMs: mediaDurationMs.present
        ? mediaDurationMs.value
        : this.mediaDurationMs,
    waveform: waveform.present ? waveform.value : this.waveform,
    localPath: localPath.present ? localPath.value : this.localPath,
    played: played ?? this.played,
    replyToId: replyToId.present ? replyToId.value : this.replyToId,
    viewOnce: viewOnce ?? this.viewOnce,
    openedMs: openedMs.present ? openedMs.value : this.openedMs,
    deletedMs: deletedMs.present ? deletedMs.value : this.deletedMs,
    editedMs: editedMs.present ? editedMs.value : this.editedMs,
  );
  LocalMessage copyWithCompanion(LocalMessagesCompanion data) {
    return LocalMessage(
      id: data.id.present ? data.id.value : this.id,
      roomId: data.roomId.present ? data.roomId.value : this.roomId,
      userId: data.userId.present ? data.userId.value : this.userId,
      body: data.body.present ? data.body.value : this.body,
      kind: data.kind.present ? data.kind.value : this.kind,
      status: data.status.present ? data.status.value : this.status,
      failureReason: data.failureReason.present
          ? data.failureReason.value
          : this.failureReason,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      nextAttemptAtMs: data.nextAttemptAtMs.present
          ? data.nextAttemptAtMs.value
          : this.nextAttemptAtMs,
      createdLocalMs: data.createdLocalMs.present
          ? data.createdLocalMs.value
          : this.createdLocalMs,
      serverCreatedMs: data.serverCreatedMs.present
          ? data.serverCreatedMs.value
          : this.serverCreatedMs,
      expiresMs: data.expiresMs.present ? data.expiresMs.value : this.expiresMs,
      ackPending: data.ackPending.present
          ? data.ackPending.value
          : this.ackPending,
      readPending: data.readPending.present
          ? data.readPending.value
          : this.readPending,
      type: data.type.present ? data.type.value : this.type,
      mediaPath: data.mediaPath.present ? data.mediaPath.value : this.mediaPath,
      mediaName: data.mediaName.present ? data.mediaName.value : this.mediaName,
      mediaMime: data.mediaMime.present ? data.mediaMime.value : this.mediaMime,
      mediaSize: data.mediaSize.present ? data.mediaSize.value : this.mediaSize,
      mediaWidth: data.mediaWidth.present
          ? data.mediaWidth.value
          : this.mediaWidth,
      mediaHeight: data.mediaHeight.present
          ? data.mediaHeight.value
          : this.mediaHeight,
      mediaDurationMs: data.mediaDurationMs.present
          ? data.mediaDurationMs.value
          : this.mediaDurationMs,
      waveform: data.waveform.present ? data.waveform.value : this.waveform,
      localPath: data.localPath.present ? data.localPath.value : this.localPath,
      played: data.played.present ? data.played.value : this.played,
      replyToId: data.replyToId.present ? data.replyToId.value : this.replyToId,
      viewOnce: data.viewOnce.present ? data.viewOnce.value : this.viewOnce,
      openedMs: data.openedMs.present ? data.openedMs.value : this.openedMs,
      deletedMs: data.deletedMs.present ? data.deletedMs.value : this.deletedMs,
      editedMs: data.editedMs.present ? data.editedMs.value : this.editedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalMessage(')
          ..write('id: $id, ')
          ..write('roomId: $roomId, ')
          ..write('userId: $userId, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('failureReason: $failureReason, ')
          ..write('attempts: $attempts, ')
          ..write('nextAttemptAtMs: $nextAttemptAtMs, ')
          ..write('createdLocalMs: $createdLocalMs, ')
          ..write('serverCreatedMs: $serverCreatedMs, ')
          ..write('expiresMs: $expiresMs, ')
          ..write('ackPending: $ackPending, ')
          ..write('readPending: $readPending, ')
          ..write('type: $type, ')
          ..write('mediaPath: $mediaPath, ')
          ..write('mediaName: $mediaName, ')
          ..write('mediaMime: $mediaMime, ')
          ..write('mediaSize: $mediaSize, ')
          ..write('mediaWidth: $mediaWidth, ')
          ..write('mediaHeight: $mediaHeight, ')
          ..write('mediaDurationMs: $mediaDurationMs, ')
          ..write('waveform: $waveform, ')
          ..write('localPath: $localPath, ')
          ..write('played: $played, ')
          ..write('replyToId: $replyToId, ')
          ..write('viewOnce: $viewOnce, ')
          ..write('openedMs: $openedMs, ')
          ..write('deletedMs: $deletedMs, ')
          ..write('editedMs: $editedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    roomId,
    userId,
    body,
    kind,
    status,
    failureReason,
    attempts,
    nextAttemptAtMs,
    createdLocalMs,
    serverCreatedMs,
    expiresMs,
    ackPending,
    readPending,
    type,
    mediaPath,
    mediaName,
    mediaMime,
    mediaSize,
    mediaWidth,
    mediaHeight,
    mediaDurationMs,
    waveform,
    localPath,
    played,
    replyToId,
    viewOnce,
    openedMs,
    deletedMs,
    editedMs,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalMessage &&
          other.id == this.id &&
          other.roomId == this.roomId &&
          other.userId == this.userId &&
          other.body == this.body &&
          other.kind == this.kind &&
          other.status == this.status &&
          other.failureReason == this.failureReason &&
          other.attempts == this.attempts &&
          other.nextAttemptAtMs == this.nextAttemptAtMs &&
          other.createdLocalMs == this.createdLocalMs &&
          other.serverCreatedMs == this.serverCreatedMs &&
          other.expiresMs == this.expiresMs &&
          other.ackPending == this.ackPending &&
          other.readPending == this.readPending &&
          other.type == this.type &&
          other.mediaPath == this.mediaPath &&
          other.mediaName == this.mediaName &&
          other.mediaMime == this.mediaMime &&
          other.mediaSize == this.mediaSize &&
          other.mediaWidth == this.mediaWidth &&
          other.mediaHeight == this.mediaHeight &&
          other.mediaDurationMs == this.mediaDurationMs &&
          other.waveform == this.waveform &&
          other.localPath == this.localPath &&
          other.played == this.played &&
          other.replyToId == this.replyToId &&
          other.viewOnce == this.viewOnce &&
          other.openedMs == this.openedMs &&
          other.deletedMs == this.deletedMs &&
          other.editedMs == this.editedMs);
}

class LocalMessagesCompanion extends UpdateCompanion<LocalMessage> {
  final Value<String> id;
  final Value<String> roomId;
  final Value<String> userId;
  final Value<String> body;
  final Value<String> kind;
  final Value<String> status;
  final Value<String?> failureReason;
  final Value<int> attempts;
  final Value<int?> nextAttemptAtMs;
  final Value<int> createdLocalMs;
  final Value<int?> serverCreatedMs;
  final Value<int?> expiresMs;
  final Value<bool> ackPending;
  final Value<bool> readPending;
  final Value<String> type;
  final Value<String?> mediaPath;
  final Value<String?> mediaName;
  final Value<String?> mediaMime;
  final Value<int?> mediaSize;
  final Value<int?> mediaWidth;
  final Value<int?> mediaHeight;
  final Value<int?> mediaDurationMs;
  final Value<String?> waveform;
  final Value<String?> localPath;
  final Value<bool> played;
  final Value<String?> replyToId;
  final Value<bool> viewOnce;
  final Value<int?> openedMs;
  final Value<int?> deletedMs;
  final Value<int?> editedMs;
  final Value<int> rowid;
  const LocalMessagesCompanion({
    this.id = const Value.absent(),
    this.roomId = const Value.absent(),
    this.userId = const Value.absent(),
    this.body = const Value.absent(),
    this.kind = const Value.absent(),
    this.status = const Value.absent(),
    this.failureReason = const Value.absent(),
    this.attempts = const Value.absent(),
    this.nextAttemptAtMs = const Value.absent(),
    this.createdLocalMs = const Value.absent(),
    this.serverCreatedMs = const Value.absent(),
    this.expiresMs = const Value.absent(),
    this.ackPending = const Value.absent(),
    this.readPending = const Value.absent(),
    this.type = const Value.absent(),
    this.mediaPath = const Value.absent(),
    this.mediaName = const Value.absent(),
    this.mediaMime = const Value.absent(),
    this.mediaSize = const Value.absent(),
    this.mediaWidth = const Value.absent(),
    this.mediaHeight = const Value.absent(),
    this.mediaDurationMs = const Value.absent(),
    this.waveform = const Value.absent(),
    this.localPath = const Value.absent(),
    this.played = const Value.absent(),
    this.replyToId = const Value.absent(),
    this.viewOnce = const Value.absent(),
    this.openedMs = const Value.absent(),
    this.deletedMs = const Value.absent(),
    this.editedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalMessagesCompanion.insert({
    required String id,
    required String roomId,
    required String userId,
    required String body,
    this.kind = const Value.absent(),
    this.status = const Value.absent(),
    this.failureReason = const Value.absent(),
    this.attempts = const Value.absent(),
    this.nextAttemptAtMs = const Value.absent(),
    required int createdLocalMs,
    this.serverCreatedMs = const Value.absent(),
    this.expiresMs = const Value.absent(),
    this.ackPending = const Value.absent(),
    this.readPending = const Value.absent(),
    this.type = const Value.absent(),
    this.mediaPath = const Value.absent(),
    this.mediaName = const Value.absent(),
    this.mediaMime = const Value.absent(),
    this.mediaSize = const Value.absent(),
    this.mediaWidth = const Value.absent(),
    this.mediaHeight = const Value.absent(),
    this.mediaDurationMs = const Value.absent(),
    this.waveform = const Value.absent(),
    this.localPath = const Value.absent(),
    this.played = const Value.absent(),
    this.replyToId = const Value.absent(),
    this.viewOnce = const Value.absent(),
    this.openedMs = const Value.absent(),
    this.deletedMs = const Value.absent(),
    this.editedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       roomId = Value(roomId),
       userId = Value(userId),
       body = Value(body),
       createdLocalMs = Value(createdLocalMs);
  static Insertable<LocalMessage> custom({
    Expression<String>? id,
    Expression<String>? roomId,
    Expression<String>? userId,
    Expression<String>? body,
    Expression<String>? kind,
    Expression<String>? status,
    Expression<String>? failureReason,
    Expression<int>? attempts,
    Expression<int>? nextAttemptAtMs,
    Expression<int>? createdLocalMs,
    Expression<int>? serverCreatedMs,
    Expression<int>? expiresMs,
    Expression<bool>? ackPending,
    Expression<bool>? readPending,
    Expression<String>? type,
    Expression<String>? mediaPath,
    Expression<String>? mediaName,
    Expression<String>? mediaMime,
    Expression<int>? mediaSize,
    Expression<int>? mediaWidth,
    Expression<int>? mediaHeight,
    Expression<int>? mediaDurationMs,
    Expression<String>? waveform,
    Expression<String>? localPath,
    Expression<bool>? played,
    Expression<String>? replyToId,
    Expression<bool>? viewOnce,
    Expression<int>? openedMs,
    Expression<int>? deletedMs,
    Expression<int>? editedMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (roomId != null) 'room_id': roomId,
      if (userId != null) 'user_id': userId,
      if (body != null) 'body': body,
      if (kind != null) 'kind': kind,
      if (status != null) 'status': status,
      if (failureReason != null) 'failure_reason': failureReason,
      if (attempts != null) 'attempts': attempts,
      if (nextAttemptAtMs != null) 'next_attempt_at_ms': nextAttemptAtMs,
      if (createdLocalMs != null) 'created_local_ms': createdLocalMs,
      if (serverCreatedMs != null) 'server_created_ms': serverCreatedMs,
      if (expiresMs != null) 'expires_ms': expiresMs,
      if (ackPending != null) 'ack_pending': ackPending,
      if (readPending != null) 'read_pending': readPending,
      if (type != null) 'type': type,
      if (mediaPath != null) 'media_path': mediaPath,
      if (mediaName != null) 'media_name': mediaName,
      if (mediaMime != null) 'media_mime': mediaMime,
      if (mediaSize != null) 'media_size': mediaSize,
      if (mediaWidth != null) 'media_width': mediaWidth,
      if (mediaHeight != null) 'media_height': mediaHeight,
      if (mediaDurationMs != null) 'media_duration_ms': mediaDurationMs,
      if (waveform != null) 'waveform': waveform,
      if (localPath != null) 'local_path': localPath,
      if (played != null) 'played': played,
      if (replyToId != null) 'reply_to_id': replyToId,
      if (viewOnce != null) 'view_once': viewOnce,
      if (openedMs != null) 'opened_ms': openedMs,
      if (deletedMs != null) 'deleted_ms': deletedMs,
      if (editedMs != null) 'edited_ms': editedMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalMessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? roomId,
    Value<String>? userId,
    Value<String>? body,
    Value<String>? kind,
    Value<String>? status,
    Value<String?>? failureReason,
    Value<int>? attempts,
    Value<int?>? nextAttemptAtMs,
    Value<int>? createdLocalMs,
    Value<int?>? serverCreatedMs,
    Value<int?>? expiresMs,
    Value<bool>? ackPending,
    Value<bool>? readPending,
    Value<String>? type,
    Value<String?>? mediaPath,
    Value<String?>? mediaName,
    Value<String?>? mediaMime,
    Value<int?>? mediaSize,
    Value<int?>? mediaWidth,
    Value<int?>? mediaHeight,
    Value<int?>? mediaDurationMs,
    Value<String?>? waveform,
    Value<String?>? localPath,
    Value<bool>? played,
    Value<String?>? replyToId,
    Value<bool>? viewOnce,
    Value<int?>? openedMs,
    Value<int?>? deletedMs,
    Value<int?>? editedMs,
    Value<int>? rowid,
  }) {
    return LocalMessagesCompanion(
      id: id ?? this.id,
      roomId: roomId ?? this.roomId,
      userId: userId ?? this.userId,
      body: body ?? this.body,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      failureReason: failureReason ?? this.failureReason,
      attempts: attempts ?? this.attempts,
      nextAttemptAtMs: nextAttemptAtMs ?? this.nextAttemptAtMs,
      createdLocalMs: createdLocalMs ?? this.createdLocalMs,
      serverCreatedMs: serverCreatedMs ?? this.serverCreatedMs,
      expiresMs: expiresMs ?? this.expiresMs,
      ackPending: ackPending ?? this.ackPending,
      readPending: readPending ?? this.readPending,
      type: type ?? this.type,
      mediaPath: mediaPath ?? this.mediaPath,
      mediaName: mediaName ?? this.mediaName,
      mediaMime: mediaMime ?? this.mediaMime,
      mediaSize: mediaSize ?? this.mediaSize,
      mediaWidth: mediaWidth ?? this.mediaWidth,
      mediaHeight: mediaHeight ?? this.mediaHeight,
      mediaDurationMs: mediaDurationMs ?? this.mediaDurationMs,
      waveform: waveform ?? this.waveform,
      localPath: localPath ?? this.localPath,
      played: played ?? this.played,
      replyToId: replyToId ?? this.replyToId,
      viewOnce: viewOnce ?? this.viewOnce,
      openedMs: openedMs ?? this.openedMs,
      deletedMs: deletedMs ?? this.deletedMs,
      editedMs: editedMs ?? this.editedMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (roomId.present) {
      map['room_id'] = Variable<String>(roomId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (failureReason.present) {
      map['failure_reason'] = Variable<String>(failureReason.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (nextAttemptAtMs.present) {
      map['next_attempt_at_ms'] = Variable<int>(nextAttemptAtMs.value);
    }
    if (createdLocalMs.present) {
      map['created_local_ms'] = Variable<int>(createdLocalMs.value);
    }
    if (serverCreatedMs.present) {
      map['server_created_ms'] = Variable<int>(serverCreatedMs.value);
    }
    if (expiresMs.present) {
      map['expires_ms'] = Variable<int>(expiresMs.value);
    }
    if (ackPending.present) {
      map['ack_pending'] = Variable<bool>(ackPending.value);
    }
    if (readPending.present) {
      map['read_pending'] = Variable<bool>(readPending.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (mediaPath.present) {
      map['media_path'] = Variable<String>(mediaPath.value);
    }
    if (mediaName.present) {
      map['media_name'] = Variable<String>(mediaName.value);
    }
    if (mediaMime.present) {
      map['media_mime'] = Variable<String>(mediaMime.value);
    }
    if (mediaSize.present) {
      map['media_size'] = Variable<int>(mediaSize.value);
    }
    if (mediaWidth.present) {
      map['media_width'] = Variable<int>(mediaWidth.value);
    }
    if (mediaHeight.present) {
      map['media_height'] = Variable<int>(mediaHeight.value);
    }
    if (mediaDurationMs.present) {
      map['media_duration_ms'] = Variable<int>(mediaDurationMs.value);
    }
    if (waveform.present) {
      map['waveform'] = Variable<String>(waveform.value);
    }
    if (localPath.present) {
      map['local_path'] = Variable<String>(localPath.value);
    }
    if (played.present) {
      map['played'] = Variable<bool>(played.value);
    }
    if (replyToId.present) {
      map['reply_to_id'] = Variable<String>(replyToId.value);
    }
    if (viewOnce.present) {
      map['view_once'] = Variable<bool>(viewOnce.value);
    }
    if (openedMs.present) {
      map['opened_ms'] = Variable<int>(openedMs.value);
    }
    if (deletedMs.present) {
      map['deleted_ms'] = Variable<int>(deletedMs.value);
    }
    if (editedMs.present) {
      map['edited_ms'] = Variable<int>(editedMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalMessagesCompanion(')
          ..write('id: $id, ')
          ..write('roomId: $roomId, ')
          ..write('userId: $userId, ')
          ..write('body: $body, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('failureReason: $failureReason, ')
          ..write('attempts: $attempts, ')
          ..write('nextAttemptAtMs: $nextAttemptAtMs, ')
          ..write('createdLocalMs: $createdLocalMs, ')
          ..write('serverCreatedMs: $serverCreatedMs, ')
          ..write('expiresMs: $expiresMs, ')
          ..write('ackPending: $ackPending, ')
          ..write('readPending: $readPending, ')
          ..write('type: $type, ')
          ..write('mediaPath: $mediaPath, ')
          ..write('mediaName: $mediaName, ')
          ..write('mediaMime: $mediaMime, ')
          ..write('mediaSize: $mediaSize, ')
          ..write('mediaWidth: $mediaWidth, ')
          ..write('mediaHeight: $mediaHeight, ')
          ..write('mediaDurationMs: $mediaDurationMs, ')
          ..write('waveform: $waveform, ')
          ..write('localPath: $localPath, ')
          ..write('played: $played, ')
          ..write('replyToId: $replyToId, ')
          ..write('viewOnce: $viewOnce, ')
          ..write('openedMs: $openedMs, ')
          ..write('deletedMs: $deletedMs, ')
          ..write('editedMs: $editedMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalReactionsTable extends LocalReactions
    with TableInfo<$LocalReactionsTable, LocalReaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalReactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roomIdMeta = const VerificationMeta('roomId');
  @override
  late final GeneratedColumn<String> roomId = GeneratedColumn<String>(
    'room_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emojiMeta = const VerificationMeta('emoji');
  @override
  late final GeneratedColumn<String> emoji = GeneratedColumn<String>(
    'emoji',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMsMeta = const VerificationMeta(
    'updatedMs',
  );
  @override
  late final GeneratedColumn<int> updatedMs = GeneratedColumn<int>(
    'updated_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    messageId,
    userId,
    roomId,
    emoji,
    updatedMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_reactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalReaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('room_id')) {
      context.handle(
        _roomIdMeta,
        roomId.isAcceptableOrUnknown(data['room_id']!, _roomIdMeta),
      );
    } else if (isInserting) {
      context.missing(_roomIdMeta);
    }
    if (data.containsKey('emoji')) {
      context.handle(
        _emojiMeta,
        emoji.isAcceptableOrUnknown(data['emoji']!, _emojiMeta),
      );
    } else if (isInserting) {
      context.missing(_emojiMeta);
    }
    if (data.containsKey('updated_ms')) {
      context.handle(
        _updatedMsMeta,
        updatedMs.isAcceptableOrUnknown(data['updated_ms']!, _updatedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {messageId, userId};
  @override
  LocalReaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalReaction(
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      roomId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}room_id'],
      )!,
      emoji: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}emoji'],
      )!,
      updatedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_ms'],
      )!,
    );
  }

  @override
  $LocalReactionsTable createAlias(String alias) {
    return $LocalReactionsTable(attachedDatabase, alias);
  }
}

class LocalReaction extends DataClass implements Insertable<LocalReaction> {
  final String messageId;
  final String userId;
  final String roomId;
  final String emoji;
  final int updatedMs;
  const LocalReaction({
    required this.messageId,
    required this.userId,
    required this.roomId,
    required this.emoji,
    required this.updatedMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['message_id'] = Variable<String>(messageId);
    map['user_id'] = Variable<String>(userId);
    map['room_id'] = Variable<String>(roomId);
    map['emoji'] = Variable<String>(emoji);
    map['updated_ms'] = Variable<int>(updatedMs);
    return map;
  }

  LocalReactionsCompanion toCompanion(bool nullToAbsent) {
    return LocalReactionsCompanion(
      messageId: Value(messageId),
      userId: Value(userId),
      roomId: Value(roomId),
      emoji: Value(emoji),
      updatedMs: Value(updatedMs),
    );
  }

  factory LocalReaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalReaction(
      messageId: serializer.fromJson<String>(json['messageId']),
      userId: serializer.fromJson<String>(json['userId']),
      roomId: serializer.fromJson<String>(json['roomId']),
      emoji: serializer.fromJson<String>(json['emoji']),
      updatedMs: serializer.fromJson<int>(json['updatedMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'messageId': serializer.toJson<String>(messageId),
      'userId': serializer.toJson<String>(userId),
      'roomId': serializer.toJson<String>(roomId),
      'emoji': serializer.toJson<String>(emoji),
      'updatedMs': serializer.toJson<int>(updatedMs),
    };
  }

  LocalReaction copyWith({
    String? messageId,
    String? userId,
    String? roomId,
    String? emoji,
    int? updatedMs,
  }) => LocalReaction(
    messageId: messageId ?? this.messageId,
    userId: userId ?? this.userId,
    roomId: roomId ?? this.roomId,
    emoji: emoji ?? this.emoji,
    updatedMs: updatedMs ?? this.updatedMs,
  );
  LocalReaction copyWithCompanion(LocalReactionsCompanion data) {
    return LocalReaction(
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      userId: data.userId.present ? data.userId.value : this.userId,
      roomId: data.roomId.present ? data.roomId.value : this.roomId,
      emoji: data.emoji.present ? data.emoji.value : this.emoji,
      updatedMs: data.updatedMs.present ? data.updatedMs.value : this.updatedMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalReaction(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('roomId: $roomId, ')
          ..write('emoji: $emoji, ')
          ..write('updatedMs: $updatedMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(messageId, userId, roomId, emoji, updatedMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalReaction &&
          other.messageId == this.messageId &&
          other.userId == this.userId &&
          other.roomId == this.roomId &&
          other.emoji == this.emoji &&
          other.updatedMs == this.updatedMs);
}

class LocalReactionsCompanion extends UpdateCompanion<LocalReaction> {
  final Value<String> messageId;
  final Value<String> userId;
  final Value<String> roomId;
  final Value<String> emoji;
  final Value<int> updatedMs;
  final Value<int> rowid;
  const LocalReactionsCompanion({
    this.messageId = const Value.absent(),
    this.userId = const Value.absent(),
    this.roomId = const Value.absent(),
    this.emoji = const Value.absent(),
    this.updatedMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalReactionsCompanion.insert({
    required String messageId,
    required String userId,
    required String roomId,
    required String emoji,
    required int updatedMs,
    this.rowid = const Value.absent(),
  }) : messageId = Value(messageId),
       userId = Value(userId),
       roomId = Value(roomId),
       emoji = Value(emoji),
       updatedMs = Value(updatedMs);
  static Insertable<LocalReaction> custom({
    Expression<String>? messageId,
    Expression<String>? userId,
    Expression<String>? roomId,
    Expression<String>? emoji,
    Expression<int>? updatedMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (messageId != null) 'message_id': messageId,
      if (userId != null) 'user_id': userId,
      if (roomId != null) 'room_id': roomId,
      if (emoji != null) 'emoji': emoji,
      if (updatedMs != null) 'updated_ms': updatedMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalReactionsCompanion copyWith({
    Value<String>? messageId,
    Value<String>? userId,
    Value<String>? roomId,
    Value<String>? emoji,
    Value<int>? updatedMs,
    Value<int>? rowid,
  }) {
    return LocalReactionsCompanion(
      messageId: messageId ?? this.messageId,
      userId: userId ?? this.userId,
      roomId: roomId ?? this.roomId,
      emoji: emoji ?? this.emoji,
      updatedMs: updatedMs ?? this.updatedMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (roomId.present) {
      map['room_id'] = Variable<String>(roomId.value);
    }
    if (emoji.present) {
      map['emoji'] = Variable<String>(emoji.value);
    }
    if (updatedMs.present) {
      map['updated_ms'] = Variable<int>(updatedMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalReactionsCompanion(')
          ..write('messageId: $messageId, ')
          ..write('userId: $userId, ')
          ..write('roomId: $roomId, ')
          ..write('emoji: $emoji, ')
          ..write('updatedMs: $updatedMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LocalMessagesTable localMessages = $LocalMessagesTable(this);
  late final $LocalReactionsTable localReactions = $LocalReactionsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    localMessages,
    localReactions,
  ];
}

typedef $$LocalMessagesTableCreateCompanionBuilder =
    LocalMessagesCompanion Function({
      required String id,
      required String roomId,
      required String userId,
      required String body,
      Value<String> kind,
      Value<String> status,
      Value<String?> failureReason,
      Value<int> attempts,
      Value<int?> nextAttemptAtMs,
      required int createdLocalMs,
      Value<int?> serverCreatedMs,
      Value<int?> expiresMs,
      Value<bool> ackPending,
      Value<bool> readPending,
      Value<String> type,
      Value<String?> mediaPath,
      Value<String?> mediaName,
      Value<String?> mediaMime,
      Value<int?> mediaSize,
      Value<int?> mediaWidth,
      Value<int?> mediaHeight,
      Value<int?> mediaDurationMs,
      Value<String?> waveform,
      Value<String?> localPath,
      Value<bool> played,
      Value<String?> replyToId,
      Value<bool> viewOnce,
      Value<int?> openedMs,
      Value<int?> deletedMs,
      Value<int?> editedMs,
      Value<int> rowid,
    });
typedef $$LocalMessagesTableUpdateCompanionBuilder =
    LocalMessagesCompanion Function({
      Value<String> id,
      Value<String> roomId,
      Value<String> userId,
      Value<String> body,
      Value<String> kind,
      Value<String> status,
      Value<String?> failureReason,
      Value<int> attempts,
      Value<int?> nextAttemptAtMs,
      Value<int> createdLocalMs,
      Value<int?> serverCreatedMs,
      Value<int?> expiresMs,
      Value<bool> ackPending,
      Value<bool> readPending,
      Value<String> type,
      Value<String?> mediaPath,
      Value<String?> mediaName,
      Value<String?> mediaMime,
      Value<int?> mediaSize,
      Value<int?> mediaWidth,
      Value<int?> mediaHeight,
      Value<int?> mediaDurationMs,
      Value<String?> waveform,
      Value<String?> localPath,
      Value<bool> played,
      Value<String?> replyToId,
      Value<bool> viewOnce,
      Value<int?> openedMs,
      Value<int?> deletedMs,
      Value<int?> editedMs,
      Value<int> rowid,
    });

class $$LocalMessagesTableFilterComposer
    extends Composer<_$AppDatabase, $LocalMessagesTable> {
  $$LocalMessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get roomId => $composableBuilder(
    column: $table.roomId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureReason => $composableBuilder(
    column: $table.failureReason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get nextAttemptAtMs => $composableBuilder(
    column: $table.nextAttemptAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdLocalMs => $composableBuilder(
    column: $table.createdLocalMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverCreatedMs => $composableBuilder(
    column: $table.serverCreatedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresMs => $composableBuilder(
    column: $table.expiresMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get ackPending => $composableBuilder(
    column: $table.ackPending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get readPending => $composableBuilder(
    column: $table.readPending,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaPath => $composableBuilder(
    column: $table.mediaPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaName => $composableBuilder(
    column: $table.mediaName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaMime => $composableBuilder(
    column: $table.mediaMime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mediaSize => $composableBuilder(
    column: $table.mediaSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mediaWidth => $composableBuilder(
    column: $table.mediaWidth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mediaHeight => $composableBuilder(
    column: $table.mediaHeight,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mediaDurationMs => $composableBuilder(
    column: $table.mediaDurationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get waveform => $composableBuilder(
    column: $table.waveform,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get played => $composableBuilder(
    column: $table.played,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get replyToId => $composableBuilder(
    column: $table.replyToId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get viewOnce => $composableBuilder(
    column: $table.viewOnce,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get openedMs => $composableBuilder(
    column: $table.openedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedMs => $composableBuilder(
    column: $table.deletedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get editedMs => $composableBuilder(
    column: $table.editedMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalMessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalMessagesTable> {
  $$LocalMessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get roomId => $composableBuilder(
    column: $table.roomId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureReason => $composableBuilder(
    column: $table.failureReason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get nextAttemptAtMs => $composableBuilder(
    column: $table.nextAttemptAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdLocalMs => $composableBuilder(
    column: $table.createdLocalMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverCreatedMs => $composableBuilder(
    column: $table.serverCreatedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresMs => $composableBuilder(
    column: $table.expiresMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get ackPending => $composableBuilder(
    column: $table.ackPending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get readPending => $composableBuilder(
    column: $table.readPending,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaPath => $composableBuilder(
    column: $table.mediaPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaName => $composableBuilder(
    column: $table.mediaName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaMime => $composableBuilder(
    column: $table.mediaMime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mediaSize => $composableBuilder(
    column: $table.mediaSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mediaWidth => $composableBuilder(
    column: $table.mediaWidth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mediaHeight => $composableBuilder(
    column: $table.mediaHeight,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mediaDurationMs => $composableBuilder(
    column: $table.mediaDurationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get waveform => $composableBuilder(
    column: $table.waveform,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get played => $composableBuilder(
    column: $table.played,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get replyToId => $composableBuilder(
    column: $table.replyToId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get viewOnce => $composableBuilder(
    column: $table.viewOnce,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get openedMs => $composableBuilder(
    column: $table.openedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedMs => $composableBuilder(
    column: $table.deletedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get editedMs => $composableBuilder(
    column: $table.editedMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalMessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalMessagesTable> {
  $$LocalMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get roomId =>
      $composableBuilder(column: $table.roomId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get failureReason => $composableBuilder(
    column: $table.failureReason,
    builder: (column) => column,
  );

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<int> get nextAttemptAtMs => $composableBuilder(
    column: $table.nextAttemptAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdLocalMs => $composableBuilder(
    column: $table.createdLocalMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get serverCreatedMs => $composableBuilder(
    column: $table.serverCreatedMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get expiresMs =>
      $composableBuilder(column: $table.expiresMs, builder: (column) => column);

  GeneratedColumn<bool> get ackPending => $composableBuilder(
    column: $table.ackPending,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get readPending => $composableBuilder(
    column: $table.readPending,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get mediaPath =>
      $composableBuilder(column: $table.mediaPath, builder: (column) => column);

  GeneratedColumn<String> get mediaName =>
      $composableBuilder(column: $table.mediaName, builder: (column) => column);

  GeneratedColumn<String> get mediaMime =>
      $composableBuilder(column: $table.mediaMime, builder: (column) => column);

  GeneratedColumn<int> get mediaSize =>
      $composableBuilder(column: $table.mediaSize, builder: (column) => column);

  GeneratedColumn<int> get mediaWidth => $composableBuilder(
    column: $table.mediaWidth,
    builder: (column) => column,
  );

  GeneratedColumn<int> get mediaHeight => $composableBuilder(
    column: $table.mediaHeight,
    builder: (column) => column,
  );

  GeneratedColumn<int> get mediaDurationMs => $composableBuilder(
    column: $table.mediaDurationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get waveform =>
      $composableBuilder(column: $table.waveform, builder: (column) => column);

  GeneratedColumn<String> get localPath =>
      $composableBuilder(column: $table.localPath, builder: (column) => column);

  GeneratedColumn<bool> get played =>
      $composableBuilder(column: $table.played, builder: (column) => column);

  GeneratedColumn<String> get replyToId =>
      $composableBuilder(column: $table.replyToId, builder: (column) => column);

  GeneratedColumn<bool> get viewOnce =>
      $composableBuilder(column: $table.viewOnce, builder: (column) => column);

  GeneratedColumn<int> get openedMs =>
      $composableBuilder(column: $table.openedMs, builder: (column) => column);

  GeneratedColumn<int> get deletedMs =>
      $composableBuilder(column: $table.deletedMs, builder: (column) => column);

  GeneratedColumn<int> get editedMs =>
      $composableBuilder(column: $table.editedMs, builder: (column) => column);
}

class $$LocalMessagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalMessagesTable,
          LocalMessage,
          $$LocalMessagesTableFilterComposer,
          $$LocalMessagesTableOrderingComposer,
          $$LocalMessagesTableAnnotationComposer,
          $$LocalMessagesTableCreateCompanionBuilder,
          $$LocalMessagesTableUpdateCompanionBuilder,
          (
            LocalMessage,
            BaseReferences<_$AppDatabase, $LocalMessagesTable, LocalMessage>,
          ),
          LocalMessage,
          PrefetchHooks Function()
        > {
  $$LocalMessagesTableTableManager(_$AppDatabase db, $LocalMessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalMessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalMessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalMessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> roomId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> failureReason = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int?> nextAttemptAtMs = const Value.absent(),
                Value<int> createdLocalMs = const Value.absent(),
                Value<int?> serverCreatedMs = const Value.absent(),
                Value<int?> expiresMs = const Value.absent(),
                Value<bool> ackPending = const Value.absent(),
                Value<bool> readPending = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String?> mediaPath = const Value.absent(),
                Value<String?> mediaName = const Value.absent(),
                Value<String?> mediaMime = const Value.absent(),
                Value<int?> mediaSize = const Value.absent(),
                Value<int?> mediaWidth = const Value.absent(),
                Value<int?> mediaHeight = const Value.absent(),
                Value<int?> mediaDurationMs = const Value.absent(),
                Value<String?> waveform = const Value.absent(),
                Value<String?> localPath = const Value.absent(),
                Value<bool> played = const Value.absent(),
                Value<String?> replyToId = const Value.absent(),
                Value<bool> viewOnce = const Value.absent(),
                Value<int?> openedMs = const Value.absent(),
                Value<int?> deletedMs = const Value.absent(),
                Value<int?> editedMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalMessagesCompanion(
                id: id,
                roomId: roomId,
                userId: userId,
                body: body,
                kind: kind,
                status: status,
                failureReason: failureReason,
                attempts: attempts,
                nextAttemptAtMs: nextAttemptAtMs,
                createdLocalMs: createdLocalMs,
                serverCreatedMs: serverCreatedMs,
                expiresMs: expiresMs,
                ackPending: ackPending,
                readPending: readPending,
                type: type,
                mediaPath: mediaPath,
                mediaName: mediaName,
                mediaMime: mediaMime,
                mediaSize: mediaSize,
                mediaWidth: mediaWidth,
                mediaHeight: mediaHeight,
                mediaDurationMs: mediaDurationMs,
                waveform: waveform,
                localPath: localPath,
                played: played,
                replyToId: replyToId,
                viewOnce: viewOnce,
                openedMs: openedMs,
                deletedMs: deletedMs,
                editedMs: editedMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String roomId,
                required String userId,
                required String body,
                Value<String> kind = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> failureReason = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<int?> nextAttemptAtMs = const Value.absent(),
                required int createdLocalMs,
                Value<int?> serverCreatedMs = const Value.absent(),
                Value<int?> expiresMs = const Value.absent(),
                Value<bool> ackPending = const Value.absent(),
                Value<bool> readPending = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String?> mediaPath = const Value.absent(),
                Value<String?> mediaName = const Value.absent(),
                Value<String?> mediaMime = const Value.absent(),
                Value<int?> mediaSize = const Value.absent(),
                Value<int?> mediaWidth = const Value.absent(),
                Value<int?> mediaHeight = const Value.absent(),
                Value<int?> mediaDurationMs = const Value.absent(),
                Value<String?> waveform = const Value.absent(),
                Value<String?> localPath = const Value.absent(),
                Value<bool> played = const Value.absent(),
                Value<String?> replyToId = const Value.absent(),
                Value<bool> viewOnce = const Value.absent(),
                Value<int?> openedMs = const Value.absent(),
                Value<int?> deletedMs = const Value.absent(),
                Value<int?> editedMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalMessagesCompanion.insert(
                id: id,
                roomId: roomId,
                userId: userId,
                body: body,
                kind: kind,
                status: status,
                failureReason: failureReason,
                attempts: attempts,
                nextAttemptAtMs: nextAttemptAtMs,
                createdLocalMs: createdLocalMs,
                serverCreatedMs: serverCreatedMs,
                expiresMs: expiresMs,
                ackPending: ackPending,
                readPending: readPending,
                type: type,
                mediaPath: mediaPath,
                mediaName: mediaName,
                mediaMime: mediaMime,
                mediaSize: mediaSize,
                mediaWidth: mediaWidth,
                mediaHeight: mediaHeight,
                mediaDurationMs: mediaDurationMs,
                waveform: waveform,
                localPath: localPath,
                played: played,
                replyToId: replyToId,
                viewOnce: viewOnce,
                openedMs: openedMs,
                deletedMs: deletedMs,
                editedMs: editedMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalMessagesTable, LocalMessage>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalMessagesTable,
                    LocalMessage
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalMessagesTable,
      LocalMessage,
      $$LocalMessagesTableFilterComposer,
      $$LocalMessagesTableOrderingComposer,
      $$LocalMessagesTableAnnotationComposer,
      $$LocalMessagesTableCreateCompanionBuilder,
      $$LocalMessagesTableUpdateCompanionBuilder,
      (
        LocalMessage,
        BaseReferences<_$AppDatabase, $LocalMessagesTable, LocalMessage>,
      ),
      LocalMessage,
      PrefetchHooks Function()
    >;
typedef $$LocalReactionsTableCreateCompanionBuilder =
    LocalReactionsCompanion Function({
      required String messageId,
      required String userId,
      required String roomId,
      required String emoji,
      required int updatedMs,
      Value<int> rowid,
    });
typedef $$LocalReactionsTableUpdateCompanionBuilder =
    LocalReactionsCompanion Function({
      Value<String> messageId,
      Value<String> userId,
      Value<String> roomId,
      Value<String> emoji,
      Value<int> updatedMs,
      Value<int> rowid,
    });

class $$LocalReactionsTableFilterComposer
    extends Composer<_$AppDatabase, $LocalReactionsTable> {
  $$LocalReactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get roomId => $composableBuilder(
    column: $table.roomId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get emoji => $composableBuilder(
    column: $table.emoji,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedMs => $composableBuilder(
    column: $table.updatedMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalReactionsTableOrderingComposer
    extends Composer<_$AppDatabase, $LocalReactionsTable> {
  $$LocalReactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get roomId => $composableBuilder(
    column: $table.roomId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get emoji => $composableBuilder(
    column: $table.emoji,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedMs => $composableBuilder(
    column: $table.updatedMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalReactionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LocalReactionsTable> {
  $$LocalReactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get roomId =>
      $composableBuilder(column: $table.roomId, builder: (column) => column);

  GeneratedColumn<String> get emoji =>
      $composableBuilder(column: $table.emoji, builder: (column) => column);

  GeneratedColumn<int> get updatedMs =>
      $composableBuilder(column: $table.updatedMs, builder: (column) => column);
}

class $$LocalReactionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalReactionsTable,
          LocalReaction,
          $$LocalReactionsTableFilterComposer,
          $$LocalReactionsTableOrderingComposer,
          $$LocalReactionsTableAnnotationComposer,
          $$LocalReactionsTableCreateCompanionBuilder,
          $$LocalReactionsTableUpdateCompanionBuilder,
          (
            LocalReaction,
            BaseReferences<_$AppDatabase, $LocalReactionsTable, LocalReaction>,
          ),
          LocalReaction,
          PrefetchHooks Function()
        > {
  $$LocalReactionsTableTableManager(
    _$AppDatabase db,
    $LocalReactionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalReactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalReactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalReactionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> messageId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> roomId = const Value.absent(),
                Value<String> emoji = const Value.absent(),
                Value<int> updatedMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalReactionsCompanion(
                messageId: messageId,
                userId: userId,
                roomId: roomId,
                emoji: emoji,
                updatedMs: updatedMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String messageId,
                required String userId,
                required String roomId,
                required String emoji,
                required int updatedMs,
                Value<int> rowid = const Value.absent(),
              }) => LocalReactionsCompanion.insert(
                messageId: messageId,
                userId: userId,
                roomId: roomId,
                emoji: emoji,
                updatedMs: updatedMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalReactionsTable, LocalReaction>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $LocalReactionsTable,
                    LocalReaction
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalReactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalReactionsTable,
      LocalReaction,
      $$LocalReactionsTableFilterComposer,
      $$LocalReactionsTableOrderingComposer,
      $$LocalReactionsTableAnnotationComposer,
      $$LocalReactionsTableCreateCompanionBuilder,
      $$LocalReactionsTableUpdateCompanionBuilder,
      (
        LocalReaction,
        BaseReferences<_$AppDatabase, $LocalReactionsTable, LocalReaction>,
      ),
      LocalReaction,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LocalMessagesTableTableManager get localMessages =>
      $$LocalMessagesTableTableManager(_db, _db.localMessages);
  $$LocalReactionsTableTableManager get localReactions =>
      $$LocalReactionsTableTableManager(_db, _db.localReactions);
}
