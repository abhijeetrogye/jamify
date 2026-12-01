# Architecture — Jamify

**Companion to:** `prd.md` (v2.4) and `logic.md` (exact rules and constants)
**Stack:** Flutter · Supabase (Auth, Postgres, Realtime, Edge Functions, pg_cron) · FCM · YouTube iframe player
**Status:** Draft

---

## 1. Purpose and Scope

This document describes how Jamify is built: the client structure, the backend schema and functions, the real-time and sync mechanisms, the offline strategy, security, and the free-tier budget. It explains *how* the requirements in `prd.md` are met. Requirement IDs (for example MUS-6, CHAT-7) are referenced where relevant.

---

## 2. Architecture Principles

1. **State sync, not audio streaming.** Devices share *what is playing and where*, and each plays the YouTube video itself.
2. **The server is the source of truth.** Time, ordering, expiry, membership, and room lifecycle are decided in Postgres, not on clients.
3. **Offline-first for chat.** The local database is what the UI reads; the network syncs it.
4. **Idempotent writes.** Every write that can be retried carries a client-generated ID or an expected version.
5. **Subscribe sparingly.** Realtime connections and messages are limited on the free plan, so only the rooms in use are subscribed.
6. **Secrets stay server-side.** No privileged keys in the app; the YouTube key and FCM credentials live only in Edge Functions.
7. **Free by default.** Every component fits a free tier (see section 14).

---

## 3. System Context

```
┌──────────────────────────── Flutter app (Android / iOS) ────────────────────────────┐
│  UI (screens, mini player)                                                          │
│    │                                                                                │
│  State (Riverpod)  ── Outbox ── Local DB (drift/sqflite)                            │
│    │                                                                                │
│  Services: Auth · Realtime · ClockSync · PlaybackSync · Presence · Push · Search    │
│    │                         │                       │                              │
│  YouTube iframe player       │                       │                              │
└────────────────────────────── │ ───────────────────── │ ────────────────────────────┘
                                │ HTTPS / WebSocket     │ FCM token
                                ▼                       ▼
┌────────────────────────── Supabase ───────────────────────────┐        ┌──────────┐
│  Auth (anonymous)                                             │        │   FCM    │
│  Postgres: tables · RLS · RPC functions · triggers · pg_cron  │──push──▶  (Google)│──▶ devices
│  Realtime: Postgres Changes · Presence                        │        └──────────┘
│  Edge Functions: search · send-push · maintenance             │
│    ▲        │                                                 │
│    │        └── database webhook (message insert) ─▶ send-push│
└────┼──────────────────────────────────────────────────────────┘
     │ search API calls (key kept server-side)
     ▼
┌──────────────┐
│ YouTube Data │
│ API (quota)  │
└──────────────┘
```

---

## 4. Technology Choices

| Concern | Choice | Reason |
|---|---|---|
| UI framework | Flutter (stable channel) | One codebase for Android and iOS |
| State management | Riverpod | Testable, scoped providers, good for streams |
| Routing | go_router | Deep links from notifications |
| Backend | `supabase_flutter` | Auth, DB, Realtime in one SDK |
| Local database | drift (SQLite) | Typed queries, streams for UI, survives app kill |
| Connectivity | connectivity_plus | Trigger outbox flush on reconnect |
| Player | youtube_player_iframe | Official embed, no audio extraction |
| Push | firebase_messaging + flutter_local_notifications | Only Firebase product used |
| Crash reporting | Firebase Crashlytics or Sentry (free tier) | Diagnose field issues |
| Scheduling | pg_cron | Message expiry, room deletion |
| Server logic | Postgres functions + Edge Functions (Deno) | Keep logic near data; secrets safe |

Pin package versions in `pubspec.yaml` and confirm each package is actively maintained before adopting it.

---

## 5. Client Architecture

### 5.1 Layers
```
presentation   widgets, screens, controllers (Riverpod notifiers)
application    use-cases / services (SendMessage, SyncPlayback, JoinRoom, ...)
domain         models and repository interfaces (pure Dart)
data           Supabase datasource, local datasource (drift), repository implementations
```
Dependencies point inward: UI → application → domain ← data. Only `data` knows about Supabase or SQLite.

