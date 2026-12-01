import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/research_brief.dart';
import '../models/trade_verdict.dart';

/// Local AI engine (own-model order, 2026-11-29 — replaces the
/// Gemini real-time layer of SPEC-v4 §11 in full).
///
/// ALL AI processing happens on the user's own device. Two
/// llama.cpp servers (llama-server, OpenAI-style HTTP API on
/// localhost) are bundled with the app:
///
/// - Vision engine (port 18101): Qwen2.5-VL-3B-Instruct (open
///   source, Q4_K_M quantised) reads chart screenshots. ZoneSight
///   did NOT train this vision model; it is wired to our course
///   RAG passages + live price context, and the risk core still
///   decides the final verdict. Fine-tuning it on our labelled
///   charts is a declared future round.
/// - Text engine (port 18102): ZoneSight's own LoRA model (trained
///   on the course corpus) answers Ask AI questions, powers the
///   Terminal's price-data analysis and writes research briefs,
///   grounded by the same RAG passages.
///
/// The app health-checks both engines and starts them automatically
/// when the bundled binaries are present next to the executable.
/// When an engine is not running, every entry point returns an
/// honest NO TRADE / unavailable state — never a fabricated answer
/// and never a cloud call. No API key exists anywhere in the app.
class LocalAiService {
  LocalAiService({
    int visionPort = visionPortDefault,
    int textPort = textPortDefault,
  })  : _visionBase = 'http://127.0.0.1:$visionPort',
        _textBase = 'http://127.0.0.1:$textPort';

  static const int visionPortDefault = 18101;
  static const int textPortDefault = 18102;

  /// Bundled engine layout next to the app executable:
  ///   ai-engine/llama-server[.exe]
  ///   ai-engine/models/qwen2.5-vl-3b-q4_k_m.gguf      (vision)
  ///   ai-engine/models/qwen2.5-vl-3b-mmproj-fp16.gguf (vision)
  ///   ai-engine/models/zonesight-lora.gguf            (text)
  static const String _engineDirName = 'ai-engine';
  static const String _visionModel = 'qwen2.5-vl-3b-q4_k_m.gguf';
  static const String _visionMmproj = 'qwen2.5-vl-3b-mmproj-fp16.gguf';
  static const String _textModel = 'zonesight-lora.gguf';

  final String _visionBase;
  final String _textBase;

  // One local request at a time across every screen (the engines
  // are single-slot); static so the guard applies app-wide.
  static bool _requestInFlight = false;

  static bool _tryAcquireSlot() {
    if (_requestInFlight) return false;
    _requestInFlight = true;
    return true;
  }

  static void _releaseSlot() {
    _requestInFlight = false;
  }

  // ------------------------------------------------------------------
  // Engine status / startup
  // ------------------------------------------------------------------

  /// Quick health check of the vision engine (no start attempt).
  Future<bool> visionReady() => _healthy(_visionBase);

  /// Quick health check of the text engine (no start attempt).
  Future<bool> textReady() => _healthy(_textBase);

  /// Health-check the vision engine; if it is down and the bundled
  /// engine is present next to the executable, start it and wait
  /// for it to load. Returns the final readiness. Never throws.
  Future<bool> ensureVisionStarted() => _ensureStarted(
        base: _visionBase,
        extraArgs: const ['-c', '8192'],
        modelFile: _visionModel,
        mmprojFile: _visionMmproj,
        waitFor: const Duration(seconds: 240),
      );

  /// Same as [ensureVisionStarted] for the text engine.
  Future<bool> ensureTextStarted() => _ensureStarted(
        base: _textBase,
        extraArgs: const ['-c', '4096'],
        modelFile: _textModel,
        mmprojFile: null,
        waitFor: const Duration(seconds: 180),
      );

