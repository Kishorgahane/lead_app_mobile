import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/screens/dashboard.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:convert';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'dart:io' show Platform, NetworkInterface, InternetAddressType;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sms_autofill/sms_autofill.dart';

class OtpScreen extends StatefulWidget {
  final String mobileNumber;
  final String? otp;
  final String requestId;
  final int userId;

  const OtpScreen({
    super.key,
    required this.mobileNumber,
    this.otp,
    required this.requestId,
    required this.userId,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> with CodeAutoFill {
  final List<FocusNode> _focusNodes = List.generate(6, (index) => FocusNode());
  final List<TextEditingController> _controllers = List.generate(
    6,
    (index) => TextEditingController(),
  );
  final client = HttpService().client;
  late Timer _timer;
  int _remainingSeconds = 120;
  bool _showResendText = false;
  String? _appSignature;
  bool _isVerifying = false;

  String get _formattedTime {
    final minutes = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  @override
  void initState() {
    super.initState();
    listenForCode();
    _persistInitialIds(widget.userId, widget.requestId);
    _fetchAppSignature();

    _storeMobileNumber(widget.mobileNumber);

    for (final node in _focusNodes) {
      node.addListener(() => setState(() {}));
    }

    _startTimer();
    _initSmsAutofill();

    if (widget.otp != null && widget.otp!.length == 6) {
      _applyFullCode(widget.otp!);
    }
  }

  Future<void> _fetchAppSignature() async {
    try {
      final sig = await SmsAutoFill().getAppSignature;
      setState(() {
        _appSignature = sig;
      });
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> _initSmsAutofill() async {
    try {
      listenForCode();
    } catch (e) {
      // ignore: empty_catches
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    cancel();
    for (final node in _focusNodes) {
      node.dispose();
    }
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void codeUpdated() {
    if (code != null && code!.length == 6) {
      _applyFullCode(code!);
    }
  }

  void _applyFullCode(String code) {
    for (int i = 0; i < 6; i++) {
      _controllers[i].text = code[i];
    }
    _focusNodes[5].requestFocus();
  }

  void _handleInput(String value, int index) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 6) {
      _applyFullCode(digits);
      return;
    }

    if (digits.length > 1) {
      int j = index;
      for (int i = 0; i < digits.length && j < 6; i++, j++) {
        _controllers[j].text = digits[i];
      }
      if (j <= 5) {
        _focusNodes[j].requestFocus();
      } else {
        _focusNodes[5].requestFocus();
      }
      return;
    }

    if (value.isNotEmpty && index < 5) {
      _focusNodes[index + 1].requestFocus();
    }
  }

  Future<void> _persistInitialIds(int userId, String requestId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('user_id', userId);
    await prefs.setString('request_id', requestId);
  }

  Future<void> _storeMobileNumber(String mobileNumber) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mobile_number', mobileNumber);
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        timer.cancel();
        setState(() {
          _showResendText = true;
        });
      }
    });
  }

  Map<String, dynamic>? decodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null; // not a JWT
      final payload = base64Url.normalize(parts[1]);
      final jsonStr = utf8.decode(base64Url.decode(payload));
      return json.decode(jsonStr) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _onOtpVerified() async {
    if (_isVerifying) return;
    _isVerifying = true;

    try {
      final otp = _controllers.map((c) => c.text).join();
      if (otp.length != 6) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Please enter the 6-digit OTP"),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final savedUserId = prefs.getInt('user_id');
      final savedRequestId = prefs.getString('request_id');

      if (savedUserId == null ||
          savedRequestId == null ||
          savedRequestId.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Session expired. Please request OTP again."),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }

      String ipAddress = "Unknown";
      if (!kIsWeb) {
        try {
          for (var interface in await NetworkInterface.list()) {
            for (var addr in interface.addresses) {
              if (addr.type == InternetAddressType.IPv4 &&
                  !addr.isLoopback &&
                  !addr.address.startsWith("127")) {
                ipAddress = addr.address;
                break;
              }
            }
          }
        } catch (_) {}
      }

      String userAgent = " ";
      DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      if (!kIsWeb) {
        if (Platform.isAndroid) {
          final androidInfo = await deviceInfo.androidInfo;
          userAgent =
              "Android ${androidInfo.version.release}; ${androidInfo.model}";
        } else if (Platform.isIOS) {
          final iosInfo = await deviceInfo.iosInfo;
          userAgent =
              "iOS ${iosInfo.systemVersion}; ${iosInfo.utsname.machine}";
        }
      } else {
        userAgent = "Web Browser";
      }

      final url = Uri.parse(ApiConstants.verifyOtp);
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'ip_address': ipAddress,
          'agent_browser': userAgent,
        },
        body: jsonEncode({
          'user_id': savedUserId,
          'request_id': savedRequestId,
          'otp_code': otp,
          'portal_id': 3,
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final accessToken = data["accessToken"];
        final refreshToken = data["refreshToken"];

        await prefs.setString('access_token', accessToken);
        await prefs.setString('refresh_token', refreshToken);

        final payload = decodeJwtPayload(accessToken);

        if (payload != null) {
          final fullName = payload['full_name'];
          final empCode = payload['employee_code'];
          if (fullName is String) await prefs.setString('full_name', fullName);
          if (empCode is String) {
            await prefs.setString('employee_code', empCode);
          }
        }

        await prefs.remove('request_id');
        for (final c in _controllers) {
          c.clear();
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("OTP Verified Successfully"),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const DashboardPage(enquiryId: 0)),
        );
      } else {
        final msg =
            _extractMsg(response.body) ?? "Invalid OTP. Please try again.";
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Something went wrong: $e"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) _isVerifying = false;
    }
  }

  String? _extractMsg(String body) {
    try {
      final m = jsonDecode(body);
      if (m is Map && m['message'] is String) return m['message'] as String;
    } catch (_) {}
    return null;
  }

  void _onResendOtp() async {
    final url = Uri.parse(ApiConstants.resendOtp);

    final prefs = await SharedPreferences.getInstance();
    final savedUserId = prefs.getInt('user_id');
    final savedRequestId = prefs.getString('request_id');

    if (savedUserId == null ||
        savedRequestId == null ||
        savedRequestId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Session expired. Please go back and request a fresh OTP.",
          ),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    if (_appSignature == null || _appSignature!.isEmpty) {
      await _fetchAppSignature();
    }
    if (_appSignature == null || _appSignature!.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "App signature not found. Please try again, or restart the app.",
          ),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    String ipAddress = "Unknown";
    if (!kIsWeb) {
      try {
        for (var interface in await NetworkInterface.list()) {
          for (var addr in interface.addresses) {
            if (addr.type == InternetAddressType.IPv4 &&
                !addr.isLoopback &&
                !addr.address.startsWith("127")) {
              ipAddress = addr.address;
              break;
            }
          }
        }
      } catch (_) {}
    }

    String userAgent = " ";
    final deviceInfo = DeviceInfoPlugin();
    if (!kIsWeb) {
      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        userAgent =
            "Android ${androidInfo.version.release}; ${androidInfo.model}";
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        userAgent = "iOS ${iosInfo.systemVersion}; ${iosInfo.utsname.machine}";
      }
    } else {
      userAgent = "Web Browser";
    }

    final payload = {
      'user_id': savedUserId,
      'request_id': savedRequestId,
      'mobile_number': widget.mobileNumber,
      'portal_id': 3,
      'app_signature': _appSignature,
    };

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'ip_address': ipAddress,
          'agent_browser': userAgent,
        },
        body: jsonEncode(payload),
      );

      Map<String, dynamic>? data;
      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {}

      if (!mounted) return;

      if (response.statusCode == 200) {
        final newRequestId = data?['request_id'] as String?;
        final newUserId = (data?['user'] as num?)?.toInt();
        if (newRequestId != null && newRequestId.isNotEmpty) {
          await prefs.setString('request_id', newRequestId);
        }
        if (newUserId != null) {
          await prefs.setInt('user_id', newUserId);
        }

        for (final c in _controllers) {
          c.clear();
        }
        if (_focusNodes.isNotEmpty) {
          _focusNodes.first.requestFocus();
        }
        try {
          await SmsAutoFill().unregisterListener();
        } catch (_) {}
        listenForCode();

        final otp = data?['otp_code'] as String?;
        if (otp != null && otp.length == 6) {
          _applyFullCode(otp);
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("OTP has been resent."),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );
        setState(() {
          _remainingSeconds = 120;
          _showResendText = false;
        });
        _startTimer();
      } else {
        final msg =
            _extractMsg(response.body) ??
            response.reasonPhrase ??
            "Unknown error";
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to resend OTP: $msg"),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Something went wrong: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF0097DA), Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/images/berar-circle-logo.png',
                      width: screenWidth * 0.3,
                      height: screenWidth * 0.3,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    "Enter OTP",
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 30),

                  AutofillGroup(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(6, (index) {
                        return Container(
                          width: screenWidth * 0.12,
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          child: TextField(
                            controller: _controllers[index],
                            focusNode: _focusNodes[index],
                            maxLength: 1,
                            keyboardType: TextInputType.number,
                            textInputAction: index == 5
                                ? TextInputAction.done
                                : TextInputAction.next,
                            enableInteractiveSelection: true,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            cursorColor: Colors.black,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 20,
                              color: Colors.black,
                            ),
                            decoration: InputDecoration(
                              counterText: '',
                              filled: true,
                              fillColor: Colors.white,
                              enabledBorder: OutlineInputBorder(
                                borderSide: BorderSide(
                                  color: _focusNodes[index].hasFocus
                                      ? Colors.black
                                      : Colors.white,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderSide: const BorderSide(
                                  color: Colors.black,
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                            onChanged: (value) => _handleInput(value, index),
                            onSubmitted: (_) {},
                            onEditingComplete: () {},
                          ),
                        );
                      }),
                    ),
                  ),

                  const SizedBox(height: 20),
                  _showResendText
                      ? GestureDetector(
                          onTap: _onResendOtp,
                          child: const Text(
                            "Didn't receive OTP? Resend OTP",
                            style: TextStyle(color: Colors.white, fontSize: 16),
                          ),
                        )
                      : Text(
                          "Resend in $_formattedTime",
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: _onOtpVerified,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0097DA),
                      padding: EdgeInsets.symmetric(
                        vertical: screenHeight * 0.012,
                        horizontal: screenWidth * 0.20,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    child: const Text(
                      'Verify OTP',
                      style: TextStyle(fontSize: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
