<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/monogram_dark.png" />
    <img src="assets/brand/monogram_light.png" alt="Jamify logo" width="140" />
  </picture>
</p>

<h1 align="center">Jamify</h1>

<p align="center">
  <strong>Chat with your friends and listen to the same song at the same moment.</strong>
</p>

<p align="center">
  <img alt="Platform: Android" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" />
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-stable-02569B?logo=flutter&logoColor=white" />
  <img alt="Supabase" src="https://img.shields.io/badge/Backend-Supabase-3FCF8E?logo=supabase&logoColor=white" />
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-black" /></a>
</p>

---

Jamify is an open-source Flutter app for shared listening. Create a room, share its six-digit code, chat, and queue YouTube songs that play in sync on everyone's phone. Audio is never re-streamed: each phone plays the video in its own YouTube player, and Jamify keeps the players aligned.

**You bring your own keys.** This repository contains no server, API key or account. To run it you create your own Supabase project, YouTube API key and (optionally) Google and Firebase credentials. Everything needed is explained below, and the free tiers are enough for a small group.

## Contents

- [Features](#features)
- [How it works](#how-it-works)
- [What you need](#what-you-need)
- [Setup](#setup)
- [Build a release APK](#build-a-release-apk)
- [GitHub Actions](#github-actions)
- [Project layout](#project-layout)
- [Limits and data retention](#limits-and-data-retention)
- [Troubleshooting](#troubleshooting)
- [Security](#security)
- [License](#license)

## Features

**Listen together**
- One shared player per room with play, pause, seek and skip
- A shared queue; songs leave the queue once they have played
- Search YouTube or paste a link into the chat
- Optional auto-join when someone in your rooms presses play
- Mini player and full-screen player

**Chat**
- Text, photos, camera, documents and voice notes
- Replies, reactions, editing, delete for everyone and delete for me
- Delivery and read ticks, typing indicator
- Disappearing messages, pinned message, search, and room wallpapers
- Messages are stored on the phone and sent when the network returns

**People**
- Sign in with Google, email or as a guest, and upgrade a guest account later
- Unique usernames, friend codes, friend requests and room invites
- Profiles with avatars and online status

**Notifications**
- Push messages through Firebase, skipped for people already looking at the room and for muted rooms

## How it works

```mermaid
flowchart LR
  A["Jamify app (Flutter)"] -- "Auth, database, realtime, storage" --> S[("Your Supabase project")]
  A -- "video playback" --> Y["YouTube player"]
  S -- "search function" --> D["YouTube Data API"]
  S -- "send-push function" --> F["Firebase Cloud Messaging"]
  F --> A
```

| Layer | Technology |
|---|---|
| App | Flutter, Riverpod, go_router, Drift (local database) |
| Backend | Supabase Auth, Postgres with row-level security, Realtime, Storage, Edge Functions, pg_cron |
| Music | `youtube_player_iframe` for playback, YouTube Data API v3 for search |
| Push | Firebase Cloud Messaging |

The YouTube API key stays in your Supabase function secrets. It is never built into the app.

## What you need

| Service | Required? | Used for | Values you get |
|---|---|---|---|
| [Supabase](https://supabase.com) | Yes | Accounts, rooms, chat, sync, files | Project URL, publishable key |
| [YouTube Data API v3](https://console.cloud.google.com/apis/library/youtube.googleapis.com) | For search and pasted links | Finding songs | API key |
| [Google Cloud OAuth](https://console.cloud.google.com/apis/credentials) | Optional | "Continue with Google" | Web client ID and secret |
| [Firebase](https://console.firebase.google.com) | Optional | Push notifications | App identifiers, service account |

Tools on your computer:

- [Flutter](https://docs.flutter.dev/get-started/install), stable channel, with Dart 3.13 or newer
- Android Studio (Android SDK) and JDK 17
- [Supabase CLI](https://supabase.com/docs/guides/cli)

## Setup

### 1. Clone

```bash
git clone https://github.com/abhijeetrogye/jamify.git
cd jamify
flutter pub get
```

### 2. Supabase

1. Create a project at [supabase.com](https://supabase.com/dashboard) and note its **project ref** (the part before `.supabase.co`).
2. Create the database, storage buckets and scheduled jobs:

   ```bash
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   supabase db push
   ```

3. In **Authentication > Sign In / Providers**:
   - turn on **Allow anonymous sign-ins** (guest mode)
   - keep **Email** enabled. "Confirm email" may be on or off.

### 3. YouTube search

1. In [Google Cloud Console](https://console.cloud.google.com), create a project and enable **YouTube Data API v3**.
2. Under **APIs & Services > Credentials**, create an **API key** and restrict it to the YouTube Data API.
3. Store it in Supabase and deploy the search function:

   ```bash
   supabase secrets set YOUTUBE_API_KEY=your-youtube-api-key
   supabase functions deploy search
   ```

The free quota is 10,000 units a day. One new search costs about 101 units, so results are cached for 30 days and each user gets 20 uncached searches a day. Change these at the top of [`supabase/functions/search/index.ts`](supabase/functions/search/index.ts).

### 4. Google sign-in (optional)

The Google button stays hidden until a client ID is configured.

1. In Google Cloud Console, set up the **OAuth consent screen**.
2. Create a **Web application** OAuth client. Add `https://YOUR_PROJECT_REF.supabase.co/auth/v1/callback` as an authorized redirect URI.
3. Create an **Android** OAuth client with package name `com.jamify.jamify` and your signing SHA-1 fingerprint. Add one client for the debug key and one for your release key:

   ```bash
   # debug key (password: android)
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey
   # release key, created in "Build a release APK" below
   keytool -list -v -keystore upload-keystore.jks -alias upload
   ```

4. In Supabase, **Authentication > Sign In / Providers > Google**: enable it, enter the **Web** client ID and secret, and turn on **Skip nonce checks**.
5. Put the **Web** client ID in `config/local.json` as `GOOGLE_WEB_CLIENT_ID`.

### 5. App configuration

```bash
cp config/example.json config/local.json
```

| Key | Required | Where to find it |
|---|---|---|
| `SUPABASE_URL` | Yes | Supabase > Project Settings > API |
| `SUPABASE_PUBLISHABLE_KEY` | Yes | Supabase > Project Settings > API keys |
| `GOOGLE_WEB_CLIENT_ID` | No | Google Cloud > Credentials (Web client) |
| `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID` | No | Firebase > Project settings |

Delete the optional keys you do not use. Then run on a phone or emulator:

```bash
flutter run --dart-define-from-file=config/local.json
```

The flag is required. A build without it cannot reach your Supabase project.

### 6. Push notifications (optional)

1. Create a [Firebase](https://console.firebase.google.com) project and add an Android app with package name `com.jamify.jamify`.
2. Copy the four `FIREBASE_*` values into `config/local.json`. You do not need `google-services.json`. In that file they appear as:

   | `config/local.json` | `google-services.json` |
   |---|---|
   | `FIREBASE_API_KEY` | `client[].api_key[].current_key` |
   | `FIREBASE_APP_ID` | `client[].client_info.mobilesdk_app_id` |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |
   | `FIREBASE_SENDER_ID` | `project_info.project_number` |

3. In **Project settings > Service accounts**, generate a private key. In Supabase **Edge Functions > Secrets**, add `FCM_SERVICE_ACCOUNT` with the whole JSON file as its value. Keep that file out of Git.
4. In the Supabase **SQL Editor**, save your project URL so the database can call the function:

   ```sql
   select vault.create_secret('https://YOUR_PROJECT_REF.supabase.co', 'project_url');
   ```

5. Read the shared secret that `supabase db push` generated for you:

   ```sql
   select decrypted_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
   ```

6. Give it to the function and deploy it:

   ```bash
   supabase secrets set PUSH_WEBHOOK_SECRET=the-value-from-step-5
   supabase functions deploy send-push --no-verify-jwt
   ```

The function has no JWT check because the database calls it. It rejects any request that does not carry the shared secret.

## Build a release APK

1. Create a signing key once, and keep it safe. Without it you cannot update installed apps.

   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. Copy `android/key.properties.example` to `android/key.properties` and fill it in, using the full path to the key in `storeFile`. Without this file, release builds use the debug key.
3. Build one smaller APK per processor type:

   ```bash
   flutter build apk --release --split-per-abi --dart-define-from-file=config/local.json
   ```

The APKs are written to `build/app/outputs/flutter-apk/`. Most current phones use `app-arm64-v8a-release.apk`.

## GitHub Actions

| Workflow | What it does |
|---|---|
| [`ci.yml`](.github/workflows/ci.yml) | Checks formatting, analyzes and tests every push and pull request |
| [`keep-alive.yml`](.github/workflows/keep-alive.yml) | Pings your database daily, because free Supabase projects pause when idle. Add the repository secrets `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` to use it; without them it does nothing. |

Run the same checks locally:

```bash
dart format lib test
flutter analyze
flutter test
```

## Project layout

```
lib/
  app/          Theme, router, shared widgets, preferences
  core/         Configuration, errors, logging
  data/         Supabase services, local database, sync, push
  domain/       Pure rules (playback sync, validation, rooms)
  features/     Screens: auth, rooms, player, social, settings
supabase/
  migrations/   Database schema, security policies, scheduled jobs
  functions/    search and send-push Edge Functions
test/           Unit and widget tests
config/         Build configuration template
assets/         Logo and fonts
```

## Limits and data retention

| Item | Default |
|---|---|
| Members per room | 8 |
| File size | 5 MB |
| Photos per send | 5 (resized to 1280 px, metadata removed) |
| Uncached searches | 20 per user per day |
| Server copy of a message | Removed once delivered to everyone, or after 7 days |
| Idle room | Deleted after 24 hours without activity |

Rooms set to keep their chat are exempt from both clean-up jobs.

## Troubleshooting

| Problem | Fix |
|---|---|
| "This build is missing server settings" | Run or build with `--dart-define-from-file=config/local.json` |
| Guest sign-in fails | Enable anonymous sign-ins in Supabase |
| Search fails | Check `YOUTUBE_API_KEY`, that `search` is deployed, and your daily quota |
| Google sign-in fails | Check the package name, SHA-1 fingerprints, Web client ID and "Skip nonce checks" |
| No notifications | Check the `FIREBASE_*` values, the `project_url` secret in Vault, both function secrets, and the `send-push` logs |

## Security

- The app contains only public values: the Supabase publishable key and Google and Firebase client identifiers. Access is enforced by row-level security.
- Never put the Supabase service-role key, the YouTube API key or a Firebase service account in the app or in Git.
- `config/local.json`, `android/key.properties`, keystores and service-account files are ignored by Git.

## License

[MIT](LICENSE) © Abhijeet Rogye

The bundled Open Sans font is under the [SIL Open Font License](assets/fonts/OpenSans-OFL.txt). Music is played through YouTube's player, so your use must follow the [YouTube API Services Terms](https://developers.google.com/youtube/terms/api-services-terms-of-service).
