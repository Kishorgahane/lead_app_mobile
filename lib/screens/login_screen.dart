import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'otp_screen.dart';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:sms_autofill/sms_autofill.dart' hide Orientation;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  LoginScreenState createState() => LoginScreenState();
}

class LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _mobileController = TextEditingController();
  final client = HttpService().client;

  Future<void> requestOtp(String mobile) async {
    final url = Uri.parse(ApiConstants.loginOtp);

    print("📱 Mobile Entered: $mobile");

    String ipAddress = "Unknown";
    String userAgent = "Unknown";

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
        print("🌐 IP Address: $ipAddress");
      } catch (e) {
        ipAddress = "Unavailable";
        print("❌ IP Fetch Error: $e");
      }
    }

    DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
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

    print("🖥 User Agent: $userAgent");

    String? appSignature = "";
    try {
      appSignature = await SmsAutoFill().getAppSignature;
      print("🔐 App Signature: $appSignature");
    } catch (e) {
      print("❌ App Signature Error: $e");
    }

    try {
      print("🚀 Sending API Request...");

      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'ip_address': ipAddress,
          'agent_browser': userAgent,
        },
        body: jsonEncode({
          'mobile_number': mobile,
          'portal_id': 3,
          'app_signature': appSignature,
        }),
      );

      print("📡 Response Status: ${response.statusCode}");
      print("📦 Response Body: ${response.body}");

      if (response.statusCode == 200) {
        if (!mounted) return;

        print("✅ OTP Sent Successfully");

        final responseData = jsonDecode(response.body);

        final userId = responseData['user'];
        final requestId = responseData['request_id'];

        print("👤 User ID: $userId");
        print("🆔 Request ID: $requestId");

        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('employee_id', userId);
        await prefs.setString('request_id', requestId);

        print("💾 Data Saved in SharedPreferences");

        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => OtpScreen(
              mobileNumber: mobile,
              requestId: requestId,
              userId: userId,
            ),
          ),
        );
      } else {
        if (!mounted) return;

        print("❌ API Failed: ${response.reasonPhrase}");

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Failed to send OTP: ${response.reasonPhrase}"),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      print("🔥 Exception Occurred: $e");

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Something went wrong: $e"),
          backgroundColor: Colors.red,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  // Future<void> requestOtp(String mobile) async {
  //   final url = Uri.parse(ApiConstants.loginOtp);

  //   String ipAddress = "Unknown";
  //   String userAgent = "Unknown";

  //   if (!kIsWeb) {
  //     try {
  //       for (var interface in await NetworkInterface.list()) {
  //         for (var addr in interface.addresses) {
  //           if (addr.type == InternetAddressType.IPv4 &&
  //               !addr.isLoopback &&
  //               !addr.address.startsWith("127")) {
  //             ipAddress = addr.address;
  //             break;
  //           }
  //         }
  //       }
  //     } catch (_) {
  //       ipAddress = "Unavailable";
  //     }
  //   }

  //   DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
  //   if (!kIsWeb) {
  //     if (Platform.isAndroid) {
  //       final androidInfo = await deviceInfo.androidInfo;
  //       userAgent =
  //           "Android ${androidInfo.version.release}; ${androidInfo.model}";
  //     } else if (Platform.isIOS) {
  //       final iosInfo = await deviceInfo.iosInfo;
  //       userAgent = "iOS ${iosInfo.systemVersion}; ${iosInfo.utsname.machine}";
  //     }
  //   } else {
  //     userAgent = "Web Browser";
  //   }

  //   String? appSignature = "";
  //   try {
  //     appSignature = await SmsAutoFill().getAppSignature;
  //     // ignore: empty_catches
  //   } catch (e) {}

  //   try {
  //     final response = await client.post(
  //       url,
  //       headers: {
  //         'Content-Type': 'application/json',
  //         'ip_address': ipAddress,
  //         'agent_browser': userAgent,
  //       },
  //       body: jsonEncode({
  //         'mobile_number': mobile,
  //         'portal_id': 3,
  //         'app_signature': appSignature,
  //       }),
  //     );

  //     if (response.statusCode == 200) {
  //       if (!mounted) return;

  //       ScaffoldMessenger.of(context).showSnackBar(
  //         const SnackBar(
  //           content: Text("OTP sent successfully"),
  //           backgroundColor: Color(0xFF0097DA),
  //           duration: Duration(seconds: 2),
  //         ),
  //       );

  //       final responseData = jsonDecode(response.body);

  //       final userId = responseData['user'];
  //       final requestId = responseData['request_id'];

  //       final prefs = await SharedPreferences.getInstance();
  //       await prefs.setInt('employee_id', userId);
  //       await prefs.setString('request_id', requestId);

  //       if (!mounted) return;
  //       Navigator.push(
  //         context,
  //         MaterialPageRoute(
  //           builder: (context) => OtpScreen(
  //             mobileNumber: mobile,
  //             requestId: requestId,
  //             userId: userId,
  //           ),
  //         ),
  //       );
  //     } else {
  //       if (!mounted) return;

  //       ScaffoldMessenger.of(context).showSnackBar(
  //         SnackBar(
  //           content: Text("Failed to send OTP: ${response.reasonPhrase}"),
  //           backgroundColor: Colors.red,
  //           duration: Duration(seconds: 2),
  //         ),
  //       );
  //     }
  //   } catch (e) {
  //     if (!mounted) return;

  //     ScaffoldMessenger.of(context).showSnackBar(
  //       SnackBar(
  //         content: Text("Something went wrong: $e"),
  //         backgroundColor: Colors.red,
  //         duration: Duration(seconds: 2),
  //       ),
  //     );
  //   }
  // }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.size.height;
    final width = media.size.width;
    final isLandscape = media.orientation == Orientation.landscape;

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
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: width * 0.08),
                child: Form(
                  key: _formKey,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isLandscape ? 400 : double.infinity,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClipOval(
                          child: Image.asset(
                            'assets/images/berar-circle-logo.png',
                            width: width * 0.3,
                            height: width * 0.3,
                            fit: BoxFit.contain,
                          ),
                        ),
                        SizedBox(height: height * 0.03),
                        Text(
                          "Login to Your Account",
                          style: TextStyle(
                            fontSize: width * 0.06,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        SizedBox(height: height * 0.03),
                        TextFormField(
                          controller: _mobileController,
                          style: const TextStyle(color: Colors.black),
                          cursorColor: Colors.black,
                          maxLength: 10,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          decoration: InputDecoration(
                            counterText: "",
                            prefixIcon: const Icon(
                              Icons.person,
                              color: Colors.black,
                            ),
                            labelText: "Mobile No.",
                            labelStyle: const TextStyle(color: Colors.black),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Colors.black54,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Colors.black),
                            ),
                            errorBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Colors.red),
                            ),
                            focusedErrorBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: Colors.red),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return "Mobile number is required";
                            }
                            if (value.length != 10) {
                              return "Enter a valid 10-digit mobile number";
                            }
                            return null;
                          },
                        ),
                        SizedBox(height: height * 0.025),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0097DA),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                vertical: height * 0.02,
                              ),
                            ),
                            onPressed: () {
                              if (_formKey.currentState!.validate()) {
                                final mobile = _mobileController.text.trim();
                                requestOtp(mobile);
                              }
                            },
                            child: Text(
                              "Get OTP",
                              style: TextStyle(
                                fontSize: width * 0.045,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: height * 0.02),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