  Future<bool> _healthy(String base) async {
    try {
      final r = await http
          .get(Uri.parse('$base/health'))
          .timeout(const Duration(seconds: 3));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _ensureStarted({
    required String base,
    required List<String> extraArgs,
    required String modelFile,
    required String? mmprojFile,
    required Duration waitFor,
  }) async {
    if (await _healthy(base)) return true;
    final started = await _tryStartBundledServer(
      base: base,
      extraArgs: extraArgs,
      modelFile: modelFile,
      mmprojFile: mmprojFile,
    );
    if (!started) return _healthy(base);
    final deadline = DateTime.now().add(waitFor);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (await _healthy(base)) return true;
    }
    return false;
  }

  /// Start the bundled llama-server for one engine. Returns false
  /// (honestly, without throwing) when the bundle is not present —
  /// e.g. a development build — or the process cannot be started.
  Future<bool> _tryStartBundledServer({
    required String base,
    required List<String> extraArgs,
    required String modelFile,
    required String? mmprojFile,
  }) async {
    try {
      if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        return false;
      }
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final engineDir = '$exeDir${Platform.pathSeparator}$_engineDirName';
      final serverName =
          Platform.isWindows ? 'llama-server.exe' : 'llama-server';
      final serverPath = '$engineDir${Platform.pathSeparator}$serverName';
      final modelPath =
          '$engineDir${Platform.pathSeparator}models${Platform.pathSeparator}$modelFile';
      if (!await File(serverPath).exists() ||
          !await File(modelPath).exists()) {
        return false;
      }
      final port = Uri.parse(base).port;
      final args = <String>[
        '-m', modelPath,
        if (mmprojFile != null) ...[
          '--mmproj',
          '$engineDir${Platform.pathSeparator}models${Platform.pathSeparator}$mmprojFile',
        ],
        '--host', '127.0.0.1',
        '--port', '$port',
        '-np', '1',
        ...extraArgs,
      ];
      await Process.start(serverPath, args,
          workingDirectory: engineDir, mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------------
  // Chart analysis (vision engine)
  // ------------------------------------------------------------------

  /// Analyse a chart image and return a structured verdict.
  ///
  /// Returns a NO TRADE verdict (never a fabricated call) when the
  /// local vision engine is unavailable, the request fails, or the
  /// model response cannot be parsed as a verdict.
  Future<TradeVerdict> analyseChart({
    required Uint8List imageBytes,
    required String symbol,
    required String timeframe,
    required List<String> ragPassages,
    String? livePriceContext,
    double riskPct = 1.0,
  }) async {
    if (!await ensureVisionStarted()) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'The local AI engine is not running, so no verdict '
            'was produced. ZoneSight analyses charts on this device '
            'only — the engine starts automatically with the app; if '
            'this persists, check Settings → AI Engine.',
      );
    }
    if (!_tryAcquireSlot()) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'An analysis is already running. Please wait a moment '
            'and try again.',
      );
    }
    final prompt = _buildPrompt(
      symbol: symbol,
      timeframe: timeframe,
      ragPassages: ragPassages,
      livePriceContext: livePriceContext,
      riskPct: riskPct,
    );
    try {
      final text = await _chat(
        base: _visionBase,
        content: [
          {'type': 'text', 'text': prompt},
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:image/png;base64,${base64Encode(imageBytes)}',
            },
          },
        ],
        maxTokens: 512,
        timeout: const Duration(minutes: 20),
      );
      if (text == null) {
        return TradeVerdict.noTrade(
          symbol: symbol,
          timeframe: timeframe,
          reason: 'The local AI engine returned no usable answer. '
              'No verdict produced.',
        );
      }
      return _parseVerdict(text,
          symbol: symbol, timeframe: timeframe, riskPct: riskPct);
    } catch (_) {
      // Safe error handling (SPEC-v4 §13 item 5): plain message
      // only, never exception text.
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'Analysis failed on the local AI engine. '
            'No verdict was produced.',
      );
    } finally {
      _releaseSlot();
    }
  }

  /// Analyse live price data (klines summary) without an image.
  /// Same JSON verdict contract as [analyseChart]; used by the
  /// Terminal screen and served by the text engine (ZoneSight's
  /// own LoRA model). Returns NO TRADE on any failure.
  Future<TradeVerdict> analyseFromPriceData({
    required String symbol,
    required String timeframe,
    required String priceSummary,
    required List<String> ragPassages,
    double riskPct = 1.0,
  }) async {
    if (!await ensureTextStarted()) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'The local AI engine is not running, so no verdict '
            'was produced. ZoneSight analyses on this device only — '
            'the engine starts automatically with the app; if this '
            'persists, check Settings → AI Engine.',
      );
    }
    if (!_tryAcquireSlot()) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'An analysis is already running. Please wait a moment '
            'and try again.',
      );
    }
    final rules = ragPassages.map((p) => '- $p').join('\n');
    final prompt = '''
You are ZoneSight AI, a trading analyst. Analyse $symbol on the $timeframe timeframe from the recent price data below.

Recent candles (open, high, low, close, volume):
$priceSummary

Course rules to apply:
$rules

Rules:
- Only call a trade when the setup is clear. If it is not clear, return NO TRADE.
- Risk per trade is $riskPct% of the account. Take profit must be at least twice the stop-loss distance (minimum R:R 1:2).
- Confidence is 0-100. Be honest: below 60 means NO TRADE.

Return ONLY this JSON object, no other text:
{"direction": "LONG" | "SHORT" | "NO_TRADE", "entry": number or null, "takeProfit": number or null, "stopLoss": number or null, "confidence": number 0-100, "reasons": ["short reason", "..."]}
''';
    try {
      final text = await _chat(
        base: _textBase,
        content: prompt,
        maxTokens: 512,
        timeout: const Duration(minutes: 10),
      );
      if (text == null) {
        return TradeVerdict.noTrade(
          symbol: symbol,
          timeframe: timeframe,
          reason: 'The local AI engine returned no usable answer. '
              'No verdict produced.',
        );
      }
      return _parseVerdict(text,
          symbol: symbol, timeframe: timeframe, riskPct: riskPct);
    } catch (_) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'Analysis failed on the local AI engine. '
            'No verdict was produced.',
      );
    } finally {
      _releaseSlot();
    }
  }

  // ------------------------------------------------------------------
  // Research brief (text engine)
  // ------------------------------------------------------------------

  /// Generate a Market Research Brief (SPEC-v4 §14) for one
  /// instrument: what's happening, trend read, course-grounded
  /// strategy options, risks & invalidation, and a one-line verdict.
  ///
  /// The brief is research only — it never calls a trade. The price
  /// context and trend data are assembled locally from the live
  /// feed by the caller; the local text engine only reasons over
  /// what it is given.
  ///
  /// [ragPassages] entries are labelled with their course concept
  /// ("[Concept] passage text") so each strategy idea can cite the
  /// course rule it comes from.
  ///
  /// News honesty: when [newsContext] is null the prompt forbids
  /// inventing news — the What's Happening section must state that
  /// live news could not be fetched.
  ///
  /// Returns an unavailable brief (never a fabricated one) when the
  /// engine is not running, the request fails, or the response
  /// cannot be parsed.
  Future<ResearchBrief> generateResearchBrief({
    required String instrument,
    required String? priceLine,
    required String priceSource,
    required String trendData,
    required List<String> ragPassages,
    String? newsContext,
  }) async {
    if (!await ensureTextStarted()) {
      return ResearchBrief.unavailable(
        instrument: instrument,
        reason: 'The local AI engine is not running, so no brief '
            'was produced. Briefs are generated on this device '
            'only — the engine starts automatically with the app; '
            'if this persists, check Settings → AI Engine.',
      );
    }
    if (!_tryAcquireSlot()) {
      return ResearchBrief.unavailable(
        instrument: instrument,
        reason: 'An analysis is already running. Please wait a moment '
            'and try again.',
      );
    }
    final rules = ragPassages.map((p) => '- $p').join('\n');
    final prompt = '''
You are ZoneSight AI, a trading research analyst. Write a Market Research Brief for $instrument using ONLY the data supplied below.

PRICE CONTEXT: ${priceLine ?? 'No live price is available for this instrument in the app.'} ($priceSource)

NEWS CONTEXT: ${newsContext ?? 'UNAVAILABLE — no live news was fetched for this instrument.'}

TREND DATA (live candles and locally computed levels; may state that no live data is available):
$trendData

Course rules you may ground strategy ideas in:
$rules

Rules:
- whatsHappening: summarise ONLY the news context supplied above. If the news context is UNAVAILABLE, this field must say plainly that live news could not be fetched for this instrument — do NOT invent headlines, events, dates or figures, and do not present remembered news as current.
- trendRead: base it ONLY on the trend data supplied. If the trend data says no live data is available, say a live trend read is not possible for this instrument instead of guessing.
- strategies: 2-3 ideas, each grounded in one of the course rules above. courseBasis must name the course concept from the rule you used. Do not invent course material.
- risks: the main risks and the conditions that would invalidate the current read.
- verdict: ONE line summarising the bias, ending with a hand-off to run Screenshot Analysis or Terminal analysis for a trade verdict.
- This brief is research only: NEVER call LONG or SHORT as a trade, and never give an entry, stop loss or take profit.

Return ONLY this JSON object, no other text:
{"whatsHappening": "string", "trendRead": "string", "strategies": [{"idea": "string", "courseBasis": "course concept name"}], "risks": ["string", "..."], "verdict": "one line"}
''';
    try {
      final text = await _chat(
        base: _textBase,
        content: prompt,
        maxTokens: 1024,
        timeout: const Duration(minutes: 10),
      );
      if (text == null) {
        return ResearchBrief.unavailable(
          instrument: instrument,
          reason: 'The local AI engine returned no usable answer. '
              'No brief produced.',
        );
      }
      return _parseBrief(
        text,
        instrument: instrument,
        priceLine: priceLine,
        priceSource: priceSource,
        newsAvailable: newsContext != null,
      );
    } catch (_) {
      // Safe error handling (SPEC-v4 §13 item 5): plain message
      // only, never exception text.
      return ResearchBrief.unavailable(
        instrument: instrument,
        reason: 'Brief failed on the local AI engine. '
            'No brief was produced.',
      );
    } finally {
      _releaseSlot();
    }
  }

  ResearchBrief _parseBrief(
    String text, {
    required String instrument,
    required String? priceLine,
    required String priceSource,
    required bool newsAvailable,
  }) {
    try {
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) throw const FormatException('no JSON');
      final data =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      return ResearchBrief.fromModelJson(
        data,
        instrument: instrument,
        priceLine: priceLine,
        priceSource: priceSource,
        newsAvailable: newsAvailable,
        generatedAt: DateTime.now(),
      );
    } catch (_) {
      return ResearchBrief.unavailable(
        instrument: instrument,
        reason: 'The model response could not be read as a brief. '
            'No brief was produced.',
      );
    }
  }

  // ------------------------------------------------------------------
  // Ask AI (text engine)
  // ------------------------------------------------------------------

  /// Ask a text question grounded in retrieved RAG passages,
  /// answered by ZoneSight's own local model. Returns null when
  /// the text engine is unavailable or the request fails (the
  /// caller then shows the retrieved passages directly).
  Future<String?> askGrounded({
    required String question,
    required List<String> ragPassages,
  }) async {
    if (!await ensureTextStarted()) return null;
    if (!_tryAcquireSlot()) return null;
    final context = ragPassages.map((p) => '- $p').join('\n');
    final prompt =
        'You are ZoneSight AI, a trading tutor. Answer the question using '
        'ONLY the course material below. If the material does not cover it, '
        'say so honestly instead of guessing.\n\nCourse material:\n$context\n\n'
        'Question: $question\n\nAnswer in English, concise, with the '
        'concepts named.';
    try {
      return await _chat(
        base: _textBase,
        content: prompt,
        maxTokens: 1024,
        timeout: const Duration(minutes: 10),
      );
    } catch (_) {
      return null;
    } finally {
      _releaseSlot();
    }
  }

  // ------------------------------------------------------------------
  // Transport + parsing (llama-server, OpenAI-style chat API)
  // ------------------------------------------------------------------

  /// One chat completion against a local engine. [content] is
  /// either a plain string (text-only) or a list of content parts
  /// (text + image_url) for the vision engine. Returns the message
  /// text, or null on a non-200 response or an unreadable body.
  Future<String?> _chat({
    required String base,
    required Object content,
    required int maxTokens,
    required Duration timeout,
  }) async {
    final response = await http
        .post(
          Uri.parse('$base/v1/chat/completions'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'messages': [
              {'role': 'user', 'content': content},
            ],
            'temperature': 0.2,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(timeout);
    if (response.statusCode != 200) return null;
    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final choices = data['choices'] as List<dynamic>;
      final message =
          (choices.first as Map<String, dynamic>)['message']
              as Map<String, dynamic>;
      final text = (message['content'] as String?)?.trim();
      return (text == null || text.isEmpty) ? null : text;
    } catch (_) {
      return null;
    }
  }

  String _buildPrompt({
    required String symbol,
    required String timeframe,
    required List<String> ragPassages,
    String? livePriceContext,
    required double riskPct,
  }) {
    final rules = ragPassages.map((p) => '- $p').join('\n');
    return '''
You are ZoneSight AI, a trading analyst. Analyse the attached chart screenshot for $symbol on the $timeframe timeframe.

Course rules to apply:
$rules

Live price context: ${livePriceContext ?? 'not available — use the chart only'}

Rules:
- Identify trend, market structure and key levels from the chart.
- Only call a trade when the setup is clear. If it is not clear, return NO TRADE.
- Risk per trade is $riskPct% of the account. Take profit must be at least twice the stop-loss distance (minimum R:R 1:2).
- Confidence is 0-100. Be honest: below 60 means NO TRADE.

Return ONLY this JSON object, no other text:
{"direction": "LONG" | "SHORT" | "NO_TRADE", "entry": number or null, "takeProfit": number or null, "stopLoss": number or null, "confidence": number 0-100, "reasons": ["short reason", "..."]}
''';
  }

  TradeVerdict _parseVerdict(
    String text, {
    required String symbol,
    required String timeframe,
    required double riskPct,
  }) {
    try {
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) throw const FormatException('no JSON');
      final data =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      final dirRaw = (data['direction'] as String? ?? 'NO_TRADE')
          .toUpperCase()
          .trim();
      final direction = dirRaw == 'LONG'
          ? Direction.long
          : dirRaw == 'SHORT'
              ? Direction.short
              : Direction.noTrade;
      final reasons = (data['reasons'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[];
      return TradeVerdict(
        direction: direction,
        symbol: symbol,
        timeframe: timeframe,
        entry: entryOrNull(data['entry']),
        takeProfit: entryOrNull(data['takeProfit']),
        stopLoss: entryOrNull(data['stopLoss']),
        riskPct: riskPct,
        confidence: (data['confidence'] as num?)?.toDouble() ?? 0,
        reasons: reasons.isEmpty
            ? ['No reasons returned by the model.']
            : reasons,
      );
    } catch (_) {
      return TradeVerdict.noTrade(
        symbol: symbol,
        timeframe: timeframe,
        reason: 'The model response could not be read as a verdict. '
            'No trade was called.',
      );
    }
  }

  static double? entryOrNull(Object? v) =>
      v is num ? v.toDouble() : null;
}
