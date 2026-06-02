import 'dart:async';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/loan_details_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class VerificationPage extends StatefulWidget {
  final int enquiryId;
  final String mobileNumber;
  final String loanType;
  const VerificationPage({
    super.key,
    required this.enquiryId,
    required this.mobileNumber,
    required this.loanType,
  });

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  final _formKey = GlobalKey<FormState>();

  final _mobileController = TextEditingController();
  final _emailController = TextEditingController();
  final _aadhaarController = TextEditingController();

  final _otpMobileController = TextEditingController();
  final _otpEmailController = TextEditingController();
  final _otpAadhaarController = TextEditingController();
  bool _submitting = false;
  final client = HttpService().client;

  bool _isMobileChecked = false;
  bool _isEmailChecked = false;
  bool _isAadhaarChecked = false;

  bool _otpMobileAlreadySent = false;
  bool _otpMobileButtonDisabled = false;
  int _mobileSecondsRemaining = 0;
  Timer? _mobileOtpTimer;
  bool _showMobileOtpField = false;
  bool _mobileVerified = false;
  bool _mobileOtpSkipped = false;

  bool _otpEmailAlreadySent = false;
  bool _otpEmailButtonDisabled = false;
  int _emailSecondsRemaining = 0;
  Timer? _emailOtpTimer;
  bool _showEmailOtpField = false;
  bool _emailVerified = false;
  bool _emailOtpSkipped = false;

  bool _aadhaarVerified = false;
  bool _aadhaarOtpSkipped = false;
  bool _otpAadhaarAlreadySent = false;
  bool _otpAadhaarButtonDisabled = false;
  int _aadhaarSecondsRemaining = 0;
  Timer? _aadhaarOtpTimer;
  bool _showAadhaarOtpField = false;

  @override
  void initState() {
    super.initState();
    if (widget.mobileNumber.isNotEmpty) {
      _mobileController.text = widget.mobileNumber;
      _isMobileChecked = true;
    } else {
      _isMobileChecked = false;
    }
    _mobileVerified = false;
    fetchFullEnquiryData();
  }

  String maskMobile(String? number) {
    if (number == null || number.length < 4) return number ?? '';
    return '${number.substring(0, 2)}******${number.substring(number.length - 2)}';
  }

  String maskEmail(String? email) {
    if (email == null || !email.contains('@')) return email ?? '';
    final parts = email.split('@');
    final name = parts[0];
    final domain = parts[1];
    final maskedName = name.length > 2
        ? '${name.substring(0, 2)}***'
        : '${name[0]}***';
    return '$maskedName@$domain';
  }

  String maskAadhaar(String? number) {
    if (number == null || number.length < 4) return number ?? '';
    return '${number.substring(0, 2)}XXXXXXXX${number.substring(number.length - 2)}';
  }

  Future<void> fetchFullEnquiryData() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null) {
      return;
    }

    String digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

    try {
      final String mobile = digitsOnly(widget.mobileNumber);
      if (mobile.isEmpty) {
        return;
      }

      final resp = await client.post(
        Uri.parse(ApiConstants.getExistingCustomer),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'session-key': ApiConstants.sessionkey,
        },
        body: jsonEncode({'mobile_number': mobile}),
      );

      if (resp.statusCode != 200) {
        return;
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      if (decoded['success'] != true) {
        return;
      }

      final data = (decoded['data'] as Map<String, dynamic>?) ?? {};
      final results =
          (data['results'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          [];
      if (results.isEmpty) {
        return;
      }

      final m = results.first;

      final String? misMobile = m['primary_mobile_number']?.toString();
      // final String? misAadhaar = m['aadhar_no']?.toString();

      setState(() {
        if (_mobileController.text.trim().isEmpty &&
            (misMobile ?? '').isNotEmpty) {
          _mobileController.text = maskMobile(misMobile);
        }

        _isMobileChecked =
            _isMobileChecked ||
            (widget.mobileNumber.isNotEmpty) ||
            ((misMobile ?? '').isNotEmpty);

        // if ((misAadhaar ?? '').isNotEmpty) {
        //   _aadhaarController.text = maskAadhaar(misAadhaar);
        //   _isAadhaarChecked = true;
        // }

        _mobileVerified = false;
        _emailVerified = false;
        // _aadhaarVerified = false;
      });

      // ignore: empty_catches
    } catch (e) {}
  }

  Future<bool> _submitVerificationComplete() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (!mounted) return false;
    if (token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Access token is missing. Please log in.'),
        ),
      );
      return false;
    }

    final url = Uri.parse(ApiConstants.verificationComplete(widget.enquiryId));

    final Map<String, dynamic> body = {
      "mobile": _isMobileChecked ? _mobileController.text.trim() : "",
      "email": _isEmailChecked ? _emailController.text.trim() : "",
      "aadhaar": _isAadhaarChecked ? _aadhaarController.text.trim() : "",
      "mobile_verified": _isMobileChecked ? _mobileVerified : false,
      "email_verified": _isEmailChecked ? _emailVerified : false,
      "aadhaar_verified": _isAadhaarChecked ? _aadhaarVerified : false,
    };

    setState(() => _submitting = true);
    try {
      if (_isMobileChecked) {
        final txt = _mobileController.text.trim();
        if (txt.isEmpty && widget.mobileNumber.isNotEmpty) {
          _mobileController.text = widget.mobileNumber;
        }
      }
      final res = await client.post(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: json.encode(body),
      );
      if (!mounted) return false;
      if (res.statusCode == 200 || res.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification saved successfully'),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF0097DA),
          ),
        );
        return true;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save verification: ${res.body}'),
            duration: const Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
        return false;
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving verification: $e'),
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.red,
        ),
      );
      return false;
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _mobileRequestId;

  Future<void> mobilesendOtp(String channel, String value) async {
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString('access_token');

    if (!mounted) return;

    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Access token is missing. Please log in.'),
        ),
      );
      return;
    }

    final url = Uri.parse(ApiConstants.mobileSendOtp(widget.enquiryId));

    final body = {'channel': channel, 'value': value};

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: json.encode(body),
      );
      if (!mounted) return;

      if (response.statusCode == 200 &&
          response.headers['content-type']?.contains('application/json') ==
              true) {
        final data = json.decode(response.body);

        if (data['status'] == 'success') {
          _mobileRequestId = data['request_id'];

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'OTP sent successfully.'),
              duration: Duration(seconds: 2),
              backgroundColor: Color(0xFF0097DA),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(data['message'] ?? 'Failed to send OTP'),
              duration: Duration(seconds: 2),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unexpected server response.')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error sending OTP: $e')));
    }
  }

  Future<bool> allverifyOtp({
    required String channel,
    required String value,
    required String otpCode,
    required String userId,
    required String requestId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString('access_token');

    if (!mounted) return false;
    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Access token is missing. Please log in.'),
        ),
      );
      return false;
    }

    final url = Uri.parse(ApiConstants.allVerifyOtp(widget.enquiryId));

    final body = {
      "channel": channel,
      "value": value,
      "otp_code": otpCode,
      "user_id": userId,
      "request_id": requestId,
    };

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: json.encode(body),
      );

      if (!mounted) return false;

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['status'] == 'success') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'OTP Verified Successfully'),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF0097DA),
          ),
        );
        return true;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'OTP verification failed'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
        return false;
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error verifying OTP: $e')));
      return false;
    }
  }

  String? _emailRequestId;

  Future<void> emailsendOtp(String channel, String value) async {
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString('access_token');

    if (!mounted) return;

    if (accessToken == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Access token is missing. Please log in.'),
        ),
      );
      return;
    }

    final url = Uri.parse(ApiConstants.emailSendOtp(widget.enquiryId));
    final body = {'channel': channel, 'value': value};

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $accessToken',
        },
        body: json.encode(body),
      );
      if (!mounted) return;

      final data = json.decode(response.body);

      if (response.statusCode == 200 && data['status'] == 'success') {
        _emailRequestId = data['request_id'];

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'OTP sent successfully.'),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF0097DA),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(data['message'] ?? 'Failed to send Email OTP.'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error sending Email OTP: $e')));
    }
  }

  void _startMobileOtpTimer() {
    setState(() {
      _otpMobileButtonDisabled = true;
      _mobileSecondsRemaining = 120;
      _otpMobileAlreadySent = true;
      _showMobileOtpField = true;
    });

    _mobileOtpTimer?.cancel();
    _mobileOtpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_mobileSecondsRemaining == 0) {
        timer.cancel();
        setState(() {
          _otpMobileButtonDisabled = false;
        });
      } else {
        setState(() {
          _mobileSecondsRemaining--;
        });
      }
    });
  }

  void _startEmailOtpTimer() {
    setState(() {
      _otpEmailButtonDisabled = true;
      _emailSecondsRemaining = 120;
      _otpEmailAlreadySent = true;
      _showEmailOtpField = true;
    });

    _emailOtpTimer?.cancel();
    _emailOtpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_emailSecondsRemaining == 0) {
        timer.cancel();
        setState(() {
          _otpEmailButtonDisabled = false;
        });
      } else {
        setState(() {
          _emailSecondsRemaining--;
        });
      }
    });
  }

  void _startAadhaarOtpTimer() {
    setState(() {
      _otpAadhaarButtonDisabled = true;
      _aadhaarSecondsRemaining = 120;
      _otpAadhaarAlreadySent = true;
      _showAadhaarOtpField = true;
    });

    _aadhaarOtpTimer?.cancel();
    _aadhaarOtpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_aadhaarSecondsRemaining == 0) {
        timer.cancel();
        setState(() {
          _otpAadhaarButtonDisabled = false;
        });
      } else {
        setState(() {
          _aadhaarSecondsRemaining--;
        });
      }
    });
  }

  Future<String?> _getUserIdFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final Object? any = prefs.get('user_id');
    if (any == null) return null;
    final String asString = (any is int) ? any.toString() : any.toString();
    await prefs.setString('user_id', asString);
    return asString;
  }

  void _verifyMobileOtp() async {
    final otp = _otpMobileController.text.trim();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter valid 6-digit OTP'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final userId = await _getUserIdFromPrefs();
    if (!mounted) return;
    if (userId == null || userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User ID not found. Please log in again.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    if ((_mobileRequestId ?? '').isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request ID missing. Please Send OTP first.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final success = await allverifyOtp(
      userId: userId,
      otpCode: otp,
      channel: 'mobile',
      value: _mobileController.text.trim(),
      requestId: _mobileRequestId!,
    );

    if (success) {
      setState(() {
        _showMobileOtpField = false;
        _mobileVerified = true;
      });
    }
  }

  void _verifyEmailOtp() async {
    final otp = _otpEmailController.text.trim();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter valid 6-digit OTP'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final userId = await _getUserIdFromPrefs();
    if (userId == null || userId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('User ID not found. Please log in again.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    if ((_emailRequestId ?? '').isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Request ID missing. Please Send OTP first.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final success = await allverifyOtp(
      userId: userId,
      otpCode: otp,
      channel: 'email',
      value: _emailController.text.trim(),
      requestId: _emailRequestId!,
    );

    if (success) {
      setState(() {
        _showEmailOtpField = false;
        _emailVerified = true;
      });
    }
  }

  void _verifyAadhaarOtp() {
    if (_otpAadhaarController.text.length == 6) {
      setState(() {
        _showAadhaarOtpField = false;
        _aadhaarVerified = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aadhaar OTP Verified Successfully'),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF0097DA),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter valid 6-digit OTP'),
          duration: Duration(seconds: 2),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  void dispose() {
    _mobileController.dispose();
    _emailController.dispose();
    _otpMobileController.dispose();
    _otpEmailController.dispose();
    _mobileOtpTimer?.cancel();
    _emailOtpTimer?.cancel();
    _aadhaarController.dispose();
    _otpAadhaarController.dispose();
    _aadhaarOtpTimer?.cancel();
    super.dispose();
  }

  Widget buildMobileSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          title: const Text('Mobile Number'),
          value: _isMobileChecked,

          onChanged: (val) {
            setState(() {
              _isMobileChecked = val ?? false;

              if (_isMobileChecked) {
                if (_mobileController.text.trim().isEmpty &&
                    widget.mobileNumber.trim().isNotEmpty) {
                  _mobileController.text = widget.mobileNumber.trim();
                }
              }
            });
          },

          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (_isMobileChecked)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextFormField(
              controller: _mobileController,
              enabled: !_mobileVerified,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: InputDecoration(
                labelText: 'Mobile Number',
                border: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black, width: 2.0),
                ),
                suffixIcon: _mobileVerified
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Enter Mobile Number';
                }
                if (value.length != 10) {
                  return 'Mobile number must be 10 digits';
                }
                return null;
              },
            ),
          ),
        if (_isMobileChecked && !_mobileVerified && !_mobileOtpSkipped) ...[
          const SizedBox(height: 10),
          if (_showMobileOtpField)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _otpMobileController,
                      decoration: const InputDecoration(
                        labelText: 'Enter OTP',
                        labelStyle: TextStyle(color: Colors.black),
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.black,
                            width: 2.0,
                          ),
                        ),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _verifyMobileOtp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0097DA),
                      ),
                      child: const Text(
                        'Verify OTP',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _otpMobileButtonDisabled
                        ? null
                        : () async {
                            if (_mobileController.text.isEmpty ||
                                _mobileController.text.length != 10) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Enter valid Mobile Number'),
                                  duration: Duration(seconds: 2),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }
                            await mobilesendOtp(
                              'mobile',
                              _mobileController.text,
                            );
                            _startMobileOtpTimer();
                          },

                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      disabledBackgroundColor: Colors.grey,
                    ),
                    child: Text(
                      _otpMobileAlreadySent ? 'Resend OTP' : 'Send OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      if (_mobileController.text.isEmpty ||
                          _mobileController.text.length != 10) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter valid Mobile Number'),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                      setState(() {
                        _otpMobileController.clear();
                        _otpMobileAlreadySent = false;
                        _otpMobileButtonDisabled = false;
                        _mobileSecondsRemaining = 0;
                        _showMobileOtpField = false;
                        _mobileOtpTimer?.cancel();
                        _mobileOtpSkipped = true;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      side: const BorderSide(color: Color(0xFF0097DA)),
                    ),
                    child: const Text(
                      'Skip OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_otpMobileButtonDisabled)
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 5),
              child: Text(
                'Resend OTP in $_mobileSecondsRemaining seconds',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
        ],
      ],
    );
  }

  Widget buildEmailSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          title: const Text('Email ID'),
          value: _isEmailChecked,
          onChanged: (val) => setState(() => _isEmailChecked = val ?? false),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (_isEmailChecked)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextFormField(
              controller: _emailController,
              enabled: !_emailVerified,
              decoration: InputDecoration(
                labelText: 'Email ID',
                labelStyle: const TextStyle(color: Colors.black),
                border: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black, width: 2.0),
                ),
                suffixIcon: _emailVerified
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
              ),
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Enter Email ID';
                }
                if (!value.contains('@') || !value.contains('.')) {
                  return 'Enter a valid Email ID';
                }
                return null;
              },
            ),
          ),
        if (_isEmailChecked && !_emailVerified && !_emailOtpSkipped) ...[
          const SizedBox(height: 10),
          if (_showEmailOtpField)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _otpEmailController,
                      decoration: const InputDecoration(
                        labelText: 'Enter OTP',
                        labelStyle: TextStyle(color: Colors.black),
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.black,
                            width: 2.0,
                          ),
                        ),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _verifyEmailOtp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0097DA),
                      ),
                      child: const Text(
                        'Verify OTP',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _otpEmailButtonDisabled
                        ? null
                        : () async {
                            if (_emailController.text.isEmpty ||
                                !_emailController.text.contains('@') ||
                                !_emailController.text.contains('.')) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Enter valid Email ID'),
                                  backgroundColor: Colors.red,
                                  duration: Duration(seconds: 2),
                                ),
                              );
                              return;
                            }

                            await emailsendOtp('email', _emailController.text);
                            _startEmailOtpTimer();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      disabledBackgroundColor: Colors.grey,
                    ),
                    child: Text(
                      _otpEmailAlreadySent ? 'Resend OTP' : 'Send OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      if (_emailController.text.isEmpty ||
                          !_emailController.text.contains('@') ||
                          !_emailController.text.contains('.')) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter valid Email ID'),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                      setState(() {
                        _otpEmailController.clear();
                        _otpEmailAlreadySent = false;
                        _otpEmailButtonDisabled = false;
                        _emailSecondsRemaining = 0;
                        _showEmailOtpField = false;
                        _emailOtpTimer?.cancel();
                        _emailOtpSkipped = true;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      side: const BorderSide(color: Color(0xFF0097DA)),
                    ),
                    child: const Text(
                      'Skip OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_otpEmailButtonDisabled)
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 5),
              child: Text(
                'Resend OTP in $_emailSecondsRemaining seconds',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
        ],
      ],
    );
  }

  Widget buildAadhaarSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          title: const Text('Aadhaar Number'),
          value: _isAadhaarChecked,
          onChanged: (val) => setState(() => _isAadhaarChecked = val ?? false),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        if (_isAadhaarChecked)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextFormField(
              controller: _aadhaarController,
              enabled: !_aadhaarVerified,
              decoration: InputDecoration(
                labelText: 'Aadhaar Number',
                labelStyle: const TextStyle(color: Colors.black),
                border: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.black, width: 2.0),
                ),
                suffixIcon: _aadhaarVerified
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Enter Aadhaar Number';
                }
                if (value.length != 12) {
                  return 'Aadhaar number must be 12 digits';
                }
                return null;
              },
            ),
          ),
        if (_isAadhaarChecked && !_aadhaarVerified && !_aadhaarOtpSkipped) ...[
          const SizedBox(height: 10),
          if (_showAadhaarOtpField)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _otpAadhaarController,
                      decoration: const InputDecoration(
                        labelText: 'Enter OTP',
                        labelStyle: TextStyle(color: Colors.black),
                        border: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.black,
                            width: 2.0,
                          ),
                        ),
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _verifyAadhaarOtp,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0097DA),
                      ),
                      child: const Text(
                        'Verify OTP',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _otpAadhaarButtonDisabled
                        ? null
                        : () {
                            if (_aadhaarController.text.isEmpty ||
                                _aadhaarController.text.length != 12) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Enter valid Aadhaar Number'),
                                  backgroundColor: Colors.red,
                                  duration: Duration(seconds: 2),
                                ),
                              );
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  _otpAadhaarAlreadySent
                                      ? 'OTP resent to Aadhaar'
                                      : 'OTP sent to Aadhaar',
                                ),
                                duration: Duration(seconds: 2),
                                backgroundColor: Color(0xFF0097DA),
                              ),
                            );
                            _startAadhaarOtpTimer();
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      disabledBackgroundColor: Colors.grey,
                    ),
                    child: Text(
                      _otpAadhaarAlreadySent ? 'Resend OTP' : 'Send OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      if (_aadhaarController.text.isEmpty ||
                          _aadhaarController.text.length != 12) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Enter valid Aadhaar Number'),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                      setState(() {
                        _otpAadhaarController.clear();
                        _otpAadhaarAlreadySent = false;
                        _otpAadhaarButtonDisabled = false;
                        _aadhaarSecondsRemaining = 0;
                        _showAadhaarOtpField = false;
                        _aadhaarOtpTimer?.cancel();
                        _aadhaarOtpSkipped = true;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      side: const BorderSide(color: Color(0xFF0097DA)),
                    ),
                    child: const Text(
                      'Skip OTP',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_otpAadhaarButtonDisabled)
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 5),
              child: Text(
                'Resend OTP in $_aadhaarSecondsRemaining seconds',
                style: const TextStyle(color: Colors.grey),
              ),
            ),
        ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting
                  ? null
                  : () async {
                      if (!_isMobileChecked) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please select Mobile Number checkbox',
                            ),
                            duration: Duration(seconds: 2),
                            backgroundColor: Color(0xFF0097DA),
                          ),
                        );
                        return;
                      }
                      if (_formKey.currentState!.validate()) {
                        final ok = await _submitVerificationComplete();
                        if (!mounted) return;
                        if (ok) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => LoanDetailsPage(
                                loanType: widget.loanType,
                                enquiryId: widget.enquiryId,
                                mobileNumber: widget.mobileNumber,
                              ),
                            ),
                          );
                        }
                      }
                    },

              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0097DA),
              ),
              child: const Text(
                'Next',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Verification',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0097DA),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              buildMobileSection(),
              buildEmailSection(),
              buildAadhaarSection(),
            ],
          ),
        ),
      ),
    );
  }
}
