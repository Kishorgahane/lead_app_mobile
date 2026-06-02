import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:http/http.dart' as http;

enum NetQuality { online, weak, offline }

class NetworkMonitor {
  NetworkMonitor._();
  static final NetworkMonitor I = NetworkMonitor._();

  final _controller = StreamController<NetQuality>.broadcast();
  Stream<NetQuality> get stream => _controller.stream;

  Timer? _timer;
  bool _started = false;

  final Duration pingInterval = const Duration(seconds: 6);
  final Duration weakLatency = const Duration(milliseconds: 500);
  final Duration timeout = const Duration(seconds: 3);

  StreamSubscription<List<ConnectivityResult>>? _connSub;

  Future<void> start() async {
    if (_started) return;
    _started = true;

    _connSub = Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) async {
      if (results.contains(ConnectivityResult.none)) {
        _controller.add(NetQuality.offline);
      } else {
        await _checkOnce();
      }
    });

    _timer = Timer.periodic(pingInterval, (_) => _checkOnce());
    await _checkOnce();
  }

  Future<void> stop() async {
    await _connSub?.cancel();
    _timer?.cancel();
    _started = false;
  }

  Future<void> _checkOnce() async {
    final List<ConnectivityResult> results = await Connectivity()
        .checkConnectivity();
    if (results.contains(ConnectivityResult.none)) {
      _controller.add(NetQuality.offline);
      return;
    }

    final bool hasInternet = await InternetConnection().hasInternetAccess;
    if (!hasInternet) {
      _controller.add(NetQuality.offline);
      return;
    }

    try {
      final sw = Stopwatch()..start();
      final resp = await http
          .head(Uri.parse('https://www.google.com/generate_204'))
          .timeout(timeout);
      sw.stop();

      if (resp.statusCode == 204 || resp.statusCode == 200) {
        _controller.add(
          sw.elapsed > weakLatency ? NetQuality.weak : NetQuality.online,
        );
      } else {
        _controller.add(NetQuality.weak);
      }
    } catch (_) {
      _controller.add(NetQuality.offline);
    }
  }
}
