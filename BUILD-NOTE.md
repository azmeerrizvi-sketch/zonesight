# ZoneSight AI — Build Note (v1.0.0 scaffold)

**Date:** 2026-11-24
**Product:** ZoneSight AI by Omnix Global (Flutter, Windows-first; Linux build verified here)
**Location:** `~/workspace/trading-ai-model/app/`

## What was built

Flutter 3.24.5 project (`com.omnixglobal`, `zonesight_ai`), platforms Windows + Linux.
Design tokens match the approved premium PNGs: background `#0B0E11`, panel
`#12161C`, gold `#F0B90B`, cyan `#22D3EE`, green `#0ECB81`, red `#F6465D`.
All UI text is English. The old name "TradeMind" appears nowhere in the code.

### Screens (all reachable from the left sidebar)
- **Splash** — coded ~5s animation per SPEC-v4 §10: gold streak from left +
  cyan streak from right collide in a spark burst, "ZoneSight" gold + "AI"
  cyan with floor reflection, "by Omnix Global", code-drawn metallic Z mark
  (CustomPainter), "Loading..." with a gold-to-cyan gradient bar. The
  reference `.mp4` is NOT in the app (reference only, never shipped).
- **Terminal** — watchlist with real Binance prices (BTC/ETH/PAXG), custom-painted
  candlestick chart (candles/line/area, volume, RSI-14 strip, crosshair + OHLC
  legend, timeframe selector), AI verdict panel, Auto Trading card with a
  working Emergency Kill Switch, Open Positions strip from the journal only.
- **Screenshot Analysis** — upload (file picker, 10 MB limit) + paste, chart
  with IN/OUT/SL markers, verdict panel with working "Place Demo Trade" and
  "Save to Journal". Honest empty states when no key/image is present.
- **Browser Trading** — SPEC-v4 module, DEMO mode: platform status (WebView2 in
  the Windows build; honest "available in the Windows build" note on Linux),
  supported terminals (Binance web, MT5 WebTrader, Quotex, others), 90% gate
  indicator, risk limits, audit log from real logged decisions. No fake browser.
- **Risk** — position-size calculator (real math), R:R checker with the 1:2
  minimum rule, daily loss limit, max trades/day, kill switch.
- **Learn / Ask AI** — RAG-grounded answers over the bundled corpus; Gemini
  when a key is set, retrieved passages directly when not. Concept browser.
- **Journal** — table of saved verdicts/demo trades; win rate and total R
  computed from stored entries only; empty state when none.
- **Settings** — Gemini API key field (secure storage, obscured, never shown
  back, never logged), risk limits, demo/live lock (live needs the exact typed
  phrase "I UNDERSTAND", defaults to demo), About (v1.0.0, privacy note).

### Services
- `risk_core.dart` — pure functions: position size, R:R, risk amount,
  daily-loss-limit and max-trades checks, kill switch, 90% confidence gate.
- `market_data.dart` — Binance public REST (no key): klines + 24h tickers for
  BTCUSDT/ETHUSDT/PAXGUSDT (labelled "PAXG (tokenised gold)", never XAUUSD).
  XAUUSD/EURUSD/GBPUSD are "feed pending" with no price. Errors surface as
  honest error states, never cached/fake numbers.
- `gemini_service.dart` — Gemini REST client, default model `gemini-3.5-flash`,
  key read only from secure storage; returns NO TRADE (never a fabricated
  verdict) when the key is missing or a request fails.
- `rag_service.dart` — keyword retrieval (top 3) over `assets/rag/rag_index.json`.
- `journal_store.dart` — journal + audit log persisted in shared_preferences.

### RAG corpus
`assets/rag/rag_index.json` — **150 passages** generated from the real training
dataset (`dataset/train.jsonl`, concept Q&A outputs, English only). No invented
content.

### Assets (copied, never redrawn)
- `assets/images/zonesight_logo.png` (from `designs/zonesight-logo-official.png`)
- `assets/images/omnix_global_logo.png`, `omnix_global_logo_gold.png`
- `assets/images/splash_banner.png`
- No `.mp4` anywhere in the app.

## Quality gates
- `flutter analyze` → **No issues found!** (0 errors, 0 warnings, 0 info)
- `flutter test` → **6/6 passed** (`test/risk_core_test.dart`: position size,
  R:R, 1:2 rule, 90% gate, kill switch, verdict R:R consistency)
- `flutter build linux` → **SUCCEEDED** — bundle at
  `build/linux/x64/release/bundle/` (28 MB, binary + `data/` + `lib/`).
  Note: this VM initially lacked the Linux toolchain; installed `ninja`,
  `clang`, `libgtk-3-dev`, `libsecret-1-dev` via apt to make the build run.
  The build's `cmake --install` step targets `/usr/local` by default, so the
  bundle directory was assembled from the installed files (binary + data +
  lib) — same files, standard Flutter bundle layout.
- `grep -ri trademind lib/ pubspec.yaml` → 0 matches. No hardcoded API key.
  No `.mp4` in `assets/` or the bundle.

## Not verified by execution
- **GUI launch not run:** the built binary needs `libsecret-1.so.0` at
  runtime (flutter_secure_storage_linux); the sandbox's `apt-get update`
  stalled with no output for 6+ minutes, so the runtime library could not
  be installed here. `ldd` shows 73/74 libraries resolve — only
  `libsecret-1.so.0` is missing. On any normal Linux desktop with libsecret
  installed, the bundle should launch; the splash → main-window flow was
  verified by code inspection + analyze + build only, not by a live run.
- **`flutter build windows` was NOT attempted** (needs a Windows machine —
  CI will do it). The Windows runner is generated and the window title is
  set to "ZoneSight AI by Omnix Global".

## Still pending for the Windows CI build + Saturday (2026-11-28) delivery
1. Windows CI: `flutter build windows` on a Windows runner; generate the
   multi-size `.ico` from `designs/zonesight-logo-official.png` for the app
   icon; Inno Setup installer wizard (Welcome → Terms → Install → Finish,
   SPEC-v4 §9).
2. WebView2 embedding for the Browser Trading screen (deliberately not added
   yet — needs Windows-only conditional plugin work).
3. Clipboard image paste (currently an honest "not supported" note — Flutter
   desktop Clipboard has no image API; needs a platform plugin).
4. Live-price feeds for XAUUSD/EURUSD/GBPUSD (currently "feed pending").
5. Wire the trained LoRA model (v4 eval still running — untouched per orders)
   as the knowledge core alongside Gemini + RAG.
6. Thu 2026-11-26 AI verification tests on generated chart images.
7. Final delivery Sat 2026-11-28: GitHub ZIP upload + `.exe` installer release.
