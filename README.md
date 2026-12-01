<p align="center">
  <img src="assets/brand/monogram_light.png" alt="Jamify logo" width="128" />
</p>

<h1 align="center">Jamify</h1>

<p align="center">
  <strong>Real-time group chat with synchronized YouTube music.</strong><br />
  Create a room, invite friends, chat, and listen along — everyone stays on the same beat.
</p>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" />
  <img alt="Dart" src="https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white" />
  <img alt="Supabase" src="https://img.shields.io/badge/Supabase-Backend-3FCF8E?logo=supabase&logoColor=white" />
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" />
</p>

---

## What is Jamify?

Jamify is a Flutter app for shared listening sessions. Friends join a room by code, talk in a WhatsApp-style chat, and play YouTube tracks from a shared queue. Playback state is synchronized across devices — Jamify never re-streams audio; it keeps everyone’s player aligned.

| | |
|---|---|
| **Client** | Flutter (Android first), Riverpod, go_router, Drift |
| **Backend** | Supabase — Auth, Postgres, Realtime, Storage, Edge Functions |
| **Music** | YouTube iframe player + Data API search (server-side) |
| **Push** | Firebase Cloud Messaging |

---

## Features

- **Sign in** — Google, email/password, or guest; unique usernames and account linking
- **Rooms** — create or join by code, member list, mute, message timers, idle cleanup
- **Chat** — local-first messages, replies, reactions, media & voice, read receipts
- **Music** — shared queue, search, listen-along sync, mini and full player
- **Social** — friends, profiles, avatars, invite by username or friend code
- **Notifications** — presence-aware FCM so active listeners are not spammed

---

## Quick start

```bash
git clone https://github.com/abhijeetrogye/jamify.git
cd jamify
flutter pub get

cp config/example.json config/local.json
# Fill in Supabase URL, publishable key, and optional Google / Firebase keys

flutter run --dart-define-from-file=config/local.json
```

> **Important:** without `--dart-define-from-file=config/local.json`, the app cannot reach Supabase (and Google / push stay disabled).

---

## Configuration

Jamify splits **app** config from **ops** secrets on purpose.

| Template | Copy to | Purpose |
|---|---|---|
| [`config/example.json`](config/example.json) | `config/local.json` | Flutter build-time defines (`--dart-define-from-file`) |
| [`.env.example`](.env.example) | `.env` | Local notes / Edge Function secrets (not read by Flutter) |
| [`android/key.properties.example`](android/key.properties.example) | `android/key.properties` | Release signing (optional) |

### App defines (`config/local.json`)

```json
{
  "SUPABASE_URL": "https://your-project-ref.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_xxxxxxxx",
  "GOOGLE_WEB_CLIENT_ID": "xxxx.apps.googleusercontent.com",
  "FIREBASE_API_KEY": "AIza...",
  "FIREBASE_APP_ID": "1:...:android:...",
  "FIREBASE_PROJECT_ID": "your-firebase-project-id",
  "FIREBASE_SENDER_ID": "1234567890"
}
```

| Key | Needed for |
|---|---|
| `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY` | Core app |
| `GOOGLE_WEB_CLIENT_ID` | Google Sign-In (OAuth **Web** client id) |
| `FIREBASE_*` | Push notifications |

Never put the Supabase **service-role** key, YouTube API key, or FCM service-account JSON in the app. Those belong in Edge Function secrets / Vault.

### Ops example (`.env`)

```bash
SUPABASE_URL=https://your-project-ref.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxxxxxx
YOUTUBE_API_KEY=your-youtube-data-api-key
PUSH_WEBHOOK_SECRET=replace-with-a-long-random-string
```

---

## Build

```bash
flutter analyze
flutter test

# Smaller per-ABI release APKs
flutter build apk --release --split-per-abi --dart-define-from-file=config/local.json
```

APKs appear under `build/app/outputs/flutter-apk/`.

---

## Project layout

```
lib/                 App code (auth, rooms, player, social, settings)
supabase/            Migrations and Edge Functions (search, send-push)
config/example.json  Template for local dart-defines
assets/brand/        Jamify monogram (light & dark)
android/             Android host, icons, signing hook
```

---

## Google Sign-In (Android)

1. Create **Android** and **Web** OAuth clients in Google Cloud (`com.jamify.jamify`).
2. Put the **Web** client id in `config/local.json`.
3. In Supabase → Auth → Google, use that Web client id + secret and enable **Skip nonce checks**.
4. Add **debug and release** SHA-1 fingerprints to the Android OAuth client.
5. Rebuild with `--dart-define-from-file=config/local.json`.

---

## Security

- Committed: example templates only (`.env.example`, `config/example.json`, `key.properties.example`)
- Gitignored: `.env`, `config/local.json`, `android/key.properties`, keystores
- Client may only ship the publishable (anon) key and public Firebase / Google Web ids

---

## License

Private repository — all rights reserved unless otherwise stated by the owner.
