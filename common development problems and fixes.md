# Common Development Problems and Fixes

Problems hit during development and how they were solved. Newest first.

---

## Phase 0 (2026-11-28)

### `supabase_flutter` 3.0.0 does not resolve
- **Symptom:** `pub add supabase_flutter:^3.0.0` fails with "doesn't match any versions".
- **Cause:** The Supabase changelog announced v3 stable for 2026-11-11, but pub.dev only has `3.0.0-dev.*` prereleases.
- **Fix:** Stay on stable `^2.18.3`. When 3.0.0 is published, follow the migration guide (`anonKey` becomes `publishableKey`, and `order()` default direction changes).

### `drift_flutter` pulls in EOL SQLite packages
- **Symptom:** `flutter pub deps` lists `sqlite3_flutter_libs 0.6.0+eol` and `sqlcipher_flutter_libs 0.7.0+eol`.
- **Cause:** `drift_flutter` 0.3.1 depends on both.
- **Fix:** Removed `drift_flutter`. Phase 2 will open the database with `drift`'s `NativeDatabase` directly.

### Security advisor flags `rls_auto_enable()`
- **Symptom:** `get_advisors` (security) reports a `SECURITY DEFINER` function in `public` that `anon` and `authenticated` can call over RPC.
- **Cause:** Supabase's platform event trigger function. Its default grants are `PUBLIC` execute.
- **Fix:** Migration `20261128100500_phase0_harden_grants.sql` revokes execute from `public`, `anon`, and `authenticated`. The trigger runs as the owner, so it is unaffected. Advisor now clean.

### Anon role still has privileges on new tables
- **Symptom:** `has_table_privilege('anon', 'public.profiles', 'SELECT')` returns true.
- **Cause:** Supabase default privileges grant `anon` access to new `public` tables. RLS still returns no rows, but the grant should not exist.
- **Fix:** `revoke all on public.profiles from anon;`. Also remember that new tables are no longer exposed to the Data API automatically, so grant to `authenticated` explicitly.

### `flutter create .` restores the default test file
- **Symptom:** After re-running `flutter create` (to add a platform), `test/widget_test.dart` returns and fails to compile against the renamed `JamifyApp`.
- **Cause:** `flutter create` regenerates the template test file when it is missing.
- **Fix:** Delete `test/widget_test.dart`. Do not re-run `flutter create` on a project that already has code, unless you want the template files back.

### Windows desktop run fails with a symlink error
- **Symptom:** `flutter run -d windows` fails with "Building with plugins requires symlink support".
- **Cause:** Developer Mode is off in Windows settings.
- **Fix:** Turn on Developer Mode (`start ms-settings:developers`), or run on Android and skip Windows.

### Android build not possible on this machine
- **Symptom:** `flutter doctor` reports "cmdline-tools component is missing" and the Android licenses are unknown.
- **Fix:** Install the Android SDK command-line tools through Android Studio's SDK Manager, then run `flutter doctor --android-licenses`.

### Inter font download fails for static weights
- **Symptom:** Connection reset when fetching static Inter `.ttf` files from GitHub.
- **Fix:** Use the variable font `Inter[opsz,wght].ttf` and map weights 400, 600, and 700 to the same file in `pubspec.yaml`. Some Android versions render only the default weight of a variable font, so check the rendering on a real device.

### Analyzer: `anonKey` deprecated; private named-parameter lint
- **Symptom:** `prefer_initializing_formals` on `BackendCheck`; `deprecated_member_use` on `anonKey`.
- **Fix:** Use `this.fetchServerTimeMs` (a public field) and `publishableKey:` in `Supabase.initialize`.

## Phase 1 (2026-11-28)

### Android debug build fails: Kotlin "Could not close incremental caches"
- **Symptom:** `:shared_preferences_android:compileDebugKotlin` fails with `Could not close incremental caches`.
- **Cause:** On Windows, the project is on `S:` and the pub cache is on `C:`. Kotlin's incremental cache cannot span the two roots.
- **Fix:** `kotlin.incremental=false` in `android/gradle.properties`. The debug APK then builds (about 90 s after the first run).

