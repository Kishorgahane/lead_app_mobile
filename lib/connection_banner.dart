import 'dart:async';
import 'package:flutter/material.dart';
import 'network_monitor.dart';

class ConnectionStatusBanner extends StatefulWidget {
  final Widget child;
  const ConnectionStatusBanner({super.key, required this.child});

  @override
  State<ConnectionStatusBanner> createState() => _ConnectionStatusBannerState();
}

class _ConnectionStatusBannerState extends State<ConnectionStatusBanner> {
  NetQuality _status = NetQuality.online;
  StreamSubscription<NetQuality>? _sub;

  @override
  void initState() {
    super.initState();
    NetworkMonitor.I.start();
    _sub = NetworkMonitor.I.stream.listen((s) {
      if (!mounted) return;
      setState(() => _status = s);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool get _show => _status == NetQuality.offline || _status == NetQuality.weak;

  Color _bg() {
    switch (_status) {
      case NetQuality.offline:
        return Colors.red;
      case NetQuality.weak:
        return Colors.orange;
      case NetQuality.online:
        return Colors.transparent;
    }
  }

  IconData _icon() {
    switch (_status) {
      case NetQuality.offline:
        return Icons.wifi_off;
      case NetQuality.weak:
        return Icons.network_check;
      case NetQuality.online:
        return Icons.check;
    }
  }

  String _msg() {
    switch (_status) {
      case NetQuality.offline:
        return "No Internet connection";
      case NetQuality.weak:
        return "Network is weak (slow/unstable)";
      case NetQuality.online:
        return "";
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return widget.child;

    return Stack(
      children: [
        widget.child,
        SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _bg(),
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(blurRadius: 6, spreadRadius: 1)],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_icon(), color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    _msg(),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