### 5.2 Folder Structure
```
lib/
  main.dart
  app/                    // app widget, router, theme, DI bootstrap
  core/                   // constants, errors, result types, logger, utils
  models/                 // Room, Message, Playback, QueueItem, Profile
  services/
    supabase_client.dart
    clock_sync_service.dart
    presence_service.dart
    push_service.dart
    connectivity_service.dart
    local_db/             // drift tables, DAOs
  features/
    auth/
    rooms/                // rooms list, create/join, settings
    chat/                 // outbox, repository, message list UI
    music/
      player/             // iframe wrapper, controller
      sync/               // PlaybackSyncController
      search/             // search client, cache usage
      queue/
    notifications/
supabase/
  migrations/             // SQL migrations (schema, RLS, functions, cron)
  functions/
    search/
    send-push/
    maintenance/
```

### 5.3 Key Providers (Riverpod)
| Provider | Responsibility |
|---|---|
| `authProvider` | Session, anonymous sign-in, profile |
| `roomsProvider` | Joined rooms list, last fetched "now playing" per room |
| `roomChatProvider(roomId)` | Stream of messages from the local DB for a room |
| `outboxProvider` | Pending and failed messages; flush triggers |
| `listeningSessionProvider` | The one room this device listens to; handles switching |
| `playbackProvider(roomId)` | Latest playback state from Realtime |
| `playerControllerProvider` | Wraps the iframe controller (play, pause, seek, load) |
| `clockOffsetProvider` | Current server-clock offset |
| `presenceProvider(roomId)` | Unique online users for a room |

### 5.4 App Lifecycle Handling
| Event | Action |
|---|---|
| App start | Restore session, open local DB, flush outbox, measure clock offset |
| Resume from background | Resubscribe channels, catch up on messages, re-measure offset, resync player |
| Go to background | Keep the local DB consistent; stop `mark_present` pings; unsubscribe non-essential channels |
| Connectivity regained | Refresh auth token, flush outbox, catch up on messages, resubscribe |
| Notification tap | Deep link to the room via go_router |

---

## 6. Backend Architecture

### 6.1 Schema (illustrative)
```sql
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 24),
  created_at timestamptz not null default now()
);

create table rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{6}$'),
  created_by uuid not null references profiles(id),
  message_ttl interval,                       -- null = messages do not expire
  last_activity_at timestamptz not null default now(),
  expiry_warned boolean not null default false,  -- optional: expiry warning push already sent
  created_at timestamptz not null default now()
);

create table room_members (
  room_id uuid references rooms(id) on delete cascade,
  user_id uuid references profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  muted boolean not null default false,
  last_seen_at timestamptz,                    -- set by mark_present; used for presence and push suppression
  primary key (room_id, user_id)
);

create table messages (
  id uuid primary key,                         -- generated by the client (idempotency)
  room_id uuid not null references rooms(id) on delete cascade,
  user_id uuid not null references profiles(id),
  text text not null check (char_length(text) between 1 and 1000),
  created_at timestamptz not null default now(),
  ttl interval,                                -- copied from rooms.message_ttl on insert
  expires_at timestamptz                       -- set when every receiving member has read it
);
create index on messages (room_id, created_at desc);
create index on messages (expires_at) where expires_at is not null;

-- One row per member who had joined when the message was sent.
create table message_receipts (
  message_id uuid not null references messages(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  delivered_at timestamptz,                    -- set by ack_messages
  read_at timestamptz,                         -- set by mark_read
  primary key (message_id, user_id)
);
create index on message_receipts (user_id) where delivered_at is null;

create table room_playback (
  room_id uuid primary key references rooms(id) on delete cascade,
  video_id text,
  duration_ms integer,
  is_playing boolean not null default false,
  position_ms integer not null default 0,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  version integer not null default 0,
  queue_item_id uuid                           -- current room_queue item; null for a pasted-link song
);

create table room_queue (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references rooms(id) on delete cascade,
  video_id text not null,
  title text,
  thumbnail text,
  added_by uuid,
  position integer not null
);

create table listening_sessions (
  user_id uuid primary key references profiles(id) on delete cascade,
  room_id uuid references rooms(id) on delete cascade,
  device_id text not null,
  updated_at timestamptz not null default now()
);

create table device_tokens (
  user_id uuid references profiles(id) on delete cascade,
  token text not null,
  platform text not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, token)
);

create table search_cache (
  query_key text primary key,
  results jsonb not null,
  fetched_at timestamptz not null default now()
);

-- Additions beyond the PRD data model: protects the shared YouTube quota
create table search_usage (
  user_id uuid not null,
  day date not null default current_date,
  count integer not null default 0,
  primary key (user_id, day)
);

-- Join rate limiting (code-guessing protection)
create table join_attempts (
  user_id uuid not null,
  at timestamptz not null default now(),
  success boolean not null
);
create index on join_attempts (user_id, at desc);
```

