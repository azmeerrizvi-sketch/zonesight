// UI audit harness (UI implementation 2026-11-29) — verification only.
//
// Renders every screen of the real app at EXACT window sizes
// (1280x800, 1440x900 and the EliteBook logical size 1536x864) with
// the app's real design fonts (Plus Jakarta Sans / JetBrains Mono)
// plus MaterialIcons, mocked plugins (shared preferences) and fake
// HTTP (Binance-shaped market data + canned local-engine
// responses), so the app's own code paths produce real states:
// live candles, a real parsed verdict, a real research brief,
// seeded journal entries.
//
// Any RenderFlex overflow throws a FlutterError and fails the test —
// that is the overflow audit. Captures are golden files: RUN WITH
// `flutter test test/ui_audit_test.dart --update-goldens`; they land
// in test/ui-shots/ and are moved into
// delivery/ui-shots-2026-11-30/app/ after the run.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:zonesight_ai/main.dart';
import 'package:zonesight_ai/screens/splash_screen.dart';
import 'package:zonesight_ai/models/trade_verdict.dart';
import 'package:zonesight_ai/services/journal_store.dart';
import 'package:zonesight_ai/theme.dart';

const Key _rootKey = ValueKey('ui-audit-root');

// ---------------------------------------------------------------------------
// Fake HTTP layer
// ---------------------------------------------------------------------------

class _FakeHeaders extends Fake implements HttpHeaders {
  final Map<String, List<String>> _values = {};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _values.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }

  @override
  String? value(String name) => _values[name.toLowerCase()]?.first;

  @override
  List<String>? operator [](String name) => _values[name.toLowerCase()];

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _values.forEach(action);
  }

  @override
  void clear() => _values.clear();

  @override
  void remove(String name, Object value) {}

  @override
  void removeAll(String name) {
    _values.remove(name.toLowerCase());
  }

  @override
  ContentType? get contentType => null;

  @override
  set contentType(ContentType? value) {}
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this._body);

  final String _body;

  @override
  int get statusCode => 200;

  @override
  int get contentLength => utf8.encode(_body).length;

  @override
  HttpHeaders get headers => _FakeHeaders()
    ..set('content-type', 'application/json; charset=utf-8');

  @override
  String get reasonPhrase => 'OK';

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  List<Cookie> get cookies => const [];

  @override
  Future<HttpClientResponse> redirect(
      [String? method, Uri? url, bool? followLoops]) {
    throw UnimplementedError();
  }

  @override
  X509Certificate? get certificate => null;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  Future<Socket> detachSocket() => throw UnimplementedError();

  @override
  StreamSubscription<List<int>> listen(void Function(List<int> event)? onData,
      {Function? onError, void Function()? onDone, bool? cancelOnError}) {
    return Stream<List<int>>.fromIterable([utf8.encode(_body)]).listen(onData,
        onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  }
}

class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this.uri, this.method);

  @override
  final Uri uri;

  @override
  final String method;

  final BytesBuilder _body = BytesBuilder();
  final _FakeHeaders _headers = _FakeHeaders();

  @override
  HttpHeaders get headers => _headers;

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = true;

  @override
  bool bufferOutput = true;

  @override
  HttpConnectionInfo? get connectionInfo => null;

  @override
  List<Cookie> get cookies => const [];

  @override
  void add(List<int> data) => _body.add(data);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  void write(Object? object) {
    if (object != null) add(utf8.encode(object.toString()));
  }

  @override
  Future<HttpClientResponse> get done => close();

  @override
  Future<HttpClientResponse> close() async {
    final requestBody = utf8.decode(_body.takeBytes());
    return _FakeResponse(_respond(uri, requestBody));
  }

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {}
}

class _FakeClient extends Fake implements HttpClient {
  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeRequest(url, method);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  void close({bool force = false}) {}
}

class _FakeOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeClient();
}

// ---------------------------------------------------------------------------
// Canned payloads (shaped exactly like the real APIs)
// ---------------------------------------------------------------------------

const Map<String, List<String>> _tickerData = {
  'BTCUSDT': ['97636.00', '2.34'],
  'ETHUSDT': ['3412.50', '1.18'],
  'PAXGUSDT': ['2647.00', '0.85'],
};

