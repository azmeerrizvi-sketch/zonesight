/// A Market Research Brief (SPEC-v4 §14).
///
/// One structured research summary for a single instrument: price
/// snapshot, what's happening, trend read, course-grounded strategy
/// options, risks & invalidation, and a one-line verdict that hands
/// off to the analysis flow.
///
/// A brief is RESEARCH, never a trade call: it carries no entry,
/// stop loss or take profit, and it never calls LONG or SHORT. Trade
/// decisions stay with the screenshot/terminal analysis + risk core.
///
/// Honesty contract: any input that could not be fetched (live
/// price, live news, candle data) is labelled unavailable in the
/// brief itself — fields are empty/absent rather than invented.
class BriefStrategy {
  const BriefStrategy({
    required this.idea,
    required this.courseBasis,
  });

  /// The strategy idea, in plain language.
  final String idea;

  /// The course concept/rule this idea comes from, cited from the
  /// RAG corpus passages supplied to the model.
  final String courseBasis;

  factory BriefStrategy.fromJson(Map<String, dynamic> json) {
    return BriefStrategy(
      idea: json['idea'] as String? ?? '',
      courseBasis: json['courseBasis'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'idea': idea,
        'courseBasis': courseBasis,
      };
}

class ResearchBrief {
  const ResearchBrief({
    required this.instrument,
    required this.available,
    this.unavailableReason,
    this.priceLine,
    this.priceSource = '',
    this.newsAvailable = false,
    this.whatsHappening = '',
    this.trendRead = '',
    this.strategies = const [],
    this.risks = const [],
    this.verdict = '',
    this.generatedAt,
  });

  /// The instrument the user asked about, as typed (upper-cased).
  final String instrument;

  /// False when the brief could not be generated at all (no API
  /// key, request failed, unparseable response). In that case
  /// [unavailableReason] carries the plain user-facing message.
  final bool available;
  final String? unavailableReason;

  /// Formatted live price line, e.g. "BTCUSDT — 91234.50 (+2.34% 24h)".
  /// Null when the instrument has no live feed in the app — the UI
  /// then shows [priceSource] instead of a price. Never invented.
  final String? priceLine;

  /// Where the price comes from, stated honestly (e.g. "Binance
  /// live feed", or why no live price is shown).
  final String priceSource;

  /// Whether a live news context was actually supplied. When false,
  /// [whatsHappening] must say news could not be fetched — the
  /// model is instructed never to invent headlines or events.
  final bool newsAvailable;

  /// Section (b): recent news/events summary, or the plain
  /// statement that live news could not be fetched.
  final String whatsHappening;

  /// Section (c): trend direction + key support/resistance read
  /// from live candle data, or a statement that no live read is
  /// possible for this instrument.
  final String trendRead;

  /// Section (d): 2–3 course-grounded strategy options.
  final List<BriefStrategy> strategies;

  /// Section (e): risks and invalidation conditions.
  final List<String> risks;

  /// Section (f): one-line summary that hands off to the analysis
  /// flow. Never a trade call.
  final String verdict;

  final DateTime? generatedAt;

  /// A brief that could not be generated. Mirrors
  /// TradeVerdict.noTrade: the user always gets a plain reason,
  /// never a half-fabricated brief.
  factory ResearchBrief.unavailable({
    required String instrument,
    required String reason,
  }) {
    return ResearchBrief(
      instrument: instrument,
      available: false,
      unavailableReason: reason,
    );
  }

  /// Build a brief from the model's JSON sections plus the locally
  /// assembled context (price line/source, news availability) that
  /// the model never supplies itself.
  factory ResearchBrief.fromModelJson(
    Map<String, dynamic> json, {
    required String instrument,
    required String? priceLine,
    required String priceSource,
    required bool newsAvailable,
    DateTime? generatedAt,
  }) {
    final rawStrategies = json['strategies'] as List<dynamic>? ?? const [];
    return ResearchBrief(
      instrument: instrument,
      available: true,
      priceLine: priceLine,
      priceSource: priceSource,
      newsAvailable: newsAvailable,
      whatsHappening: json['whatsHappening'] as String? ?? '',
      trendRead: json['trendRead'] as String? ?? '',
      strategies: rawStrategies
          .whereType<Map<String, dynamic>>()
          .map(BriefStrategy.fromJson)
          .where((s) => s.idea.isNotEmpty)
          .toList(),
      risks: (json['risks'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((r) => r.isNotEmpty)
              .toList() ??
          const [],
      verdict: json['verdict'] as String? ?? '',
      generatedAt: generatedAt,
    );
  }
}