### Android cmdline-tools missing (`flutter doctor`)
- **Symptom:** "cmdline-tools component is missing" and "Android license status unknown".
- **Fix:** Download `commandlinetools-win-11076708_latest.zip` with `curl.exe` (not `Invoke-WebRequest`, which left a truncated file). Extract with `tar -xf` into `Android\sdk\cmdline-tools\latest`. Accept licenses with `flutter doctor --android-licenses`.

### Anonymous sign-in returns `anonymous_provider_disabled`
- **Symptom:** `POST /auth/v1/signup` with `{}` returns 422 `anonymous_provider_disabled`. The app shows "Sign-in is not available yet".
- **Cause:** Anonymous sign-ins are off by default on the Supabase project. This is a dashboard setting, not a migration.
- **Fix:** Enable it under Authentication > Sign In / Providers > Anonymous. The app maps this error to a readable message (`ensureSignedIn`).

### Security advisor: SECURITY DEFINER RPCs callable by `authenticated`
- **Symptom:** WARN `authenticated_security_definer_function_executable` for `create_room`, `join_room`, `leave_room`.
- **Cause:** These RPCs write tables that clients cannot write (rooms, members, playback). Definer is required for the cap, lockout, and last-member rules.
- **Fix (accepted):** Each function starts with an `auth.uid()` null check and touches only the caller's own membership. `anon` cannot execute them. Re-check if the functions change.

### Security advisor: RLS enabled with no policies on `join_attempts`
- **Symptom:** INFO `rls_enabled_no_policy`.
- **Cause:** Intentional. Only the RPCs read and write `join_attempts`.
- **Fix (accepted):** Keep it. Clients must not read attempt history.

### Testing RLS without a live login
- **Approach:** In one `do` block, insert test rows into `auth.users`, then per call use `set_config('request.jwt.claims', '{"sub": "<uuid>"}', true)` and `set local role authenticated` (or `anon`). Assert results, then raise a marker exception so the whole block rolls back.
- **Note:** This tests RLS and grants, not concurrency. Two sessions racing for the last seat still need a manual or scripted two-connection test.

## Phase 2 to 9 (2026-11-28)

### Migration version collision when applying two migrations in one batch
- **Symptom:** duplicate version key error when two pply_migration calls share a timestamp.
- **Fix:** apply migrations one at a time, in timestamp order. Give each file its own timestamp.

### plpgsql syntax error from a // comment
- **Symptom:** syntax error in a function body.
- **Fix:** use -- for SQL comments inside $$ bodies.

### Edge Function deploy blocked as a production change
- **Symptom:** deploy of search was refused by the automated safety review.
- **Fix:** the owner approved the deploy explicitly; retry with that approval recorded. Routine deploys of send-push did not need it.

### lutter pub add exits with code 1 on Windows
- **Symptom:** "Building with plugins requires symlink support". Packages still resolve.
- **Cause:** Windows Developer Mode is off.
- **Fix:** enable Developer Mode for desktop builds. Android builds do not need it.

### uild_runner --delete-conflicting-outputs not recognized
- **Fix:** drop the flag in this build_runner version. Generation still runs and overwrites outputs.

### Plugin API changes (flutter_local_notifications 23, firebase_messaging 17)
- **Symptom:** initialize and show need named arguments (settings:, id:, 	itle:, ody:, 
otificationDetails:).
- **Fix:** follow the named-argument signatures in the package source. getToken and onTokenRefresh are deprecated in favor of egister() and onRegistered, but onRegistered gives the Installation ID, not the FCM token that send-push needs. Keep getToken, with an ignore comment.

### Radio group deprecation in Flutter
- **Fix:** wrap RadioListTiles in RadioGroup<T>(groupValue:, onChanged:).