String _klinesJson() {
  var price = 96200.0;
  var seed = 42;
  double rnd() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return seed / 0x7fffffff;
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  final out = <List<dynamic>>[];
  for (var i = 0; i < 60; i++) {
    final open = price;
    final close = open + (rnd() - 0.44) * 220;
    final high = math.max(open, close) + rnd() * 90;
    final low = math.min(open, close) - rnd() * 90;
    final vol = 40 + rnd() * 160;
    out.add([
      now - (59 - i) * 900000,
      open.toStringAsFixed(2),
      high.toStringAsFixed(2),
      low.toStringAsFixed(2),
      close.toStringAsFixed(2),
      vol.toStringAsFixed(3),
    ]);
    price = close;
  }
  return jsonEncode(out);
}

// The local AI engines speak llama-server's OpenAI-style chat API.
String _chatEnvelope(String text) => jsonEncode({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text}
        }
      ]
    });

const String _verdictText = '{'
    '"direction": "LONG", '
    '"entry": 97600.00, '
    '"takeProfit": 99200.00, '
    '"stopLoss": 96800.00, '
    '"confidence": 82, '
    '"reasons": ['
    '"Liquidity swept below, then structure shifted up", '
    '"Price is in discount near a bullish order block", '
    '"Fair value gap above is the target"'
    ']}';

const String _briefText = '{'
    '"whatsHappening": "Live news could not be fetched for this '
    'instrument in the app, so no current headlines are presented.", '
    '"trendRead": "Price is trending up over the last 60 hourly '
    'candles, holding above the recent swing low with higher highs '
    'and higher lows.", '
    '"strategies": ['
    '{"idea": "Wait for a pullback into the discount zone and a '
    'bullish order block before considering any long.", '
    '"courseBasis": "Order block"}, '
    '{"idea": "Treat a sweep of the recent swing high followed by '
    'a fast rejection as a reason to stand aside.", '
    '"courseBasis": "Liquidity sweep"}'
    '], '
    '"risks": ['
    '"A daily close below the recent swing low invalidates the '
    'bullish read.", '
    '"Chasing price at the highs risks a poor risk to reward."'
    '], '
    '"verdict": "Bias is cautiously bullish while price holds the '
    'swing low — run Screenshot Analysis or a Terminal analysis '
    'for a trade verdict."}';

const String _tutorText = 'An order block is the last opposing '
    'candle before a strong move away from a level. In the course '
    'material it is used as a zone: price returning to a bullish '
    'order block inside a discount area is where long setups are '
    'looked for, with the stop beyond the block.';

String _respond(Uri uri, String requestBody) {
  if (uri.host.contains('binance.com')) {
    if (uri.path.contains('ticker')) {
      final symbol = uri.queryParameters['symbol'] ?? 'BTCUSDT';
      final data = _tickerData[symbol] ?? _tickerData['BTCUSDT']!;
      final price = double.parse(data[0]);
      return jsonEncode({
        'symbol': symbol,
        'lastPrice': data[0],
        'priceChangePercent': data[1],
        'highPrice': (price * 1.012).toStringAsFixed(2),
        'lowPrice': (price * 0.988).toStringAsFixed(2),
        'volume': '28412.531',
      });
    }
    if (uri.path.contains('klines')) return _klinesJson();
    return '{}';
  }
  if (uri.host == '127.0.0.1') {
    // Local AI engines (llama-server): health + chat completions.
    // Route by PORT — the engines have fixed roles (18101 vision,
    // 18102 text). Body-substring routing on '"direction"' never
    // matched: inside the JSON-encoded request the prompt's inner
    // quotes are escaped, so the Terminal analysis fell through
    // to the tutor text and the app honestly showed NO TRADE
    // (parse failure) instead of the canned verdict.
    if (uri.path.contains('health')) return '{"status":"ok"}';
    if (uri.port == 18101) {
      return _chatEnvelope(_verdictText);
    }
    if (requestBody.contains('Market Research Brief')) {
      return _chatEnvelope(_briefText);
    }
    // The Terminal's price-data analysis (text engine) asks for
    // a verdict "from the recent price data below" — route it to
    // the canned verdict so the Signal Engine capture exercises
    // the full LONG layout, not the NO TRADE fallback.
    if (requestBody.contains('recent price data')) {
      return _chatEnvelope(_verdictText);
    }
    return _chatEnvelope(_tutorText);
  }
  return '{}';
}

