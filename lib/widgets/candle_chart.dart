import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/market_data.dart';
import '../theme.dart';

enum ChartType { candles, line, area }

/// TradingView-style candlestick chart drawn with a CustomPainter:
/// candles + volume bars, price scale (right), time scale (bottom),
/// crosshair with OHLC legend, optional line/area rendering and a
/// simple RSI strip underneath.
class CandleChart extends StatefulWidget {
  const CandleChart({
    super.key,
    required this.candles,
    this.type = ChartType.candles,
    this.entry,
    this.takeProfit,
    this.stopLoss,
    this.symbol = '',
  });

  final List<Candle> candles;
  final ChartType type;
  final double? entry;
  final double? takeProfit;
  final double? stopLoss;
  final String symbol;

  @override
  State<CandleChart> createState() => _CandleChartState();
}

class _CandleChartState extends State<CandleChart> {
  Offset? _hover;

  @override
  Widget build(BuildContext context) {
    if (widget.candles.isEmpty) {
      return const Center(
        child: Text('No chart data — feed not connected',
            style: TextStyle(color: ZsColors.muted)),
      );
    }
    final last = widget.candles.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            'O: ${last.open.toStringAsFixed(2)}   '
            'H: ${last.high.toStringAsFixed(2)}   '
            'L: ${last.low.toStringAsFixed(2)}   '
            'C: ${last.close.toStringAsFixed(2)}   '
            'Vol: ${_fmtVol(last.volume)}',
            style: const TextStyle(color: ZsColors.muted, fontSize: 12),
          ),
        ),
        Expanded(
          flex: 4,
          child: MouseRegion(
            onHover: (e) => setState(() => _hover = e.localPosition),
            onExit: (_) => setState(() => _hover = null),
            child: CustomPaint(
              painter: _CandlePainter(
                candles: widget.candles,
                type: widget.type,
                hover: _hover,
                entry: widget.entry,
                takeProfit: widget.takeProfit,
                stopLoss: widget.stopLoss,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 56,
          child: CustomPaint(
            painter: _RsiPainter(candles: widget.candles),
          ),
        ),
      ],
    );
  }

  String _fmtVol(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return v.toStringAsFixed(0);
  }
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({
    required this.candles,
    required this.type,
    this.hover,
    this.entry,
    this.takeProfit,
    this.stopLoss,
  });

  final List<Candle> candles;
  final ChartType type;
  final Offset? hover;
  final double? entry;
  final double? takeProfit;
  final double? stopLoss;

  static const double _priceScaleWidth = 64;
  static const double _timeScaleHeight = 20;

  @override
  void paint(Canvas canvas, Size size) {
    final chartW = size.width - _priceScaleWidth;
    final chartH = size.height - _timeScaleHeight;
    var minPrice = candles.first.low;
    var maxPrice = candles.first.high;
    var maxVol = 0.0;
    for (final c in candles) {
      minPrice = math.min(minPrice, c.low);
      maxPrice = math.max(maxPrice, c.high);
      maxVol = math.max(maxVol, c.volume);
    }
    final pad = (maxPrice - minPrice) * 0.05 + 1e-9;
    minPrice -= pad;
    maxPrice += pad;

    double yFor(double price) =>
        chartH * (1 - (price - minPrice) / (maxPrice - minPrice));
    final stepX = chartW / candles.length;
    final bodyW = math.max(2.0, stepX * 0.6);

    final gridPaint = Paint()
      ..color = ZsColors.border.withOpacity(0.5)
      ..strokeWidth = 1;
    const textStyle = TextStyle(color: ZsColors.muted, fontSize: 11);
    // Horizontal grid lines + price labels.
    for (var i = 0; i <= 4; i++) {
      final price = minPrice + (maxPrice - minPrice) * i / 4;
      final y = yFor(price);
      canvas.drawLine(Offset(0, y), Offset(chartW, y), gridPaint);
      final tp = TextPainter(
          text: TextSpan(text: price.toStringAsFixed(2), style: textStyle),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(chartW + 6, y - 6));
    }
    // Volume bars (bottom 18% of the chart area).
    final volH = chartH * 0.18;
    for (var i = 0; i < candles.length; i++) {
      final c = candles[i];
      final x = i * stepX + stepX / 2;
      final h = maxVol > 0 ? (c.volume / maxVol) * volH : 0.0;
      canvas.drawRect(
        Rect.fromLTWH(x - bodyW / 2, chartH - h, bodyW, h),
        Paint()
          ..color = (c.close >= c.open ? ZsColors.green : ZsColors.red)
              .withOpacity(0.45),
      );
    }
    // Price series.
    if (type == ChartType.candles) {
      for (var i = 0; i < candles.length; i++) {
        final c = candles[i];
        final x = i * stepX + stepX / 2;
        final up = c.close >= c.open;
        final color = up ? ZsColors.green : ZsColors.red;
        final paint = Paint()..color = color;
        canvas.drawLine(
            Offset(x, yFor(c.high)), Offset(x, yFor(c.low)), paint);
        canvas.drawRect(
          Rect.fromLTRB(x - bodyW / 2, yFor(math.max(c.open, c.close)),
              x + bodyW / 2, yFor(math.min(c.open, c.close))),
          paint,
        );
      }
    } else {
      final points = <Offset>[];
      for (var i = 0; i < candles.length; i++) {
        points.add(Offset(i * stepX + stepX / 2, yFor(candles[i].close)));
      }
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      if (type == ChartType.area) {
        final fill = Path.from(path)
          ..lineTo(points.last.dx, chartH)
          ..lineTo(points.first.dx, chartH)
          ..close();
        canvas.drawPath(
            fill,
            Paint()
              ..color = ZsColors.gold.withOpacity(0.12)
              ..style = PaintingStyle.fill);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = ZsColors.gold
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke);
    }
    // Time labels.
    for (var i = 0; i < candles.length; i += 10) {
      final c = candles[i];
      final label =
          '${c.openTime.hour.toString().padLeft(2, '0')}:${c.openTime.minute.toString().padLeft(2, '0')}';
      final tp = TextPainter(
          text: TextSpan(text: label, style: textStyle),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, Offset(i * stepX, chartH + 4));
    }
    // AI levels: entry / take profit / stop loss.
    _drawLevel(canvas, chartW, yFor, entry, ZsColors.cyan, 'ENTRY');
    _drawLevel(canvas, chartW, yFor, takeProfit, ZsColors.green, 'TP');
    _drawLevel(canvas, chartW, yFor, stopLoss, ZsColors.red, 'SL');
    // Crosshair.
    if (hover != null && hover!.dx < chartW && hover!.dy < chartH) {
      final cross = Paint()
        ..color = ZsColors.muted.withOpacity(0.6)
        ..strokeWidth = 1;
      canvas.drawLine(
          Offset(hover!.dx, 0), Offset(hover!.dx, chartH), cross);
      canvas.drawLine(
          Offset(0, hover!.dy), Offset(chartW, hover!.dy), cross);
      final idx = (hover!.dx / stepX).floor().clamp(0, candles.length - 1);
      final c = candles[idx];
      final price =
          maxPrice - (hover!.dy / chartH) * (maxPrice - minPrice);
      final tag = TextPainter(
          text: TextSpan(
              text: price.toStringAsFixed(2),
              style: const TextStyle(
                  color: Colors.black,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      canvas.drawRect(
          Rect.fromLTWH(chartW, hover!.dy - 9, _priceScaleWidth, 18),
          Paint()..color = ZsColors.gold);
      tag.paint(canvas, Offset(chartW + 6, hover!.dy - 7));
      final ohlc = TextPainter(
          text: TextSpan(
              text:
                  'O ${c.open.toStringAsFixed(2)}  H ${c.high.toStringAsFixed(2)}  L ${c.low.toStringAsFixed(2)}  C ${c.close.toStringAsFixed(2)}',
              style: const TextStyle(color: ZsColors.text, fontSize: 11)),
          textDirection: TextDirection.ltr)
        ..layout();
      ohlc.paint(canvas, const Offset(4, 2));
    }
  }

  void _drawLevel(Canvas canvas, double chartW, double Function(double) yFor,
      double? price, Color color, String label) {
    if (price == null) return;
    final y = yFor(price);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    // Dashed line.
    var x = 0.0;
    while (x < chartW) {
      canvas.drawLine(Offset(x, y), Offset(x + 6, y), paint);
      x += 10;
    }
    final tp = TextPainter(
        text: TextSpan(
            text: label,
            style: const TextStyle(
                color: Colors.black,
                fontSize: 10,
                fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr)
      ..layout();
    canvas.drawRect(
        Rect.fromLTWH(chartW - 34, y - 8, 34, 16), Paint()..color = color);
    tp.paint(canvas, Offset(chartW - 30, y - 7));
  }

  @override
  bool shouldRepaint(covariant _CandlePainter old) =>
      old.candles != candles ||
      old.type != type ||
      old.hover != hover ||
      old.entry != entry ||
      old.takeProfit != takeProfit ||
      old.stopLoss != stopLoss;
}

/// Simple RSI (14) strip under the chart.
class _RsiPainter extends CustomPainter {
  _RsiPainter({required this.candles});
  final List<Candle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    final rsi = _computeRsi(candles, 14);
    if (rsi.isEmpty) return;
    final gridPaint = Paint()
      ..color = ZsColors.border.withOpacity(0.5)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height * 0.3),
        Offset(size.width, size.height * 0.3), gridPaint);
    canvas.drawLine(Offset(0, size.height * 0.7),
        Offset(size.width, size.height * 0.7), gridPaint);
    const labelStyle = TextStyle(color: ZsColors.muted, fontSize: 11);
    final tp = TextPainter(
        text: const TextSpan(text: 'RSI (14)', style: labelStyle),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(canvas, const Offset(2, 2));
    final last = rsi.last;
    final valueStyle = TextStyle(
        color: last > 70
            ? ZsColors.red
            : last < 30
                ? ZsColors.green
                : ZsColors.text,
        fontSize: 12,
        fontWeight: FontWeight.w700);
    final vp = TextPainter(
        text: TextSpan(text: last.toStringAsFixed(1), style: valueStyle),
        textDirection: TextDirection.ltr)
      ..layout();
    vp.paint(canvas, const Offset(64, 2));
    final path = Path();
    final stepX = size.width / rsi.length;
    for (var i = 0; i < rsi.length; i++) {
      final x = i * stepX;
      final y = size.height * (1 - rsi[i] / 100);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = ZsColors.gold
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke);
  }

  List<double> _computeRsi(List<Candle> candles, int period) {
    if (candles.length <= period) return const [];
    final closes = candles.map((c) => c.close).toList();
    final out = <double>[];
    var gain = 0.0;
    var loss = 0.0;
    for (var i = 1; i <= period; i++) {
      final d = closes[i] - closes[i - 1];
      if (d > 0) {
        gain += d;
      } else {
        loss += -d;
      }
    }
    var avgGain = gain / period;
    var avgLoss = loss / period;
    out.add(avgLoss == 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss));
    for (var i = period + 1; i < closes.length; i++) {
      final d = closes[i] - closes[i - 1];
      final g = d > 0 ? d : 0.0;
      final l = d < 0 ? -d : 0.0;
      avgGain = (avgGain * (period - 1) + g) / period;
      avgLoss = (avgLoss * (period - 1) + l) / period;
      out.add(avgLoss == 0 ? 100 : 100 - 100 / (1 + avgGain / avgLoss));
    }
    return out;
  }

  @override
  bool shouldRepaint(covariant _RsiPainter old) => old.candles != candles;
}
