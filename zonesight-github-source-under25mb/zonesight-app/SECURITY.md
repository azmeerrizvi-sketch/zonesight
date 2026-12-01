# ZoneSight AI — Pre-launch security checklist (SPEC-v4 §13)

Adopted from the @namansoni.ai reel the user sent 2026-11-22 ("iske uper bhi ghoor kro").
Pass run: **Wed 2026-11-25** (security-hardening day). Evidence for each item below.

## 1. Rate limiting on every API surface — PASS (client-side)

- `GeminiService` now throttles its own calls: one request at a time, minimum
  2 seconds between requests, enforced statically so it covers every screen
  (`lib/services/gemini_service.dart`: `_tryAcquireSlot` / `_releaseSlot`).
  A throttled call returns a NO TRADE verdict with a plain "please wait"
  message — never a fabricated trade call.
- The Screenshot and Terminal screens already guard double-press with an
  in-flight flag; the service-level guard is the backstop for all callers.
- Gemini calls are user-keyed (each user brings their own key), so abuse is
  also bounded by Google's per-key quotas.
- No ZoneSight server exists, so there is no server API surface to rate-limit.

## 2. Validate every input — PASS

- **Gemini API key** (Settings): must start with `AIza` and be at least 20
  characters, or it is rejected with a plain message and never stored.
- **Risk settings** (Settings): every value is clamped to a hard cap on save
  and the clamped values are shown back in the fields — risk per trade
  0.1–5%, daily loss $0–$1,000,000, max trades 1–20/day, balance $1–$1bn.
- **RiskCore** (defense in depth): the constructor clamps `riskPctPerTrade`
  to 0.1–5% (`lib/services/risk_core.dart`), so no caller can build a core
  with an uncapped risk %.
- **Symbol / timeframe**: fixed dropdowns, not free text.
- **Chart upload**: image files only, 10 MB limit, enforced in the
  Screenshot screen before anything is read.
- **Model name**: free text in Settings, but it is only ever interpolated
  into the Gemini model path; an unknown model fails safely as NO TRADE.

## 3. Never commit API keys/secrets — PASS

- Verified 2026-11-25: `git log -p --all -S "AIza"` returns nothing; a
  case-insensitive scan of `lib/`, `test/`, `pubspec.yaml`, `windows/`,
  `linux/` finds no key, password or secret literal.
- The app never ships a key: `GeminiService` reads the key only from
  `flutter_secure_storage`, entered by the user in Settings. The user's
  personal key is not in the repo, the app, or any asset.
- **Fix applied this pass:** the key used to travel in the Gemini request
  URL (`?key=...`). It now travels only in the `x-goog-api-key` header, so
  it cannot leak into logs, error text or crash reports.
- `pubspec.lock` is committed (pinned dependency versions, see item 4);
  build output (`/build/`) is gitignored.

## 4. Check package/dependency versions — PASS (pinned via lockfile)

- `pubspec.lock` is committed: flutter_secure_storage 9.2.4,
  shared_preferences 2.3.3, http 1.2.2, file_picker 8.1.4,
  path_provider 2.1.4 (caret ranges in `pubspec.yaml`, exact pins in the
  lockfile). No new dependency was added in this pass.
- Note: `flutter pub outdated` / audit could not be run on this VM — no
  Flutter SDK is installed here (verified 2026-11-25). Run it on the
  Windows build machine before the 2026-11-28 delivery and record the
  result here.

## 5. Safe error handling — PASS

- Every Gemini failure path returns a NO TRADE verdict (or null for Ask AI)
  with a plain message. No exception text, stack trace or request detail
  reaches the user.
- **Fix applied this pass:** two catch blocks used to embed
  `e.toString()` in the user-facing reason. They now return a generic
  "Analysis failed. Check your connection and try again." message.
- No `print` / `debugPrint` calls exist in `lib/` (verified by scan).

## 6. File-upload size limits — PASS

- Screenshot upload: 10 MB limit, enforced before the bytes are kept
  (`lib/screens/screenshot_analysis_screen.dart`). Oversize files are
  rejected with a plain message. It is the only file-upload path in the app.

## 7. Data isolation between users — PASS (by architecture)

- Single-user desktop app: key (OS secure storage), settings, journal and
  audit log all live in the current Windows user profile only. There is no
  server, no shared store and no cross-user path; one user cannot see
  another user's data because no other user's data is ever on the machine.
- Broker passwords are never collected at all (SPEC-v4 §1): the user signs
  in inside the embedded browser themselves.

## Still open (not security items, tracked for delivery)

- **WebView2 embedding**: the Browser Trading screen honestly states the
  embedded browser is a Windows-build feature, but no `webview_windows`
  dependency is wired yet — the Windows build does not actually embed a
  browser. Needs the dependency + a Windows build to verify before it can
  be claimed as done.
- **Installer**: Inno Setup script + license + installer graphics added
  this pass (`windows/installer/`); the .exe itself is built on Windows
  (`flutter build windows --release` then `ISCC zonesight-ai-setup.iss`).
- **`flutter analyze` / tests** could not be run on this VM (no Flutter SDK
  installed here). Must be run on the build machine before delivery; the
  code changes in this pass were reviewed line-by-line instead.

## Compliance notes (2026-11-26)

Checked against the app's code and dependency list (`pubspec.yaml`):

- **No session-replay / analytics recording**: dependencies are only
  `flutter_secure_storage`, `shared_preferences`, `http`, `file_picker`,
  `path_provider`. No Hotjar/FullStory-type tool, no telemetry, no crash
  reporting. The only network calls are Binance's public price API and
  Google's Gemini API (with the user's own key, only on Analyse).
- **Fonts**: no `google_fonts` package and no web fonts — nothing is
  fetched from Google at runtime; the app uses Flutter's bundled/system
  fonts, so no visitor IP is shared with Google Fonts.
- **Age / children (DPDP)**: the app has no account and no sign-up, so no
  age or parental-consent flow exists to build. The Privacy Policy
  (in-app + `PRIVACY-POLICY.md`, effective 26 November 2026) states the
  app is 18+, is not directed at children, and collects no children's data.
- **Marketing email (CAN-SPAM)**: not applicable — the app sends no email
  of any kind.