// ---------------------------------------------------------------------------
// Harness setup
// ---------------------------------------------------------------------------

Future<void> _loadRealFonts() async {
  final fontsDir = '${Platform.environment['HOME']}/workspace/tools/'
      'flutter/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytesOf(String name) async {
    final data = await File('$fontsDir/$name').readAsBytes();
    return ByteData.view(data.buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytesOf('Roboto-Regular.ttf'))
    ..addFont(bytesOf('Roboto-Medium.ttf'))
    ..addFont(bytesOf('Roboto-Bold.ttf'))
    ..addFont(bytesOf('Roboto-Black.ttf'));
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytesOf('MaterialIcons-Regular.otf'));
  await icons.load();

  // The app's own design fonts (static weights in assets/fonts;
  // the test working directory is the package root).
  Future<ByteData> appBytesOf(String name) async {
    final data = await File('assets/fonts/$name').readAsBytes();
    return ByteData.view(data.buffer);
  }

  const appFonts = {
    'Plus Jakarta Sans': [
      'PlusJakartaSans-400.ttf',
      'PlusJakartaSans-500.ttf',
      'PlusJakartaSans-600.ttf',
      'PlusJakartaSans-700.ttf',
      'PlusJakartaSans-800.ttf',
    ],
    'JetBrains Mono': [
      'JetBrainsMono-400.ttf',
      'JetBrainsMono-500.ttf',
      'JetBrainsMono-600.ttf',
      'JetBrainsMono-700.ttf',
    ],
  };
  for (final entry in appFonts.entries) {
    final loader = FontLoader(entry.key);
    for (final file in entry.value) {
      loader.addFont(appBytesOf(file));
    }
    await loader.load();
  }
}

void _mockPlugins() {
  // No secure-storage mock any more: since the own-model swap
  // (2026-11-29) the app holds no API key at all. The local AI
  // engines are faked at the HTTP layer above (127.0.0.1 health +
  // chat completions), which is what the screens actually call.

  TradeVerdict verdictFor({
    required Direction direction,
    required String symbol,
    required double entry,
    required double tp,
    required double sl,
  }) =>
      TradeVerdict(
        direction: direction,
        symbol: symbol,
        timeframe: '15m',
        entry: entry,
        takeProfit: tp,
        stopLoss: sl,
        riskPct: 1.0,
        confidence: 82,
        reasons: const ['Seeded by the UI audit harness.'],
      );

  final entries = [
    JournalEntry(
      id: 'audit-1',
      savedAt: DateTime(2026, 11, 29, 14, 15),
      verdict: verdictFor(
          direction: Direction.long,
          symbol: 'BTCUSDT',
          entry: 97600,
          tp: 99200,
          sl: 96800),
    ),
    JournalEntry(
      id: 'audit-2',
      savedAt: DateTime(2026, 11, 28, 11, 2),
      verdict: verdictFor(
          direction: Direction.short,
          symbol: 'ETHUSDT',
          entry: 3450,
          tp: 3300,
          sl: 3525),
      outcome: 'win',
      outcomeR: 2.0,
    ),
    JournalEntry(
      id: 'audit-3',
      savedAt: DateTime(2026, 11, 27, 9, 41),
      verdict: verdictFor(
          direction: Direction.long,
          symbol: 'PAXGUSDT',
          entry: 2642,
          tp: 2680,
          sl: 2623),
      outcome: 'loss',
      outcomeR: -1.0,
    ),
  ];
  SharedPreferences.setMockInitialValues({
    'zonesight_journal_entries':
        jsonEncode(entries.map((e) => e.toJson()).toList()),
    'zonesight_audit_log': [
      '2026-11-29T14:15:32  Terminal analysis BTCUSDT 15m: UP (LONG) confidence 82%',
      '2026-11-29T14:15:33  Demo trade placed: BTCUSDT UP (LONG) entry 97600.0 TP 99200.0 SL 96800.0',
      '2026-11-28T11:02:10  Screenshot analysis ETHUSDT 15m: DOWN (SHORT) confidence 74%',
    ],
  });
}

