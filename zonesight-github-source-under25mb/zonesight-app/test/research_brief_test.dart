import 'package:flutter_test/flutter_test.dart';
import 'package:zonesight_ai/models/research_brief.dart';

void main() {
  test('fromModelJson parses all brief sections', () {
    final brief = ResearchBrief.fromModelJson(
      {
        'whatsHappening': 'Live news could not be fetched.',
        'trendRead': 'Uptrend, holding above the swing low.',
        'strategies': [
          {
            'idea': 'Wait for a pullback to the order block.',
            'courseBasis': 'Order Blocks',
          },
          {
            'idea': 'Trade the range until it breaks.',
            'courseBasis': 'Liquidity',
          },
        ],
        'risks': ['A close below the swing low invalidates the read.'],
        'verdict': 'Bias up while the range holds — run an analysis.',
      },
      instrument: 'BTCUSDT',
      priceLine: 'Bitcoin Perp — 91234.50 (+2.34% 24h)',
      priceSource: 'Binance live feed',
      newsAvailable: false,
    );
    expect(brief.available, isTrue);
    expect(brief.instrument, 'BTCUSDT');
    expect(brief.priceLine, contains('91234.50'));
    expect(brief.newsAvailable, isFalse);
    expect(brief.strategies, hasLength(2));
    expect(brief.strategies.first.courseBasis, 'Order Blocks');
    expect(brief.risks, hasLength(1));
    expect(brief.verdict, contains('run an analysis'));
  });

  test('fromModelJson tolerates missing fields with safe defaults', () {
    final brief = ResearchBrief.fromModelJson(
      const {},
      instrument: 'XAUUSD',
      priceLine: null,
      priceSource: 'No live feed',
      newsAvailable: false,
    );
    expect(brief.available, isTrue);
    expect(brief.priceLine, isNull);
    expect(brief.whatsHappening, isEmpty);
    expect(brief.strategies, isEmpty);
    expect(brief.risks, isEmpty);
    expect(brief.verdict, isEmpty);
  });

  test('fromModelJson drops strategy entries without an idea', () {
    final brief = ResearchBrief.fromModelJson(
      {
        'strategies': [
          {'idea': '', 'courseBasis': 'Order Blocks'},
          {'idea': 'Valid idea.', 'courseBasis': 'Fair Value Gap'},
          'not a map',
        ],
      },
      instrument: 'ETHUSDT',
      priceLine: null,
      priceSource: '',
      newsAvailable: false,
    );
    expect(brief.strategies, hasLength(1));
    expect(brief.strategies.single.idea, 'Valid idea.');
  });

  test('unavailable brief carries the reason and no sections', () {
    final brief = ResearchBrief.unavailable(
      instrument: 'BTCUSDT',
      reason: 'Local AI engine is not running.',
    );
    expect(brief.available, isFalse);
    expect(brief.unavailableReason, 'Local AI engine is not running.');
    expect(brief.priceLine, isNull);
    expect(brief.strategies, isEmpty);
  });
}