### Gradle Kotlin DSL: java.util.Properties unresolved inside ndroid {}
- **Symptom:** "Unresolved reference 'util'".
- **Cause:** inside the ndroid block, java refers to the Android java extension.
- **Fix:** add import java.util.Properties at the top of uild.gradle.kts and use Properties().

### Release AAB fails: dependencies require compileSdk 37
- **Symptom:** checkReleaseAarMetadata: "requires ... version 37 or later of the Android APIs" for lutter_local_notifications and ndroidx.core 1.19.0.
- **Fix:** install platform 37.0 (sdkmanager --install "platforms;android-37.0"; the list shows 37.0, not 37), then set compileSdk = 37 in ndroid/app/build.gradle.kts. The old cmdline-tools prints package.xml parse warnings; they are harmless.

### Release build: AGP deprecation warning on ndroid {}
- **Symptom:** "fun Project.android ... is deprecated" (AGP 9 new DSL).
- **Status:** a warning only. The build passes.

### Riverpod 3: alueOrNull not used
- **Fix:** use .when(data:, loading:, error:) on AsyncValue. It works across Riverpod versions.

### Windows CRLF breaks multi-line search and replace
- **Symptom:** multi-line edit reports "string not found" on files with CRLF endings.
- **Fix:** replace in smaller single-line pieces, or rewrite the file.

### Android push card never shows (Firebase reports "denied", not "not asked")
- **Symptom:** the in-room "Get notified" card never appears on Android, even on a fresh install.
- **Cause:** `FirebaseMessaging.getNotificationSettings()` returns `denied` on Android until notifications are allowed. It never reports "not determined".
- **Fix:** remember in preferences whether we already asked (`push_permission_asked`). Not asked means "show the card"; asked and not allowed means "Open settings".

### Windows desktop run fails: "Building with plugins requires symlink support"
- **Symptom:** `flutter run -d windows` stops with the Developer Mode message.
- **Fix:** turn on Developer Mode (`start ms-settings:developers`). Until then, verify on Android (`flutter build apk`) or on a phone.

### Checking a runtime shader without a device
- **Symptom:** a `.frag` shader only fails at runtime on the phone.
- **Fix:** compile it with the engine's `impellerc.exe` (in `bin/cache/artifacts/engine/windows-x64`). Use `--sksl --runtime-stage-gles --runtime-stage-vulkan --runtime-stage-metal --iplr --input=<file> --input-type=frag --include=<shader_lib dir>`. Exit code 0 means it compiles for every target.

### Plain MaterialApp in widget tests has no AppTheme
- **Symptom:** `context.tokens` throws a null check inside screens that read theme tokens.
- **Fix:** the extension now falls back to the built-in dark or light tokens. Tests that build screens which read preferences also need `sharedPreferencesProvider` overridden with `SharedPreferences.setMockInitialValues({})` plus `getInstance()` in `setUpAll`.

### Accidentally inserting text into a file with bare LF endings
- **Symptom:** a scripted insert at a search index that returned -1 put text at position 1.
- **Fix:** check the index before inserting. Use the edit tool for single-line anchors. Confirm with `git diff` afterwards.

### `jarsigner` says "jar is unsigned" for a release APK
- **Symptom:** `jarsigner -verify` reports the APK as unsigned even though it is signed.
- **Cause:** modern APKs use the v2 signing scheme, which has no JAR signature files, so `jarsigner` cannot see it.
- **Fix:** use `apksigner verify --print-certs <apk>` from `build-tools` in the Android SDK. Check that the signer DN is the upload key and not `Android Debug`. Do not read the password from `android/key.properties` just to verify; the DN is enough.

### Release keystore location
- The upload keystore lives at `C:\Users\BDIL\.jamify\jamify-upload.jks`, outside the repo. `android/key.properties` points at it and is gitignored. Back up both files somewhere safe. If the keystore is lost, existing installs cannot be updated.

