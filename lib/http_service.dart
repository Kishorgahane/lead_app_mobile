import 'dart:io';
import 'package:http/io_client.dart';

class HttpService {
  static final HttpService _instance = HttpService._internal();
  late IOClient client;

  factory HttpService() {
    return _instance;
  }

  HttpService._internal() {
    final ioClient = HttpClient()
      ..badCertificateCallback = (X509Certificate cert, String host, int port) {
        // ⚠️ Debug only → trust all
        // return true;

        // ✅ Safer → trust only your backend domain
        return host == "lead.berarfinance.com";
      };

    client = IOClient(ioClient);
  }
}