### 6.2 Row Level Security
Membership is checked through one helper so policies stay simple and fast.

```sql
create function is_member(p_room uuid) returns boolean
language sql security definer set search_path = public stable as $$
  select exists (
    select 1 from room_members
    where room_id = p_room and user_id = (select auth.uid())
  );
$$;

alter table messages enable row level security;
alter table message_receipts enable row level security;

create policy "members read messages" on messages for select
  using (is_member(room_id));

create policy "members send own messages" on messages for insert
  with check (is_member(room_id) and user_id = (select auth.uid()));

-- Receipts change only through ack_messages and mark_read (security definer RPCs).
create policy "members read receipts" on message_receipts for select
  using (exists (
    select 1 from messages m
    where m.id = message_id and is_member(m.room_id)
  ));
```

Similar policies apply to `room_playback` and `room_queue` (members read; writes go through RPCs), `room_members` (members read their own rooms), and `device_tokens` and `listening_sessions` (a user reads and writes only their own rows). Tables clients should never write directly (`room_playback`, `rooms`, `room_members`, `message_receipts`) have no insert, update, or delete policy; changes go through `security definer` RPCs.

### 6.3 RPC Functions
| Function | Purpose | Notes |
|---|---|---|
| `create_room()` | Generate a unique 6-digit code, create the room, add the creator, create the playback row | Retries on code collision (ROOM-1) |
| `join_room(code)` | Validate the code, enforce the member cap and rate limit, add the member | Row lock on the room prevents two people taking the last seat (ROOM-6); failed attempts are recorded in `join_attempts` for the lockout (ROOM-7) |
| `leave_room(room)` | Remove the member; delete the room if empty | No owner role in MVP (decision D); clears a listening session for the room |
| `get_server_time()` | Returns `now()` for clock-offset measurement | Called by ClockSyncService |
| `set_playback(room, video, is_playing, position_ms, expected_version)` | Compare-and-set write to `room_playback` | See 6.4 |
| `advance_queue(room, expected_queue_id)` | Atomically move to the next song | See 6.4 |
| `mark_present(room)` | Set `room_members.last_seen_at = now()`; bump `rooms.last_activity_at` only if it is older than 5 minutes | Called every 30 seconds while a room is open or listened to |
| `set_listening(room, device_id)` | Upsert `listening_sessions` | Newest device wins (MUS-19) |
| `enqueue_song(room, video, title, thumb)` | Append to the queue | |
| `undelivered_messages(room)` | Return messages the caller has a receipt for but has not acknowledged | Used by catch-up; never returns messages sent before the caller joined |
| `ack_messages(ids[])` | Set `delivered_at` on the caller's receipts; the server removes messages that no longer need to be kept (section 6.6) | Batched by the device |
| `mark_read(ids[])` | Set `read_at` (and `delivered_at` if empty) on the caller's receipts | Batched when messages are shown; the read trigger starts timers (section 6.5) |

