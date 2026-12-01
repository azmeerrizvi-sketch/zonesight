import 'dart:convert';

import 'package:http/http.dart' as http;

/// Live market data from the Binance public REST API (no key needed).
///
/// Real prices only: BTCUSDT, ETHUSDT and PAXGUSDT (labelled
/// "PAXG (tokenised gold)" — never XAUUSD). Any other symbol is
/// reported as feed-pending with no price at all. On any error the
/// caller gets an honest error state — never a cached or invented price.
class Candle {
  const Candle({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
    required this.openTime,
  });

  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;
  final DateTime openTime;
}

class TickerQuote {
  const TickerQuote({
    required this.symbol,
    required this.price,
    required this.changePct24h,
    this.highPrice,
    this.lowPrice,
    this.volume,
  });

  final String symbol;
  final double price;
  final double changePct24h;

  /// 24h high / low / base volume from the same Binance 24hr ticker
  /// response (null when the payload lacks them).
  final double? highPrice;
  final double? lowPrice;
  final double? volume;
}

enum FeedStatus { ok, loading, error, pending }

class MarketDataService {
  static const String _base = 'https://api.binance.com';

  /// Symbols with a live Binance feed.
  static const List<String> liveSymbols = [
    'BTCUSDT',
    'ETHUSDT',
    'PAXGUSDT',
  ];

  /// Human label for a symbol. PAXG is tokenised gold, not XAUUSD.
  static String labelFor(String symbol) {
    switch (symbol) {
      case 'BTCUSDT':
        return 'Bitcoin Perp';
      case 'ETHUSDT':
        return 'Ethereum Perp';
      case 'PAXGUSDT':
        return 'PAXG (tokenised gold)';
      default:
        return symbol;
    }
  }

  static const List<String> pendingFeedSymbols = [
    'XAUUSD',
    'EURUSD',
    'GBPUSD',
  ];

  final http.Client _client;

  MarketDataService({http.Client? client}) : _client = client ?? http.Client();

  Future<TickerQuote> ticker(String symbol) async {
    final uri = Uri.parse('$_base/api/v3/ticker/24hr?symbol=$symbol');
    final res = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Binance ticker failed (${res.statusCode})');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return TickerQuote(
      symbol: symbol,
      price: double.parse(data['lastPrice'] as String),
      changePct24h: double.parse(data['priceChangePercent'] as String),
      highPrice: double.tryParse(data['highPrice'] as String? ?? ''),
      lowPrice: double.tryParse(data['lowPrice'] as String? ?? ''),
      volume: double.tryParse(data['volume'] as String? ?? ''),
    );
  }

  Future<List<TickerQuote>> tickers(List<String> symbols) async {
    final out = <TickerQuote>[];
    for (final s in symbols) {
      out.add(await ticker(s));
    }
    return out;
  }

  Future<List<Candle>> klines({
    required String symbol,
    required String interval,
    int limit = 60,
  }) async {
    final uri = Uri.parse(
        '$_base/api/v3/klines?symbol=$symbol&interval=$interval&limit=$limit');
    final res = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Binance klines failed (${res.statusCode})');
    }
    final data = jsonDecode(res.body) as List<dynamic>;
    return data.map((row) {
      final r = row as List<dynamic>;
      return Candle(
        open: double.parse(r[1] as String),
        high: double.parse(r[2] as String),
        low: double.parse(r[3] as String),
        close: double.parse(r[4] as String),
        volume: double.parse(r[5] as String),
        openTime: DateTime.fromMillisecondsSinceEpoch(r[0] as int),
      );
    }).toList();
  }
}
