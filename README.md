# PlaasMan

Android-first Flutter app for a private family cattle registry. Open **this folder** in Android Studio with the Flutter and Dart plugins. The original unmodified Compose starter is in `.starter/` and isn't needed to build the app.

## Try the local demo

[Preview the dashboard](docs/overview.png). On Windows you can use `.\flutterw.cmd run` with a connected Android device even when the project SDK isn't on PATH.

Flutter 3.50.3 / Dart 3.14.3, Android SDK 36, JDK 21. On the original development PC, set the Flutter SDK location to `%LOCALAPPDATA%\FamilyHerdSDK\flutter`. In PowerShell:

```powershell
$env:Path = "$env:LOCALAPPDATA\FamilyHerdSDK\flutter\bin;$env:Path"
flutter pub get
flutter run
```

With no defines the app opens a **separate demo database** with fictitious relatives, 24 active animals and two historical animals. Changes persist across restarts. Demo entries never upload. Use **Cattle → All statuses** to find historical animals. On the dashboard, owner counts open the active cattle for that owner. Tap a reminder circle to complete it. Reminders are shown inside the app; there are no scheduled OS notifications.

## Connect a family (administrator)

Use one private Appwrite project, the regional HTTPS endpoint ending in `/v1`, and an Android platform with package ID `com.example.plaasman`. Use a separate project for test data. The example uses IDs, not display names.

1. Create the three email/password accounts with display names, restrict new registrations in the Auth settings and add all three as **confirmed** members of team ID `family_farm`. The app offers no sign-up. Only the team gets function execution rights.
2. Create a TablesDB database with ID `family`, table ID `changes`, and one required string column `payload` of size 16000. Enable row security. Do **not** grant client write, update or delete permissions on the table. Leave public permissions empty. The function creates team-readable rows; no client writes directly.
3. Create bucket ID `cattle_photos`, JPEG extension `jpg`, max 4 MB, enabled file security. Grant only the family team create and read; no public access, client update or delete. Each upload uses a random ID and a team read permission.
4. Create a Python 3.12+ Appwrite Function with ID `herd`. Deploy the contents of [backend](backend/) with entry point `src/main.py` (standard library only; leave build command blank). Set execute access to the family team only. Do not enable a public domain or triggers. Set function variables `TEAM_ID=family_farm`, `DATABASE_ID=family`, `BUCKET_ID=cattle_photos`. Give its dynamic key only team read, row read/write and file read scopes. Allow a 30-second timeout. Appwrite supplies the endpoint, project and request identity at runtime. Do not put an admin key in Flutter.
5. Copy [appwrite.example.json](appwrite.example.json) to `appwrite.local.json` and replace the endpoint and project ID. Match the remaining IDs if you used different ones. These identifiers are not passwords; never include secrets in Dart defines.
6. Run `flutter run --dart-define-from-file=appwrite.local.json`. First sign-in requires internet. Before private distribution configure a release keystore and signing in [the Android build](android/app/build.gradle.kts); keep the key and passwords outside version control. A debug build is for testing only.

## Data and recovery

- Each phone keeps app-private SQLite and compressed JPEGs per account. A saved revision is also its outbox item. A secure session cookie is held separately in Android secure storage. Use a screen lock. Sign-out clears the local session, not queued edits; remote session revocation needs connectivity.
- Sync runs on sign-in, resume, changes, while open and via Android WorkManager when connected. **More → Sync now** retries manually. If the project is paused, reactivate it in Appwrite first. Do not clear the app's storage while pending work exists.
- Server row IDs are `recordId-revision`. One immutable snapshot records the full animal and the ownership change together. The function checks the author, exact predecessor, owner and destination membership. Retries of the same mutation are acknowledged; competing writes never replace a winner. In **More**, review the conflicting fields before keeping the shared version, then reapply desired changes. Older photos may remain in the bucket for recovery.
- Export records and photos separately from **More**. The JSON is private plaintext containing full history, author IDs, pending IDs and conflict drafts; keep it in protected storage. The photo archive includes locally cached files encrypted with AES-256-GCM and a password-derived key (PBKDF2-HMAC-SHA256, 600,000 iterations). Keep the password separately. Export after a successful sync. Archives are assembled in memory; use a small pilot herd.
- Restore photos first, then preview the JSON. Existing IDs and duplicate ear tags are skipped, not overwritten. Cloud recovery on a phone accepts only its own missing records without transfers. Other members' records normally return on sync. For total cloud loss, a trusted administrator must verify and replay the original shared history into a clean store; don't use a phone to impersonate prior authors.

## Verify

```powershell
flutter analyze
flutter test
python -m unittest discover -s backend -v
flutter build apk --debug --target-platform android-arm64
```

Tests use a temporary SQLite database and a simulated server; the Python tests exercise the function's commit rules. Before real use, sign in on two devices and compare counts, register a calf with a photo in flight mode, restart, reconnect, confirm one record, try simultaneous transfers, and check that an unrelated account cannot read or write. Test recovery with disposable data first. A live Appwrite project and release signing are not bundled.