### 6.4 Concurrency-Critical Functions
```sql
create function set_playback(
  p_room uuid, p_video text, p_is_playing boolean,
  p_position_ms integer, p_expected_version integer
) returns room_playback
language plpgsql security definer set search_path = public as $$
declare r room_playback;
begin
  if not is_member(p_room) then raise exception 'forbidden'; end if;

  update room_playback
     set video_id = p_video,
         is_playing = p_is_playing,
         position_ms = p_position_ms,
         updated_at = now(),                    -- authoritative time
         updated_by = (select auth.uid()),
         version = version + 1
   where room_id = p_room and version = p_expected_version
   returning * into r;

  if r is null then                              -- stale write: return the current state
    select * into r from room_playback where room_id = p_room;
  end if;

  update rooms set last_activity_at = now() where id = p_room;
  return r;
end $$;
```
A client whose write loses simply applies the returned state. `advance_queue` follows the same pattern: it only advances if the current queue item still equals `expected_queue_id`, so five clients detecting the song end at once cause exactly one advance (MUS-21). The current item is tracked in `room_playback.queue_item_id`: `advance_queue` and queue-based song changes set it, and a pasted-link song change clears it.

### 6.5 Triggers
| Trigger | Effect |
|---|---|
| `before insert on messages` | Copies `rooms.message_ttl` into `messages.ttl` (CHAT-9) |
| `after insert on messages` | Updates `rooms.last_activity_at`; creates a receipt for each member who joined before the message was sent (the sender's receipt is marked read at once) |
| `after update on message_receipts` (`read_at` set) | When every receipt for the message is read and `ttl` is set, sets `expires_at = now() + ttl` |
| `after update on room_playback` | Updates `rooms.last_activity_at` (also done inside `set_playback`) |
| Inside `join_room`, `enqueue_song`, `advance_queue` | Bump `rooms.last_activity_at` |

### 6.6 Scheduled Jobs (pg_cron)
```sql
select cron.schedule('purge-messages', '* * * * *',
  $$ delete from messages m
     where (m.expires_at is not null and m.expires_at < now())
        or m.created_at < now() - interval '7 days'
        or (m.ttl is null and not exists (
              select 1 from message_receipts r
              where r.message_id = m.id and r.delivered_at is null)) $$);

select cron.schedule('delete-idle-rooms', '0 * * * *',
  $$ delete from rooms where last_activity_at < now() - interval '24 hours' $$);

select cron.schedule('prune-search-cache', '0 3 * * *',
  $$ delete from search_cache where fetched_at < now() - interval '30 days' $$);

select cron.schedule('prune-search-usage', '0 3 * * *',
  $$ delete from search_usage where day < current_date - 7 $$);
```
Cascading foreign keys remove members, messages, receipts, playback, and queue rows when a room is deleted. An optional hourly job warns rooms idle for more than 20 hours once (using `rooms.expiry_warned`, reset on new activity). When media uploads are added later, a maintenance Edge Function must also delete the Storage objects, because deleting rows does not delete files.

### 6.7 Edge Functions
| Function | Trigger | Responsibility |
|---|---|---|
| `search` | Client call | Normalize query, check `search_cache`, check the user's daily cap in `search_usage`, call YouTube only on a miss, fetch duration and embeddability with `videos.list`, store and return results |
| `send-push` | Database webhook on `messages` insert | Find recipient tokens (exclude sender, present members, muted members), send via FCM HTTP v1, delete tokens reported unregistered |
| `maintenance` | Scheduled (optional) | Room-expiry warning push, storage cleanup when media exists |

Routing search through an Edge Function keeps the YouTube API key off the device and makes the cache global by construction (section 11).

---

## 7. Realtime Design

### 7.1 Channels
| Channel | Subscribed when | Carries |
|---|---|---|
| `room:{id}` (Postgres Changes on `messages` INSERT and UPDATE, filtered by `room_id`) | The room is open | New messages; expiry updates |
| `room:{id}` (Postgres Changes on `room_playback`, `room_queue`) | The room is the listening room or is open | Playback and queue changes |
| `room:{id}` (Presence) | The room is open or listening | Who is online and who is listening (payload: user id, device id, listening flag; the online count is unique users) |
| `listening:{userId}` (Postgres Changes on `listening_sessions`, own row) | Always while signed in | Detect another device taking over |

### 7.2 Rules
- **At most two rooms are subscribed:** the listening room and the open room (often the same). The rooms list reads "now playing" with one query when it loads (MUS-17, MUS-18).
- **Realtime does not replay.** After any disconnect, resume, or reconnect, ask the server for messages this device has not acknowledged (`undelivered_messages`) and re-read the playback row (CHAT-7).
- **Treat DELETE events as hints.** Postgres Changes has limits for DELETE events (filtering and RLS behavior); verify against the current Supabase docs. Clients therefore hide expired messages locally from `expires_at` and detect a deleted room by a failed fetch or membership check on resume.
- **Upgrade path:** if latency matters more than persistence, playback control events can move to Realtime Broadcast, with the table kept as the durable state.

---

## 8. Music Sync Engine

### 8.1 Components
| Component | Role |
|---|---|
| `ClockSyncService` | Maintains the server-clock offset |
| `PlaybackRepository` | Reads the playback row, calls `set_playback` and `advance_queue` |
| `PlaybackSyncController` | Turns playback state into player commands |
| `PlayerController` | Thin wrapper over the iframe player (load, play, pause, seek, position) |
| `ListeningSessionService` | Enforces one listening room per device; handles takeover |

### 8.2 Clock Offset
```dart
// offset = serverTime - localTimeAtMidpoint
final t0 = DateTime.now().millisecondsSinceEpoch;
final serverMs = await rpc.getServerTime();           // epoch ms
final t1 = DateTime.now().millisecondsSinceEpoch;
final rtt = t1 - t0;
if (rtt < 1000) {                                      // discard poor samples
  final sample = serverMs - (t0 + rtt ~/ 2);
  keepBestSample(sample, rtt);                         // lowest-RTT sample wins
}
int serverNowMs() => DateTime.now().millisecondsSinceEpoch + offsetMs;
```
Measured on room join, on resume, and every few minutes.

### 8.3 Target Position
```dart
int targetMs(Playback p) {
  final elapsed = p.isPlaying ? serverNowMs() - p.updatedAtMs : 0;
  return min(p.positionMs + elapsed, p.durationMs);    // clamp to the song length
}
```
If the clamped target equals the duration, the song has ended and the advance rule applies.

### 8.4 Sync Loop
1. Receive a playback row from Realtime (or from a write response).
2. Ignore it if `version` is not newer than the last applied, or if `updated_by` is this user and the version is the one just written.
3. If the `video_id` differs, load the new video.
4. Compute `targetMs`. If `|playerPosition - targetMs| > 1500`, seek to `targetMs`.
5. Apply play or pause, unless the user is in the local "not listening along" state.
6. While playing, a light timer (every few seconds) re-checks drift, so buffering and ad breaks self-heal (MUS-6).

### 8.5 Player States
| State | Meaning | Transitions |
|---|---|---|
| `idle` | Not listening to any room | → `loading` on join/switch |
| `loading` | Loading a video | → `syncing` when ready; → `unavailable` on error |
| `syncing` | Seeking to the target position | → `playing` or `paused` |
| `playing` / `paused` | Following the room | → `localPaused`, `ended`, `syncing` |
| `localPaused` | User paused only for themselves (audio focus loss, phone call, toggle) | → `syncing` when they rejoin the sync |
| `ended` | Target reached the duration | → `loading` after `advance_queue`, or stays ended |
| `unavailable` | Video blocked or not embeddable for this user | Room is not skipped; user sees a notice |

### 8.6 Sending Controls
- Play, pause, song change, and skip call `set_playback` with the last known `version`.
- Seek writes only when the slider is released.
- A losing (stale) write receives the current state back and applies it, with no retry loop.

### 8.7 Switching Rooms (MUS-14 to MUS-16, MUS-19)
1. User chooses to listen in room B while listening in room A.
2. `ListeningSessionService` asks for confirmation.
3. On confirm: stop the player, unsubscribe A's playback channel (keep it if A is also the open room), call `set_listening(B, deviceId)`, load B's state, subscribe.
4. Another device of the same user sees its `listening_sessions` row change and stops its player.
5. `listening_sessions` is used only for this takeover. The "listening" badge in the rooms list comes from local state, and a stale row left by a dead device is harmless because the next device to start listening overwrites it.

---

## 9. Offline and Chat Architecture

Chat is local-first (decision 27). The device is the store of record for history. The server relays messages until every member has them.

### 9.1 Local Database (drift)
```
local_messages
  id (uuid, pk)            room_id            user_id          text
  created_local_at         server_created_at  expires_at       -- arrives through sync
  status                   -- pending | sending | sent | failed
  attempts                 next_retry_at      error_code
  acked                    -- delivery acknowledged to the server
  read_marked              -- read sent to the server

sync_state
  room_id (pk)             last_message_created_at
```
The chat UI renders from `local_messages` for the room (a drift stream). Incoming Realtime messages and catch-up results are upserted into it. Messages sent before the member joined are never requested.

### 9.2 Send Flow
1. Insert a row with a new UUID, status `pending`; the message appears immediately.
2. The outbox worker picks up pending rows in order and calls `insert` with `on conflict (id) do nothing`.
3. On success: set `sent` and store `server_created_at`.
4. On failure, classify the error:
   | Error type | Action |
   |---|---|
   | Network, timeout, 5xx | Keep `pending`, back off exponentially (for example 2s, 4s, 8s up to a cap), retry on connectivity change |
   | Auth expired | Refresh the token, then retry |
   | Forbidden, not found, room deleted, constraint | Mark `failed` permanently with a reason; do not retry (offers delete) |
5. After repeated retryable failures, show the retry icon but keep the row.

### 9.3 Triggers for the Outbox Worker
App start, connectivity regained, resume, a new message added, and a timer for `next_retry_at`.

### 9.4 Receive, Acknowledge, and Read
- Live: Realtime insert → upsert into `local_messages`, then call `ack_messages` for the new ids.
- Catch-up on open, resume, and reconnect: call `undelivered_messages(room)`, upsert, acknowledge, and repeat until the server returns nothing.
- When a message is shown on screen, queue its id for `mark_read`. Flush the queue in batches, at most one call every few seconds.
- Display order uses `server_created_at`; unsent messages are shown after the last sent message, so ordering never depends on device clocks.
- Receipt changes are not subscribed to by clients, so receipt writes do not use Realtime messages.

### 9.5 Expiry on the Client
- Hide messages with `expires_at <= serverNow`. `expires_at` arrives through a Realtime UPDATE on `messages`, or on the next catch-up.
- On app start and room open, delete local rows with `expires_at <= serverNow`.
- A per-room timer removes messages as they expire while the screen is open.
- Messages with no timer (`ttl` null) stay on the device until the room is deleted.

---

## 10. Push Notification Architecture

```
Message insert ─▶ Database webhook ─▶ Edge Function send-push
                                          │
            1. load room members except the sender
            2. drop muted members
            3. drop members who are present: room_members.last_seen_at newer than 45 seconds
            4. load device tokens
            5. send via FCM HTTP v1 (service account secret)
            6. delete tokens FCM reports as unregistered
```
- **Client:** request permission, upload the FCM token to `device_tokens`, refresh it on token change, and show foreground notifications with `flutter_local_notifications`.
- **Presence for push:** the server cannot see Realtime presence, so it relies on `last_seen_at` (set by `mark_present` every 30 seconds while a room is open or listened to). As a backstop, the client shows nothing for a push that arrives while that room is open in the foreground.
- **iOS:** requires an APNs key uploaded to Firebase (paid Apple Developer Program).
- **Payload:** includes `room_id` for deep linking. In rooms with disappearing messages, the body is generic by default (edge case 18.2).
- **Delivery:** FCM holds messages for offline devices; the app also catches up with the server on open, so a missed or delayed push never loses a message.

---

## 11. Search Architecture

```
App ──▶ Edge Function `search`
           1. normalize query (trim, lowercase)
           2. look up search_cache (hit → return)
           3. check search_usage cap for this user (reject with a friendly message if exceeded)
           4. YouTube search.list (100 quota units) on a miss
           5. YouTube videos.list for duration and embeddable flag (about 1 unit)
           6. store in search_cache, return results
```
- The cache is global, so one user's search benefits everyone.
- Room history and "trending music" (one `videos.list` call per day, cached) reduce misses further.
- Pasted links skip search entirely and use `videos.list` only.
- If the daily quota is exhausted, the function returns cached results only and the app keeps paste-a-link working.
- Live streams and non-embeddable videos are filtered out before returning.

---

## 12. Security

| Area | Measure |
|---|---|
| Authentication | Supabase anonymous auth; optional upgrade to email or Google |
| Authorization | RLS on every table; `is_member` helper; writes to sensitive tables only through RPCs |
| Secrets | Service-role key, YouTube API key, and FCM service account exist only as Edge Function secrets; the app ships with the public anon key only |
| Room code guessing | Rate limit `join_room` per user and per IP; consider longer codes later |
| Abuse and spam | Message length constraint, client throttle, server rate limit, member cap; member removal deferred (no owner role in MVP) |
| Search quota | Per-user daily cap in `search_usage` |
| Privacy | Minimal data (display name only); automatic expiry and room deletion; generic push text in disappearing-message rooms |
| Transport | HTTPS and secure WebSockets only |

Disclosed limitations: messages are not end-to-end encrypted, and disappearing messages cannot prevent screenshots.

---

## 13. Observability and Error Handling

- **Client:** global error handler with a crash reporter (Crashlytics or Sentry free tier); structured logs for sync decisions (target, drift, seek events) in debug builds.
- **Server:** Supabase logs (short retention on the free plan), Edge Function logs, and a small `app_events` table is optional for counting sync corrections and outbox failures.
- **User-facing errors:** "Service unavailable" banner when the backend is unreachable or paused; per-message failed state; "Unavailable for you" on blocked videos; "Room ended" for deleted rooms.
- **Metrics to watch:** median drift, seek-correction rate, outbox retry rate, push delivery failures, search cache hit rate, Realtime message usage.

---

## 14. Free-Tier Budget

| Resource | Free allowance (verify on the pricing page before launch) | How the design stays inside it |
|---|---|---|
| Realtime concurrent connections | About 200 | At most one connection per app instance; subscribe only to the listening and open rooms |
| Realtime messages | About 2 million per month | Playback written only on control actions; `mark_present` pings write to a table no client subscribes to, so they send no Realtime messages; no per-second updates |
| Database | About 500 MB | Rooms auto-delete after 1 day idle; messages expire; search cache pruned after 30 days |
| File storage | About 1 GB | No media uploads in the MVP |
| Edge Function invocations | About 500,000 per month | One call per search and one per message push |
| YouTube Data API | Default daily quota (search costs 100 units) | Global cache, per-user cap, paste-a-link path |
| FCM | Free | |
| Project pause | Free projects pause after about 7 days idle | Daily keep-alive request from a free scheduled CI job |

Rough estimate for planning: a room of 4 members sending 200 messages a day causes on the order of 800 message deliveries a day through Realtime, so many rooms fit within the monthly allowance. Confirm against the Supabase usage dashboard during beta.

**Upgrade triggers:** sustained connections near the limit, approaching the monthly Realtime message cap, the 7-day pause becoming a problem, or the need for daily backups.

---

## 15. Environments and Delivery

| Environment | Purpose |
|---|---|
| Local | Supabase CLI local stack for migrations and Edge Function development |
| Dev | Free Supabase project for integration testing |
| Prod | Second free Supabase project (the free plan allows two active projects) |

- **Migrations:** all schema, RLS, functions, and cron jobs live in `supabase/migrations` and are applied with the Supabase CLI.
- **CI (GitHub Actions):** `flutter analyze`, `flutter test`, and migration checks on pull requests; a scheduled workflow pings the backend daily to prevent the pause.
- **Releases:** Android APK or AAB first; iOS after an Apple Developer account exists.
- **Config:** Supabase URL and anon key passed with `--dart-define`; secrets never committed.

---

## 16. Testing Strategy

| Level | Focus |
|---|---|
| Unit | Target-position math, drift decision, clock-offset selection, outbox error classification, retry backoff |
| Repository | Catch-up, acknowledgements, upserts, ordering with `server_created_at`, expiry filtering |
| Database | SQL tests for RLS, `set_playback` version conflict, `join_room` seat race, `advance_queue` duplicate advance, cron deletes |
| Integration | Two simulated clients: chat both ways, playback follow, reconnect, switch rooms |
| Manual device | Airplane-mode send, kill app with pending messages, screen lock with audio, phone call interruption, Bluetooth headset, two phones side by side for drift |
| Load (small) | A dozen concurrent clients in one room; confirm Realtime usage stays low |

---

## 17. Decision Log

| # | Decision | Alternatives | Reason |
|---|---|---|---|
| 1 | Supabase for backend | Firebase | Postgres, SQL-based RLS, cron, free plan |
| 2 | FCM only from Firebase | OneSignal | Free, standard on Android and iOS |
| 3 | iframe YouTube player | Audio extraction | Allowed by the platform; avoids policy and breakage risk |
| 4 | Sync state, not audio | Streaming audio | Far cheaper and simpler |
| 5 | Playback as a table with Postgres Changes | Broadcast only | Durable state, late joiners read it directly |
| 6 | Compare-and-set `version` | Last write wins | Prevents stale writes and double advances |
| 7 | Measured clock offset | Trust device clocks | Supabase has no built-in offset |
| 8 | Client-generated message UUIDs | Server IDs | Idempotent retries from the offline outbox |
| 9 | drift local database | In-memory only | Outbox survives app kill and reboot |
| 10 | Search via Edge Function with global cache | Direct YouTube calls from the app | Key stays secret; cache is shared; quota protected |
| 11 | Riverpod | Bloc, Provider | Stream-friendly, testable |
| 12 | One listening room per device | Multiple players | Single audio output; simpler and cheaper |
| 13 | Anonymous auth first | Email signup | Fastest onboarding; upgrade path kept |
| 14 | Local-first chat (WhatsApp style) | Server-held history | Privacy; server keeps messages only until delivered; history stays on the device |
| 15 | Read-based disappearing timers (start when all members have read) | Send-time timers | Owner's answer; needs per-member receipts |
| 16 | No owner role in the MVP | Owner with removal rights | Owner's answer; member removal deferred |

---

## 18. Technical Risks and Spikes

Resolve these early with small prototypes before building features on top:

1. **Background audio:** confirm what the YouTube iframe player does when the screen locks or the app is backgrounded on both platforms. This decides whether the core experience works as intended.
2. **Sync accuracy:** two real phones side by side, measuring audible drift with the offset and 1.5-second threshold; tune the threshold and the periodic re-check interval.
3. **Realtime filters and DELETE behavior:** verify current Postgres Changes behavior for filtered subscriptions and DELETE events.
4. **Ads in the embedded player:** observe how ads affect sync for different members.
5. **Push on aggressive Android battery managers:** test delivery on a few device brands.
6. **Free-tier headroom:** run a small multi-user test and read the usage dashboard.

---

## 19. Open Technical Questions

1. Postgres Changes only, or add Broadcast for control events from the start?
2. **Resolved:** no owner role in the MVP; rooms are peer-to-peer (decision D). Member removal is deferred.
3. Which local database package is preferred: drift or sqflite?

**Resolved in `logic.md`**
- Heartbeat interval: `mark_present` every 30 seconds, with the database bumping room activity at most once every 5 minutes (logic.md section 9).
- Stale `listening_sessions` rows: harmless, used only for device takeover (logic.md section 8).