### Grey boxes where the player or text should be (release build only)
- **Symptom:** the expanded player and the room's video show large grey rectangles and text is missing. Debug builds look fine.
- **Cause:** in release mode a widget that throws shows a grey `ErrorWidget`. Two ancestors were missing for the player layer: an `Overlay` (`youtube_player_iframe` builds an `OverlayPortal`) and a `Material` (Slider, InkWell, IconButton).
- **Fix:** `app.dart` wraps the whole app in one `Overlay` (`_Shell`) and the player layer sits inside `Material(type: transparency)`. Run `flutter run --release` or read `adb logcat` to see the real exception when you see grey.

### The YouTube video cannot be rounded or put under glass
- **Cause:** the video renders into the nearest `Overlay`, above everything the app draws in that entry. It cannot be clipped or blurred from Flutter.
- **Fix:** design around it. The mini player shows a small square-cornered video next to glass controls, and the full player gives the video its own 16:9 row.

### Photos, files, and voice notes (architecture)
- Private bucket `chat-media`, path `rooms/{roomId}/{messageId}/{name}`, readable and writable only by room members (policies call `private.is_member`). Limit 5 MB per file, 30 media messages per user per day.
- Outbox order: upload first (upsert, so a retry is safe), then insert the message row. Photos are compressed to 1280 px with location data removed.
- Receivers download on demand into the app's private folder; saving goes to Pictures/Jamify or Downloads/Jamify through MediaStore (no storage permission on Android 10+).
- **Known limit:** deleting messages or leaving or ending a room does not delete the files in storage. A scheduled cleanup job is still needed.