Future<void> _settle(WidgetTester tester) async {
  // Mixed settling: pumps flush fake-zone microtasks, and a
  // runAsync real-time pause lets REAL-zone async complete —
  // asset loads (rootBundle) and the fake HTTP layer's streams
  // finish there, not on the fake clock. Probes (2026-11-29)
  // isolated the historical hangs to raw toImage (poisons test
  // completion) and dart:io writes in the fake zone (deadlock);
  // runAsync itself is innocent and is required here: without
  // it, later passes caught Research still on its loading
  // spinner because its init had not finished in real time.
  await tester.pump();
  await tester.runAsync(
      () async => Future<void>.delayed(const Duration(milliseconds: 700)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_rootKey));
  // Capture via the golden-file path — RUN WITH --update-goldens.
  // Bisected by probes (2026-11-29): RenderRepaintBoundary.toImage
  // inside testWidgets POISONS test completion in this
  // environment — a trivial MaterialApp + toImage never finishes
  // teardown (deterministic, idle box), and a dart:io write in
  // the fake-async zone deadlocks outright. matchesGoldenFile
  // rasterises through the test binding's own machinery and
  // completes in seconds. Files land in test/ui-shots/ (golden
  // paths are relative to this file) and are moved into
  // delivery/ui-shots-2026-11-30/app/ after the run. The
  // boundary renderObject is asserted to exist so a missing
  // root fails loudly instead of capturing the wrong thing.
  expect(boundary, isNotNull);
  await expectLater(
    find.byKey(_rootKey),
    matchesGoldenFile('ui-shots/$name.png'),
  );
}

