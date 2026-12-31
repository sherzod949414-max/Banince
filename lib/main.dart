import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

final FlutterLocalNotificationsPlugin notificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const AndroidInitializationSettings androidInit =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initSettings =
      InitializationSettings(android: androidInit);
  await notificationsPlugin.initialize(initSettings);
  await notificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();

  runApp(const BinanceAllInOneApp());
}

class BinanceAllInOneApp extends StatelessWidget {
  const BinanceAllInOneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Binance AI Radar Pro',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0B0E11),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF0B90B),
          surface: Color(0xFF181A20),
        ),
      ),
      home: const MainTerminalScreen(),
    );
  }
}

class CoinAnalysis {
  final String symbol;
  final double price;
  final String signal;
  final Color color;
  final double rsi;
  final double stopLoss;
  final double takeProfit1;
  final double takeProfit2;
  final bool isStrong;

  CoinAnalysis({
    required this.symbol,
    required this.price,
    required this.signal,
    required this.color,
    required this.rsi,
    required this.stopLoss,
    required this.takeProfit1,
    required this.takeProfit2,
    required this.isStrong,
  });
}

class MainTerminalScreen extends StatefulWidget {
  const MainTerminalScreen({super.key});

  @override
  State<MainTerminalScreen> createState() => _MainTerminalScreenState();
}

class _MainTerminalScreenState extends State<MainTerminalScreen> {
  final List<String> pairs = [
    'BTCUSDT',
    'ETHUSDT',
    'SOLUSDT',
    'BNBUSDT',
    'XRPUSDT',
    'TONUSDT',
    'DOGEUSDT',
    'PEPEUSDT',
  ];
  final List<String> timeframes = ['1m', '5m', '15m', '1h', '4h'];

  String selectedTimeframe = '5m';
  String focusedPair = 'BTCUSDT';
  bool notificationsEnabled = true;
  bool isLoading = true;
  String errorMessage = '';

