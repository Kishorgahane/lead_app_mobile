import 'dart:convert';
import 'dart:io';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/images_page.dart';
import 'package:berarlead/screens/dashboard.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SelfiePage extends StatefulWidget {
  final int enquiryId;
  const SelfiePage({
    super.key,
    required this.enquiryId,
    required String mobileNumber,
  });

  @override
  State<SelfiePage> createState() => _SelfiePageState();
}

class CapturedImageData {
  final XFile imageFile;
  final String employeeId;
  final String dateTime;
  final String ipAddress;
  final double latitude;
  final double longitude;
  final String premisesType;

  CapturedImageData({
    required this.imageFile,
    required this.employeeId,
    required this.dateTime,
    required this.ipAddress,
    required this.latitude,
    required this.longitude,
    required this.premisesType,
  });
}

class _SelfiePageState extends State<SelfiePage> with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _locationGranted = false;
  bool _cameraInitialized = false;
  bool _isCapturing = false;
  final List<CapturedImageData> _capturedImages = [];
  final client = HttpService().client;
  String? _selectedPremisesType;
  final List<String> _premisesOptions = ['Residence', 'Shop', 'Office'];
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  String employeeId = 'Unknown';
  String empCode = 'Unknown';
  int? _lastSelfieId;
  bool _isUploading = false;

  bool get _canUseCamera =>
      _selectedPremisesType != null &&
      _cameraInitialized &&
      _cameraController != null &&
      !_isCapturing &&
      !_isUploading;

  bool get _canCapture => _canUseCamera && _capturedImages.length < 6;

  bool get _canRecapture => _canUseCamera && _capturedImages.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadEmployeeData();
    _askLocationPermission();
    callExistingDataApi();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraController == null) return;

    if (state == AppLifecycleState.detached) {
      _cameraController?.dispose();
      _cameraController = null;
      _cameraInitialized = false;
    } else if (state == AppLifecycleState.resumed) {
      if (_locationGranted) {
        _initializeCamera();
      }
    }
  }

  Future<void> _loadEmployeeData() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt('employee_id');
    final empcode = prefs.getString('employee_code');
    setState(() {
      employeeId = id?.toString() ?? 'Unknown';
      empCode = empcode ?? 'Unknown';
    });
  }

  Future<void> callExistingDataApi({String? mobile, String? lan}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null || token.isEmpty) {
        return;
      }

      String digitsOnly(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');
      final Map<String, dynamic> payload = {};
      if ((lan ?? '').trim().isNotEmpty) {
        payload['lan_number'] = lan!.trim();
      } else if ((mobile ?? '').trim().isNotEmpty) {
        payload['mobile_number'] = digitsOnly(mobile);
      } else {
        return;
      }

      await client.post(
        Uri.parse(ApiConstants.getExistingCustomer),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'session-key': ApiConstants.sessionkey,
        },
        body: jsonEncode(payload),
      );
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<bool> _deleteSelfieOnServer(int selfieId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final uri = Uri.parse(
      ApiConstants.deleteSelfie(widget.enquiryId, selfieId),
    );
    try {
      final resp = await client.delete(
        uri,
        headers: {
          'Accept': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      );

      if (resp.statusCode == 200 ||
          resp.statusCode == 204 ||
          resp.statusCode == 202) {
        return true;
      }

      if (resp.statusCode == 405) {
        final post = await client.post(
          uri,
          headers: {
            'Accept': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
        );
        return post.statusCode >= 200 && post.statusCode < 300;
      }

      return false;
    } catch (e) {
      return false;
    }
  }

  Future<int?> _uploadSingleSelfie(XFile image) async {
    final uri = Uri.parse(ApiConstants.uploadSelfie(widget.enquiryId));
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final position = await Geolocator.getCurrentPosition();
    final ip = await _getIpAddress();
    final now = DateTime.now();
    final captureDate = DateFormat('yyyy-MM-dd').format(now);
    final captureTime = DateFormat('HH:mm:ss').format(now);

    final req = http.MultipartRequest('POST', uri);
    if (token != null) req.headers['Authorization'] = 'Bearer $token';

    req.fields['employee_code'] = empCode;
    req.fields['premises_type'] = _selectedPremisesType ?? 'N/A';
    req.fields['enquiry'] = widget.enquiryId.toString();
    req.fields['capture_date'] = captureDate;
    req.fields['capture_time'] = captureTime;
    req.fields['ip_address'] = ip;
    req.fields['latitude'] = position.latitude.toStringAsFixed(6);
    req.fields['longitude'] = position.longitude.toStringAsFixed(6);
    req.files.add(await http.MultipartFile.fromPath('selfie', image.path));

    final streamed = await req.send();
    final resp = await http.Response.fromStream(streamed);
    if (resp.statusCode != 200 && resp.statusCode != 201) return null;

    try {
      final body = json.decode(resp.body);
      int? sid;
      if (body is Map &&
          body['data'] is List &&
          (body['data'] as List).isNotEmpty) {
        final last = (body['data'] as List).last;
        sid = (last['id'] is int) ? last['id'] : int.tryParse('${last['id']}');
      } else if (body is Map && body['id'] != null) {
        sid = (body['id'] is int) ? body['id'] : int.tryParse('${body['id']}');
      }
      if (sid != null) setState(() => _lastSelfieId = sid);
      return sid;
    } catch (_) {
      return null;
    }
  }

  Future<void> _askLocationPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      permission = await Geolocator.requestPermission();
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
    }

    if ((permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) &&
        mounted) {
      setState(() => _locationGranted = true);
      _initializeCamera();
    }
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        frontCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await _cameraController!.initialize();
      await Future.delayed(const Duration(milliseconds: 1000));
      if (mounted) setState(() => _cameraInitialized = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to initialize camera')),
        );
      }
    }
  }

  Future<String> _getIpAddress() async {
    try {
      final response = await http.get(Uri.parse('https://api.ipify.org'));
      return response.body;
    } catch (_) {
      return 'Unavailable';
    }
  }

  Future<XFile> _safeTakePicture() async {
    final c = _cameraController;
    if (c == null || !c.value.isInitialized) {
      throw StateError('Camera not initialized');
    }
    if (c.value.isTakingPicture) {
      throw StateError('Already taking a picture');
    }

    final file = await c.takePicture();
    return file;
  }

  Future<void> _captureImage() async {
    if (!_cameraInitialized || _isCapturing) return;

    if (_capturedImages.length >= 6) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Maximum 6 selfie allowed')));
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final image = await _safeTakePicture();
      final position = await Geolocator.getCurrentPosition();
      final ipAddress = await _getIpAddress();
      final now = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      final capturedData = CapturedImageData(
        imageFile: image,
        employeeId: employeeId,
        dateTime: now,
        ipAddress: ipAddress,
        latitude: position.latitude,
        longitude: position.longitude,
        premisesType: _selectedPremisesType ?? 'N/A',
      );

      if (!mounted) return;
      setState(() {
        _capturedImages.add(capturedData);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Image ${_capturedImages.length} Captured'),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF0097DA),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to capture selfie')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  bool get _isFrontCamera =>
      _cameraController?.description.lensDirection == CameraLensDirection.front;

  Widget _cameraPreview() {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return const Center(child: Text("Camera not available"));
    }

    Widget preview = CameraPreview(_cameraController!);

    if (_isFrontCamera) {
      preview = Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()..scale(-1.0, 1.0, 1.0),
        child: preview,
      );
    }
    return AspectRatio(
      aspectRatio: _cameraController!.value.aspectRatio,
      child: preview,
    );
  }

  Future<bool> _ensureLastSelfieId() async {
    if (_lastSelfieId != null) return true;
    callExistingDataApi();
    return _lastSelfieId != null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_locationGranted || !_cameraInitialized || _cameraController == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    Future<void> gotoImages() async {
      await _cameraController?.dispose();
      _cameraController = null;
      _cameraInitialized = false;

      if (!context.mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ImagesPage(enquiryId: widget.enquiryId, mobileNumber: ''),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        gotoImages();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Selfie Page'),
          backgroundColor: const Color(0xFF0097DA),
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: gotoImages,
          ),
        ),

        body: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 10),

              Form(
                key: _formKey,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 12.0,
                  ),
                  child: DropdownButtonFormField<String>(
                    value: _selectedPremisesType,
                    decoration: const InputDecoration(
                      labelText: "Type of Premises",
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    items: _premisesOptions
                        .map(
                          (type) =>
                              DropdownMenuItem(value: type, child: Text(type)),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _selectedPremisesType = value),
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please select a type of premises'
                        : null,
                  ),
                ),
              ),
              _cameraPreview(),

              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: _canCapture
                        ? () async {
                            if (_isUploading || _isCapturing) return;
                            setState(() => _isUploading = true);
                            try {
                              await _captureImage();
                              if (_capturedImages.isEmpty) return;
                              final last = _capturedImages.last.imageFile;
                              final newId = await _uploadSingleSelfie(last);
                              if (newId == null) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text("Upload failed"),
                                  ),
                                );
                                return;
                              }
                              if (!context.mounted) return;
                            } finally {
                              if (mounted) setState(() => _isUploading = false);
                            }
                          }
                        : null,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text("Capture Selfie"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      foregroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _canRecapture
                        ? () async {
                            setState(() => _isCapturing = true);
                            try {
                              final haveId = await _ensureLastSelfieId();
                              if (haveId && _lastSelfieId != null) {
                                final ok = await _deleteSelfieOnServer(
                                  _lastSelfieId!,
                                );
                                if (!ok) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Failed to delete old selfie on server',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                _lastSelfieId = null;
                              }
                              final image = await _safeTakePicture();
                              final newId = await _uploadSingleSelfie(image);
                              if (newId == null) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Upload failed'),
                                  ),
                                );
                                return;
                              }

                              final position =
                                  await Geolocator.getCurrentPosition();
                              final ip = await _getIpAddress();
                              final now = DateFormat(
                                'yyyy-MM-dd HH:mm:ss',
                              ).format(DateTime.now());
                              final updated = CapturedImageData(
                                imageFile: image,
                                employeeId: employeeId,
                                dateTime: now,
                                ipAddress: ip,
                                latitude: position.latitude,
                                longitude: position.longitude,
                                premisesType: _selectedPremisesType ?? 'N/A',
                              );
                              if (!mounted) return;
                              setState(() {
                                if (_capturedImages.isNotEmpty) {
                                  _capturedImages[_capturedImages.length - 1] =
                                      updated;
                                } else {
                                  _capturedImages.add(updated);
                                }
                              });
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Selfie recaptured"),
                                  duration: Duration(seconds: 2),
                                  backgroundColor: Color(0xFF0097DA),
                                ),
                              );
                            } finally {
                              if (mounted) setState(() => _isCapturing = false);
                            }
                          }
                        : null,
                    icon: const Icon(Icons.refresh),
                    label: const Text("ReCapture Selfie"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              Column(
                children: [
                  const SizedBox(height: 10),
                  for (var data in _capturedImages)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 8.0,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          children: [
                            data.imageFile.path.startsWith('http')
                                ? Image.network(
                                    data.imageFile.path,
                                    width: double.infinity,
                                    height: 240,
                                    fit: BoxFit.cover,
                                  )
                                : Image.file(
                                    File(data.imageFile.path),
                                    width: double.infinity,
                                    height: 240,
                                    fit: BoxFit.cover,
                                  ),

                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.70),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            Positioned(
                              left: 8,
                              bottom: 8,
                              right: 8,
                              child: DefaultTextStyle(
                                style: const TextStyle(fontSize: 11),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('EmpCode: $empCode'),

                                    Text(
                                      'Date: ${data.dateTime.split(' ')[0]}',
                                    ),
                                    Text(
                                      'Time: ${data.dateTime.split(' ')[1]}',
                                    ),

                                    Text('IP: ${data.ipAddress}'),

                                    Text(
                                      'Lat: ${data.latitude.toStringAsFixed(5)}',
                                    ),
                                    Text(
                                      'Long: ${data.longitude.toStringAsFixed(5)}',
                                    ),

                                    Text('Type: ${data.premisesType}'),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (_capturedImages.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'No selfie captured',
                        style: TextStyle(color: Colors.black, fontSize: 14),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 20.0,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          if (_formKey.currentState!.validate()) {
                            final capturedLocalImages = _capturedImages
                                .where(
                                  (img) =>
                                      !img.imageFile.path.startsWith('http'),
                                )
                                .toList();

                            if (capturedLocalImages.isEmpty) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Please capture at least one selfie.",
                                  ),
                                  duration: Duration(seconds: 2),
                                  backgroundColor: Color(0xFF0097DA),
                                ),
                              );
                              return;
                            }

                            if (!context.mounted) return;

                            ScaffoldMessenger.of(context).clearSnackBars();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  "Selfie Page Submitted Successfully",
                                ),
                                duration: Duration(seconds: 2),
                                backgroundColor: Color(0xFF0097DA),
                              ),
                            );

                            await Future.delayed(
                              const Duration(milliseconds: 600),
                            );

                            if (!context.mounted) return;
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    DashboardPage(enquiryId: widget.enquiryId),
                              ),
                            );
                          }
                        },

                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0097DA),
                          foregroundColor: Colors.white,
                        ),
                        child: const Text(
                          "Submit",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