### Blue text and buttons invisible in dark mode
- **Cause:** Material colors text buttons, outlined buttons, links, and focus with `ColorScheme.primary`. Dark `primary` was Regal Navy (#18356D), almost the same as the dark canvas.
- **Fix:** dark `primary` is Navy Light (#7B9CE0); filled buttons set `backgroundColor: AppColors.navyBright` explicitly in `filledButtonTheme`. Never hard-code Regal Navy as a foreground on dark.

### Sheets hidden under the mini player
- **Cause:** the player layer is drawn above the app's Navigator (it lives in `MaterialApp.builder`), so every route, sheet, and dialog renders underneath it.
- **Fix:** open sheets with `showAppSheet` (`lib/app/widgets/app_sheet.dart`), which caps the height below the docked mini player. Inside the full player there is no Navigator: use in-layer menus, and open sheets through `rootNavigatorKey` after collapsing the player.

### Voice note not sent after a quick hold, or the start is cut off
- **Cause:** recording waited for the YouTube WebView to pause before starting the microphone. On a phone that can take long enough that the finger is already up, and the note fell under the 0.7-second minimum and was dropped without a message.
- **Fix:** the music pause runs in parallel. A tap starts hands-free recording; a short hold switches to hands-free instead of being thrown away; a note that is still too short shows "Too short to send".

### Music stays paused ("Tap play to join") after a voice note
- **Cause:** after the resync seek, the autoplay check ran after 2 seconds while the player was still buffering and treated that as a refusal.
- **Fix:** the check waits while the state is buffering or unstarted (up to about 9 seconds) and clears the prompt when playback starts.

### Removing a reaction in realtime
- Realtime cannot filter DELETE events by `room_id`, so a removed reaction keeps its row with an empty emoji (an UPDATE). A daily cron job prunes empty rows after a day and all rows after 8 days.

### Gray heart instead of a red one
- **Cause:** the bundled Inter font has its own plain glyph for U+2764, so the emoji font is never asked.
- **Fix:** draw emoji with `kEmojiStyle` (`fontFamily: 'Noto Color Emoji'`), which falls back to the system color emoji font.

### Riverpod "Using ref when a widget is about to or has been unmounted" on leaving a room
- **Cause:** a `late final` field initialized with `ref.read(...)` runs on first access. The room screen first touched it inside `dispose()` (to stop playback and cancel the recorder), so `ref` was read after unmount.
- **Fix:** read providers in `initState` and only use the fields afterwards. Never call `ref` from `dispose()`. Hot reload does not re-run `initState`, so use `R` (hot restart) after such a change.

### Back on the full player exits the app (or pops the hidden room)
- **Cause:** the player layer sits above the Navigator and listened for Back with `WidgetsBindingObserver.didPopRoute`. go_router's root back button dispatcher is asked first, so Back popped the room hidden under the full player, and the next Back left the app.
- **Fix:** the layer registers a `ChildBackButtonDispatcher` on `goRouter.backButtonDispatcher` and calls `takePriority()` (again on every expand). It returns true only while the menu or the full player is open, so normal Back still works.

### Pause icon and "Press play to start" at the same time
- **Cause:** when nobody else is listening, the phone cues the song paused (`waitingForPlay`), but the stored room row can still say playing. The button read the row, so it showed pause, and pressing it paused the room.
- **Fix:** buttons use `PlayerHost.playingHere` (room playing and this phone playing), and `togglePlay` starts playback while `waitingForPlay`.

### Music pauses for a few seconds when a sheet opens
- **Cause:** a sheet or route over the YouTube WebView makes Android recreate the video surface, and the WebView pauses. Only the 5-second drift check brought it back, and meanwhile the bar said "Tap play to join the music".
- **Fix:** `PlayerHost` watches the player state, and when it goes from playing to paused while the room is playing (and nobody chose to pause: not following, voice note, or waiting for Play), it resyncs after 600 ms.

### Menus and dialogs hidden under the mini bar
- **Cause:** the player layer is drawn above the Navigator, so it covers popup menus and dialogs too (the room menu's first item, a dialog pushed up by the keyboard).
- **Fix:** popup menus under the app bar use `offset: Offset(0, miniPlayerInset(activePlayerHost))`, and dialogs use `insetPadding: dialogInsets()` (both in `player_overlay.dart`). Use them for any new menu or dialog.

### Menus and dialogs hidden under the mini bar
- **Cause:** the player layer is drawn above the Navigator, so it covers popup menus and dialogs too (the room menu's first item, a dialog pushed up by the keyboard).
- **Fix:** popup menus under the app bar use `offset: Offset(0, miniPlayerInset(activePlayerHost))`, and dialogs use `insetPadding: dialogInsets()` (both in `player_overlay.dart`). Use them for any new menu or dialog.

### Looping animations and `pumpAndSettle`
- The home and chat use `Aurora` (a slow animated glow). Widget tests that `pumpAndSettle` must turn on reduced motion (`MediaQuery(disableAnimations: true)` in the test app builder), which `Aurora` honors, or the pump never settles.

### Hot reload when `flutter run` is started in the background
- PowerShell 5.1 does not stream a pipeline into a native command, so `Get-Content -Wait | flutter run` produces nothing. Use `build\flrun.ps1`: it starts `flutter run` with redirected stdin, logs to `build\flrun.log`, and forwards lines appended to `build\fl_cmd.txt` (`r` hot reload, `R` hot restart).

### Recording or playing a voice note while music plays
- Recording or playing a voice note pauses the shared music on that device only. Everyone else keeps listening. When the note ends, is canceled, or the user leaves the room, the device jumps back to the live position. Recording and voice playback are mutually exclusive (starting one stops the other).

### Profile upsert fails with 'permission denied for table profiles' after column grants
- Phase 11 replaced the table-wide grants on `profiles` with column grants (so `friend_code` stays private). The app saves a profile with an upsert, which becomes `INSERT ... ON CONFLICT DO UPDATE SET id, name` and therefore needs UPDATE on the `id` column too. Without it new users saw "You don't have access to do that" on the welcome screen. Fixed by `grant update (id, name, avatar_path, bio)`. RLS still limits writes to the user's own row. Lesson: after narrowing grants, test onboarding with a fresh install.

### Push only arrives while the app is open
- `send-push` skips members whose `room_members.last_seen_at` is recent. If the client never clears it, a backgrounded phone looks present. The client now calls `mark_away` (clears `last_seen_at`) on background and when the last room screen closes, and the heartbeat only runs for rooms whose screen is open. Check `send-push` function logs (`push message {sent..}`) instead of reading `device_tokens`.

### Online status and typing indicator look wrong
- Room-channel presence stayed tracked while the app was backgrounded. Online status now comes from one global realtime channel (`PresenceService`) that is only tracked while the app is in the foreground; typing flags expire after 4 s, are cleared when the sender's message arrives, and are hidden for people who are not online.

### Delete for everyone, view once, and the local copy
- Messages are purged from the server after delivery, so deletes and view-once opens travel through a separate `message_events` table (realtime plus catch-up, pruned after 8 days). A late copy of an already-deleted message is ignored, and `delete_message` also clears a pin on that message. Deleted media files in Storage are not removed yet.

### Screenshots from adb are corrupt
- In PowerShell `adb exec-out screencap -p > file.png` re-encodes the bytes. Use `cmd /c ""<adb>" exec-out screencap -p > S:\Jamify\build\x.png"`. Screenshots may also lag a few seconds behind a fresh install; relaunch the app with `adb shell monkey -p com.jamify.jamify -c android.intent.category.LAUNCHER 1`. A first Gradle debug build after adding plugins can take about 15 minutes.
### Sign-in options and their setup (Google, email, guest)
- Nothing signs in by itself any more: the app shows the sign-in screen first. The Google button is hidden until `GOOGLE_WEB_CLIENT_ID` (the OAuth *Web application* client id, not the Android one) is in `config/local.json`. In Supabase > Auth > Providers turn on Google with that client id and its secret, and turn on 'Skip nonce checks' (the native Android picker sends no nonce). Add the SHA-1 of the debug key and of the release key to the Android OAuth client in Google Cloud, or the picker fails with a developer error.
- Email and password: Supabase > Auth > Providers > Email. With 'Confirm email' on, a new account gets no session until the link in the email is opened, so the app tells the person to open it and then sign in. Turn it off for instant sign-up. Free Supabase email sending is limited to a few messages an hour; add custom SMTP before real users arrive.
- Guests (anonymous) can add an email later with 'Keep your account safe'; it uses `updateUser` so the same account keeps its friends, rooms and username. Signing out of a guest account with no email loses it.
- Usernames are lowercase and unique. `search_users` matches the start of a username (at least 2 characters), never the display name.
- Signing out restarts the app state (`AppRestart`) and wipes the local chat database, so the next account never sees the previous account's messages.
- Google still fails after that: confirm the **release** keystore SHA-1 (and debug) are both on the Android OAuth client, Supabase Google has **Skip nonce checks**, and the app was built with `--dart-define-from-file=config/local.json` so the Web client id is compiled in.
- Phone release APK: picker opens, you pick an account, then nothing — almost always the **release** SHA-1 is missing. Upload key SHA-1: `14:96:28:72:94:7B:BC:EA:E4:EC:A3:AD:D7:4D:1B:A1:F5:59:AC:20`. Debug SHA-1: `01:8C:DA:D1:BF:1E:61:82:08:98:AD:1D:9A:77:D8:09:9D:A2:0A:AF`. Google Cloud Console → APIs & Services → Credentials → your **Android** OAuth client (`com.jamify.jamify`) → add both fingerprints → save (can take a few minutes). Emulator debug builds need the debug SHA; Play/sideloaded release APKs need the release SHA.
- Leave then rejoin while music is playing: AutoJoin only used to react to new `room_playback` events, and leave marked the room declined until pause. Fixed with `catchUp` on join/open (clears decline and fetches current playback).
- Disappearing messages and idle-room purge are **hard DELETE** in Postgres (keep_chat rooms are skipped). Chat is local-first: Drift + on-device media files, with Supabase as the relay and `chat-media`/`avatars` storage.