  Map<String, CoinAnalysis> marketData = {};
  final Map<String, String> _lastNotifiedSignal = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    scanAllMarkets();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => scanAllMarkets());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _sendNotification(String title, String body) async {
    if (!notificationsEnabled) return;
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'binance_signals_channel',
      'Binance Live Signals',
      channelDescription: 'Bozor BUY/SELL signallari',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);
    await notificationsPlugin.show(
      DateTime.now().millisecond,
      title,
      body,
      details,
    );
  }

  Future<void> scanAllMarkets() async {
    try {
      final futures = pairs.map((pair) => _fetchPairAnalysis(pair));
      final results = await Future.wait(futures);

      final Map<String, CoinAnalysis> updated = {};
      for (final item in results) {
        if (item != null) {
          updated[item.symbol] = item;

          final prevSig = _lastNotifiedSignal[item.symbol];
          if (prevSig != null &&
              prevSig != item.signal &&
              item.signal != 'NEYTRAL') {
            _sendNotification(
              '${item.symbol} ($selectedTimeframe): ${item.signal}',
              'Narx: \$${_formatPrice(item.price)} | TP: \$${_formatPrice(item.takeProfit1)} | SL: \$${_formatPrice(item.stopLoss)}',
            );
          }
          _lastNotifiedSignal[item.symbol] = item.signal;
        }
      }

      if (!mounted) return;
      setState(() {
        if (updated.isNotEmpty) {
          marketData = updated;
          errorMessage = '';
        } else {
          errorMessage = 'Ma\'lumot yuklanmadi. Internetni tekshiring.';
        }
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'Tarmoq xatosi yuz berdi.';
        isLoading = false;
      });
    }
  }

  Future<CoinAnalysis?> _fetchPairAnalysis(String symbol) async {
    try {
      final uri = Uri.parse(
        'https://binance.com',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;

      final List<dynamic> raw = json.decode(res.body);
      final List<double> highs =
          raw.map((e) => double.parse(e[2].toString())).toList();
      final List<double> lows =
          raw.map((e) => double.parse(e[3].toString())).toList();
      final List<double> closes =
          raw.map((e) => double.parse(e[4].toString())).toList();

      final double lastPrice = closes.last;
      final double rsi = _calcRSI(closes, 14);
      final double ema9 = _calcEMA(closes, 9);
      final double ema21 = _calcEMA(closes, 21);
      final double macd = _calcEMA(closes, 12) - _calcEMA(closes, 26);
      final double atr = _calcATR(highs, lows, closes, 14);

      int buyScore = 0;
      int sellScore = 0;

      if (ema9 > ema21) {
        buyScore += 2;
      } else {
        sellScore += 2;
      }

      if (lastPrice > ema9) {
        buyScore += 1;
      } else {
        sellScore += 1;
      }

      if (rsi < 35) {
        buyScore += 2;
      } else if (rsi > 65) {
        sellScore += 2;
      } else if (rsi >= 50) {
        buyScore += 1;
      } else {
        sellScore += 1;
      }

      if (macd > 0) {
        buyScore += 1;
      } else {
        sellScore += 1;
      }

      String sig = 'NEYTRAL';
      Color col = const Color(0xFFF0B90B);
      bool strong = false;
      double sl = lastPrice - (atr * 1.5);
      double tp1 = lastPrice + (atr * 2.0);
      double tp2 = lastPrice + (atr * 3.5);

      if (buyScore >= 5) {
        sig = 'KUCHLI BUY';
        col = const Color(0xFF0ECB81);
        strong = true;
      } else if (buyScore > sellScore) {
        sig = 'BUY';
        col = const Color(0xFF0ECB81);
      } else if (sellScore >= 5) {
        sig = 'KUCHLI SELL';
        col = const Color(0xFFF6465D);
        strong = true;
        sl = lastPrice + (atr * 1.5);
        tp1 = lastPrice - (atr * 2.0);
        tp2 = lastPrice - (atr * 3.5);
      } else if (sellScore > buyScore) {
        sig = 'SELL';
        col = const Color(0xFFF6465D);
        sl = lastPrice + (atr * 1.5);
        tp1 = lastPrice - (atr * 2.0);
        tp2 = lastPrice - (atr * 3.5);
      }

      return CoinAnalysis(
        symbol: symbol,
        price: lastPrice,
        signal: sig,
        color: col,
        rsi: rsi,
        stopLoss: max(0, sl),
        takeProfit1: max(0, tp1),
        takeProfit2: max(0, tp2),
        isStrong: strong,
      );
    } catch (_) {
      return null;
    }
  }

  double _calcRSI(List<double> prices, int period) {
    if (prices.length <= period) return 50.0;
    double gain = 0.0;
    double loss = 0.0;
    for (int i = prices.length - period; i < prices.length; i++) {
      final diff = prices[i] - prices[i - 1];
      if (diff >= 0) {
        gain += diff;
      } else {
        loss -= diff;
      }
    }
    if (loss == 0) return 100.0;
    final rs = (gain / period) / (loss / period);
    return 100.0 - (100.0 / (1.0 + rs));
  }

  double _calcEMA(List<double> prices, int period) {
    if (prices.isEmpty) return 0.0;
    final mult = 2.0 / (period + 1);
    double ema = prices.first;
    for (int i = 1; i < prices.length; i++) {
      ema = (prices[i] - ema) * mult + ema;
    }
    return ema;
  }

  double _calcATR(
      List<double> highs, List<double> lows, List<double> closes, int period) {
    if (closes.length <= period) return closes.last * 0.005;
    double trSum = 0.0;
    for (int i = closes.length - period; i < closes.length; i++) {
      final hl = highs[i] - lows[i];
      final hc = (highs[i] - closes[i - 1]).abs();
      final lc = (lows[i] - closes[i - 1]).abs();
      trSum += max(hl, max(hc, lc));
    }
    return trSum / period;
  }

  String _formatPrice(double p) {
    if (p < 0.001) return p.toStringAsFixed(8);
    if (p < 1) return p.toStringAsFixed(5);
    if (p < 10) return p.toStringAsFixed(4);
    return p.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final activeCoin = marketData[focusedPair];

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF181A20),
          title: const Text(
            'BINANCE PRO TERMINAL',
            style: TextStyle(
              color: Color(0xFFF0B90B),
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Bildirishnomalar',
              icon: Icon(
                notificationsEnabled
                    ? Icons.notifications_active
                    : Icons.notifications_off,
                color: notificationsEnabled
                    ? const Color(0xFF0ECB81)
                    : Colors.grey,
              ),
              onPressed: () {