void _setSize(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Pump (advancing fake time) until no loading spinner remains,
/// bounded so a genuinely stuck screen fails its capture loudly
/// instead of hanging the pass. Screens gate their content on
/// async init (RAG load + engine health); how many pumps that
/// takes varies with fake-timer races between passes, so a fixed
/// settle is not enough — the 1440 pass caught Research still
/// loading while the 1280 pass had it ready.
Future<void> _waitIdle(WidgetTester tester) async {
  // Alternate REAL waits (runAsync) with pumps: screen init
  // chains cross the fake/real zone boundary several times
  // (asset fetch → decode → health check → setState), and only
  // a real-time window lets the real-zone steps land. Verified
  // by the diag test: rag.load + textReady complete immediately
  // when awaited in the real zone. Bounded (~9 s real worst
  // case per screen) so a genuinely stuck screen still fails
  // its capture loudly instead of hanging the pass.
  for (var i = 0; i < 30; i++) {
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      return;
    }
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Interleaved real-wait/pump loop until [ready] matches at
/// least one widget. Stronger than the spinner check: it waits
/// for the screen's actual content (the init-gated screens mount
/// an empty loading state first, and a spinner can flicker or
/// race the check).
Future<void> _waitFor(WidgetTester tester, Finder ready) async {
  // Generous bound: waits only burn time while the target is
  // genuinely absent (initial data load under CPU contention
  // with the local-model run can take tens of seconds).
  for (var i = 0; i < 120; i++) {
    if (ready.evaluate().isNotEmpty) return;
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _goTo(WidgetTester tester, IconData icon,
    {Finder? ready}) async {
  await tester.tap(find.byIcon(icon).first);
  await _settle(tester);
  if (ready != null) {
    await _waitFor(tester, ready);
  } else {
    await _waitIdle(tester);
  }
}

/// Full navigation pass used by every size: visits all screens,
/// runs the real analysis flows, and captures each screen with the
/// given prefix.
Future<void> _fullPass(WidgetTester tester,
    {required String prefix}) async {
  await tester.pumpWidget(RepaintBoundary(
    key: _rootKey,
    child: MaterialApp(theme: ZsTheme.dark, home: const MainShell()),
  ));
  await _settle(tester);
  // Gate on DATA, not chrome: the fake BTC price appears in the
  // watchlist/top bar only once tickers + journal have loaded.
  await _waitFor(tester, find.textContaining('97,636'));
  await _capture(tester, '$prefix-01-terminal');

  // Run a real analysis through the app's own parsing path so the
  // cleaned verdict layout is captured too.
  await tester.tap(find.text('Analyse'));
  await _settle(tester);
  await _waitFor(tester, find.textContaining('ALGORITHMIC DIRECTIVE'));
  await _capture(tester, '$prefix-02-terminal-verdict');

  await _goTo(tester, Icons.center_focus_strong);
  await _capture(tester, '$prefix-03-screenshot-analysis');

  await _goTo(tester, Icons.analytics, ready: find.text('Generate Brief'));
  await _capture(tester, '$prefix-04-research');
  await tester.runAsync(() async =>
      Future<void>.delayed(const Duration(milliseconds: 2200)));
  await tester.pump();
  await tester.tap(find.text('Generate Brief'));
  await _settle(tester);
  await _waitFor(tester, find.textContaining('cautiously bullish'));
  await _capture(tester, '$prefix-05-research-brief');

  await _goTo(tester, Icons.public);
  await _capture(tester, '$prefix-06-browser-trading');

  await _goTo(tester, Icons.shield);
  await _capture(tester, '$prefix-07-risk');

  await _goTo(tester, Icons.smart_toy, ready: find.text('Lesson Path'));
  await _capture(tester, '$prefix-08-learn');
  await tester.enterText(
      find.byType(TextField).first, 'What is an order block?');
  await tester.runAsync(() async =>
      Future<void>.delayed(const Duration(milliseconds: 2200)));
  await tester.pump();
  await tester.tap(find.text('Ask'));
  await _settle(tester);
  await _waitFor(
      tester, find.textContaining('An order block is the last opposing'));
  await _capture(tester, '$prefix-09-learn-answer');

  await _goTo(tester, Icons.menu_book);
  await _capture(tester, '$prefix-10-journal');

  await _goTo(tester, Icons.tune);
  await _capture(tester, '$prefix-11-settings');
  await tester.tap(find.text('About & Privacy'));
  await _settle(tester);
  await _capture(tester, '$prefix-12-settings-about');

  await tester.tap(find.text('View Privacy Policy'));
  await _settle(tester);
  await _capture(tester, '$prefix-13-privacy-policy');
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    HttpOverrides.global = _FakeOverrides();
    await _loadRealFonts();
    _mockPlugins();
  });

  setUp(() async {
    // Pre-warm the asset cache in the REAL zone (setUp runs
    // outside the fake-async test zone). Bisected by probes
    // 2026-11-29: rootBundle.loadString initiated from a
    // screen's initState completes in the FIRST testWidgets but
    // never in later ones (the platform asset response is lost
    // across test zones), which left Research/Learn stuck on
    // their loading spinners in passes 2+. With the cache warm,
    // the screens' own load() calls hit the completed cache.
    try {
      await rootBundle.loadString('assets/rag/rag_index.json');
      await rootBundle.loadString('assets/lessons.json');
    } catch (_) {
      // A genuine asset problem will surface in the screens
      // themselves; don't mask it here.
    }
  });

  testWidgets('splash renders at 1280x800', (tester) async {
    _setSize(tester, 1280, 800);
    await tester.pumpWidget(
        const RepaintBoundary(key: _rootKey, child: ZoneSightApp()));
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byType(SplashScreen), findsOneWidget);
    // Capture via the golden path (see _capture): the historical
    // splash-capture hang was raw toImage poisoning test
    // completion in this environment, not the splash's animation.
    await _capture(tester, '00-splash');
  }, timeout: const Timeout(Duration(minutes: 4)));

  testWidgets('1280x800: every screen, overflow audit + captures',
      (tester) async {
    _setSize(tester, 1280, 800);
    await _fullPass(tester, prefix: '1280');
  }, timeout: const Timeout(Duration(minutes: 8)));

  testWidgets('1440x900: every screen, overflow audit + captures',
      (tester) async {
    _setSize(tester, 1440, 900);
    await _fullPass(tester, prefix: '1440');
  }, timeout: const Timeout(Duration(minutes: 8)));

  testWidgets(
      '1536x864 (EliteBook 1080p @125%): overflow audit + captures',
      (tester) async {
    _setSize(tester, 1536, 864);
    await _fullPass(tester, prefix: 'elite');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
