import 'dart:convert';
import 'dart:io';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/selfie_page.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http_parser/http_parser.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:open_filex/open_filex.dart';
import 'package:http/io_client.dart';

class ImagesPage extends StatefulWidget {
  final int enquiryId;
  final String mobileNumber;

  const ImagesPage({
    super.key,
    required this.enquiryId,
    required this.mobileNumber,
  });

  @override
  State<ImagesPage> createState() => _ImagesPageState();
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

class _MediaItem {
  final int? id;
  final String url;
  final bool isPdf;
  final String name;

  final String? employeeId;
  final String? ipAddress;
  final String? captureDate;
  final String? captureTime;
  final double? latitude;
  final double? longitude;
  final String? premisesType;

  const _MediaItem({
    required this.url,
    required this.isPdf,
    required this.name,
    this.id,
    this.employeeId,
    this.ipAddress,
    this.captureDate,
    this.captureTime,
    this.latitude,
    this.longitude,
    this.premisesType,
  });
}

class _ImagesPageState extends State<ImagesPage> with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _locationGranted = false;
  bool _cameraInitialized = false;
  bool _isCapturing = false;

  final List<CapturedImageData> _capturedImages = [];
  String? _employeeId;
  String? empCode;
  bool _isDocumentUploaded = false;
  final List<_MediaItem> _sessionMedia = [];
  String? _selectedPremisesType;
  final List<String> _premisesOptions = ['Residence', 'Shop', 'Office'];
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final List<String> _documentOptions = _docTypeId.keys.toList();
  late final List<String> _kycOptions = _kycSubtypeId.keys.toList();
  late final List<String> _incomeOptions = _incomeSubtypeId.keys.toList();
  List<Map<String, dynamic>> _propertyDocApiOptions = [];
  bool _loadingPropertyDocs = false;
  String? _propertyDocError;
  int? _selectedPropertyDocApiId;

  File? _pickedPdf;
  String? _uploadedPdfUrl;
  String? _uploadedPdfName;

  String? _selectedDocumentType;
  String? _selectedKycDoc;
  String? _selectedIncomeDoc;

  final Map<String, int> _docTypeId = {
    'Images': 1,
    'KYC': 2,
    'Income Documents': 3,
    'Property Documents': 4,
  };

  final Map<String, int> _kycSubtypeId = {
    'Aadhar Card': 1,
    'PAN Card': 2,
    'Voter ID': 3,
    'Driving License': 4,
  };

  final Map<String, int> _incomeSubtypeId = {
    'Salary Slip': 1,
    'Form 16': 2,
    'ITR': 3,
    'Banking': 4,
  };

  final client = HttpService().client;

  String _cacheBustedUrlFor(_MediaItem m) {
    final raw = ApiConstants.viewMedia(m.url);
    final ver =
        m.id?.toString() ??
        m.captureTime ??
        DateTime.now().microsecondsSinceEpoch.toString();
    return '$raw${raw.contains('?') ? '&' : '?'}v=$ver';
  }

  Future<void> _refreshSessionMedia() async {
    final media = await _fetchAllMediaByEnquiry();
    if (!mounted) return;
    setState(() {
      _sessionMedia
        ..clear()
        ..addAll(media);
    });
  }

  bool get _hasAnyImage =>
      _sessionMedia.any((m) => !m.isPdf) || _capturedImages.isNotEmpty;

  bool get _canUseCamera =>
      _selectedPremisesType != null &&
      _cameraInitialized &&
      _cameraController != null &&
      !_isCapturing;

  bool get _canCapture => _canUseCamera && _capturedImages.length < 6;

  bool get _canRecapture => _canUseCamera && _hasAnyImage;

  final Map<int, String> _premisesLabelById = {
    1: 'Residence',
    2: 'Shop',
    3: 'Office',
  };

  bool _isImagePath(String? path) {
    if (path == null) return false;
    final p = path.toLowerCase();
    return p.endsWith('.jpg') ||
        p.endsWith('.jpeg') ||
        p.endsWith('.png') ||
        p.endsWith('.webp') ||
        p.endsWith('.gif');
  }

  bool _isPdfPath(String? path) {
    if (path == null) return false;
    final p = path.toLowerCase();
    return p.endsWith('.pdf');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _askLocationPermission();
    _loadEmployeeId();
    callExistingDataApi(mobile: widget.mobileNumber);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  _MediaItem? _lastUploadedImage() {
    for (var i = _sessionMedia.length - 1; i >= 0; i--) {
      final m = _sessionMedia[i];
      if (!m.isPdf) return m;
    }
    return null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cameraController?.dispose();
      _cameraController = null;
      _cameraInitialized = false;
      if (mounted) setState(() {});
      return;
    }

    if (state == AppLifecycleState.resumed && _locationGranted) {
      if (_cameraController == null && !_cameraInitialized && !_isCapturing) {
        _initializeCamera();
      }
    }
  }

  Future<void> _fetchPropertyDocuments() async {
    if (!mounted) return;
    setState(() {
      _loadingPropertyDocs = true;
      _propertyDocError = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      final base = Uri.parse(ApiConstants.propertyDocuments).replace(
        queryParameters: {
          ...Uri.parse(ApiConstants.propertyDocuments).queryParameters,
          'page_size': '500',
        },
      );

      Future<Map<String, dynamic>> getPage(int page) async {
        final uri = base.replace(
          queryParameters: {...base.queryParameters, 'page': '$page'},
        );
        final resp = await client.get(
          uri,
          headers: {
            "Accept": "application/json",
            if (token != null) "Authorization": "Bearer $token",
          },
        );
        if (resp.statusCode != 200) {
          throw Exception("Failed (${resp.statusCode}) ${resp.body}");
        }
        final decoded = json.decode(resp.body);
        if (decoded is! Map<String, dynamic>) {
          throw Exception("Unexpected JSON shape for page $page");
        }
        return decoded;
      }

      final p1 = await getPage(1);
      final totalPages = (p1['total_pages'] is int)
          ? p1['total_pages'] as int
          : 1;
      final results = <Map<String, dynamic>>[];

      List r1 = (p1['results'] is List) ? (p1['results'] as List) : const [];
      results.addAll(r1.whereType<Map<String, dynamic>>());

      for (var page = 2; page <= totalPages; page++) {
        final pn = await getPage(page);
        List rn = (pn['results'] is List) ? (pn['results'] as List) : const [];
        results.addAll(rn.whereType<Map<String, dynamic>>());
      }

      final normalized = results
          .map(
            (m) => {
              'id': m['id'],
              'name':
                  m['name'] ?? m['title'] ?? m['label'] ?? m['document_name'],
            },
          )
          .where(
            (m) =>
                m['id'] != null &&
                (m['name'] as String?)?.trim().isNotEmpty == true,
          )
          .toList();

      if (!mounted) return;
      setState(() {
        _propertyDocApiOptions = normalized;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _propertyDocError = e.toString();
        _propertyDocApiOptions = const [];
      });
    } finally {
      setState(() => _loadingPropertyDocs = false);
    }
  }

  Future<void> _reinitCameraIfNeeded() async {
    try {
      if (!mounted) return;
      if (_cameraController == null || !_cameraInitialized) {
        await _initializeCamera();
      }
      // ignore: empty_catches
    } catch (e) {}
  }

  String? authToken;

  Future<void> _loadEmployeeId() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _employeeId = prefs.getInt('employee_id')?.toString();
      empCode = prefs.getString('employee_code');

      authToken = prefs.getString('access_token');
    });
  }

  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: false,
    );
    if (result != null && result.files.single.path != null) {
      setState(() {
        _pickedPdf = File(result.files.single.path!);
        _uploadedPdfUrl = null;
        _uploadedPdfName = _pickedPdf!.path.split('/').last;
      });
      if (mounted) {}
    }
    await _reinitCameraIfNeeded();
  }

  Future<bool> uploadImages({bool navigateNext = true}) async {
    final uri = Uri.parse(ApiConstants.uploadImages(widget.enquiryId));
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final empId = _employeeId ?? prefs.getInt('employee_id')?.toString();
    if (!mounted) return false;
    if (empId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Employee ID missing. Please re-login.")),
      );
      return false;
    }

    final int? documentTypeId = (_selectedDocumentType == null)
        ? null
        : _docTypeId[_selectedDocumentType!];

    int? documentSubTypeId;
    if (_selectedDocumentType == 'KYC') {
      documentSubTypeId = (_selectedKycDoc == null)
          ? null
          : _kycSubtypeId[_selectedKycDoc!];
    } else if (_selectedDocumentType == 'Income Documents') {
      documentSubTypeId = (_selectedIncomeDoc == null)
          ? null
          : _incomeSubtypeId[_selectedIncomeDoc!];
    } else if (_selectedDocumentType == 'Property Documents') {
      documentSubTypeId = _selectedPropertyDocApiId;
    }
    final String? premisesTypeName = _selectedPremisesType;
    if (premisesTypeName == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a premises type.")),
      );
      return false;
    }

    if (documentTypeId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a document type.")),
      );
      return false;
    }
    final capturedLocalImages = _capturedImages
        .where((img) => !img.imageFile.path.startsWith('http'))
        .toList();

    if (capturedLocalImages.isEmpty ||
        _pickedPdf == null ||
        _uploadedPdfUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("PDF uploaded Successfully"),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF0097DA),
        ),
      );
    }

    final now = DateTime.now();
    final captureDate = DateFormat('yyyy-MM-dd').format(now);
    final captureTime = DateFormat('HH:mm:ss.SSSSSS').format(now);
    final position = await Geolocator.getCurrentPosition();
    final ipAddress = await _getIpAddress();

    Map<String, String> commonFields() => {
      'employee_id': empId,
      'capture_date': captureDate,
      'capture_time': captureTime,
      'ip_address': ipAddress,
      'latitude': position.latitude.toStringAsFixed(6),
      'longitude': position.longitude.toStringAsFixed(6),
      'document_types': documentTypeId.toString(),
      if (documentSubTypeId != null)
        'document_sub_types': documentSubTypeId.toString(),
      'premises_type': premisesTypeName,
      'enquiry_id': widget.enquiryId.toString(),
    };

    if (_pickedPdf != null) {
      final pdfName = _pickedPdf!.path.split('/').last;

      final req = http.MultipartRequest('POST', uri);
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      req.fields.addAll(commonFields());
      req.files.add(
        await http.MultipartFile.fromPath(
          'media_file',
          _pickedPdf!.path,
          contentType: MediaType('application', 'pdf'),
          filename: pdfName,
        ),
      );

      final streamed = await client.send(req);
      final resp = await http.Response.fromStream(streamed);
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("PDF upload failed: ${resp.reasonPhrase}")),
          );
        }
        return false;
      }

      try {
        final data = json.decode(resp.body);
        final urlOrPath =
            (data['media_file'] ?? data['file'] ?? data['url'] ?? '')
                as String?;
        final docUrl = (urlOrPath == null || urlOrPath.isEmpty)
            ? null
            : (urlOrPath);
        final docId = data['id']?.toString();

        if (docUrl != null) {
          setState(() {
            _uploadedPdfUrl = docUrl;
            _uploadedPdfName = pdfName;

            _sessionMedia.add(
              _MediaItem(
                id: int.tryParse(docId ?? ''),
                url: docUrl,
                isPdf: true,
                name: pdfName,
                employeeId: empId,
                ipAddress: ipAddress,
                captureDate: captureDate,
                captureTime: captureTime,
                latitude: position.latitude,
                longitude: position.longitude,
                premisesType: _selectedPremisesType,
              ),
            );
          });
        }
      } catch (_) {
        setState(() {
          _uploadedPdfName = pdfName;
        });
      }
    }

    for (final item in capturedLocalImages) {
      final single = http.MultipartRequest('POST', uri);
      if (token != null) single.headers['Authorization'] = 'Bearer $token';
      single.fields.addAll(commonFields());
      single.files.add(
        await http.MultipartFile.fromPath('media_file', item.imageFile.path),
      );

      final streamed = await single.send();
      final resp = await http.Response.fromStream(streamed);
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Upload failed: ${resp.reasonPhrase}")),
          );
        }
        return false;
      }

      try {
        final data = json.decode(resp.body);
        if (data is Map && data['data'] is List) {
          for (final it in (data['data'] as List)) {
            if (it is Map && it['media_file'] is String) {
              final p = it['media_file'] as String;
              final id = it['id'];
              if (_isImagePath(p)) {
                setState(() {
                  _sessionMedia.add(
                    _MediaItem(
                      id: (id is int) ? id : int.tryParse('$id'),
                      url: (p),
                      isPdf: false,
                      name: p.split('/').last,
                      employeeId: empId,
                      ipAddress: ipAddress,
                      captureDate: captureDate,
                      captureTime: captureTime,
                      latitude: position.latitude,
                      longitude: position.longitude,
                      premisesType: _selectedPremisesType,
                    ),
                  );
                });
              }
            }
          }
        } else {
          final urlOrPath =
              (data['media_file'] ?? data['file'] ?? data['url'] ?? '')
                  as String?;
          if (urlOrPath != null &&
              urlOrPath.isNotEmpty &&
              _isImagePath(urlOrPath)) {
            setState(() {
              _sessionMedia.add(
                _MediaItem(
                  url: (urlOrPath),
                  isPdf: false,
                  name: urlOrPath.split('/').last,
                  employeeId: empId,
                  ipAddress: ipAddress,
                  captureDate: captureDate,
                  captureTime: captureTime,
                  latitude: position.latitude,
                  longitude: position.longitude,
                  premisesType: _selectedPremisesType,
                ),
              );
            });
          }
        }
      } catch (_) {}
    }

    setState(() {
      _isDocumentUploaded = true;
    });

    if (navigateNext) {
      await _cameraController?.dispose();
      _cameraController = null;
      _cameraInitialized = false;

      if (!mounted) return true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) =>
              SelfiePage(enquiryId: widget.enquiryId, mobileNumber: ''),
        ),
      );
    }
    return true;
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
      final cams = await availableCameras();
      final CameraDescription cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );

      await _cameraController?.dispose();
      _cameraController = null;
      _cameraInitialized = false;
      if (mounted) setState(() {});

      Future<void> tryInit(
        ResolutionPreset preset,
        ImageFormatGroup fmt,
      ) async {
        final ctrl = CameraController(
          cam,
          preset,
          enableAudio: false,
          imageFormatGroup: fmt,
        );
        await ctrl.initialize();
        if (!mounted) {
          await ctrl.dispose();
          return;
        }
        setState(() {
          _cameraController = ctrl;
          _cameraInitialized = true;
        });
      }

      try {
        await tryInit(ResolutionPreset.low, ImageFormatGroup.yuv420);
      } on CameraException {
        try {
          await tryInit(ResolutionPreset.low, ImageFormatGroup.jpeg);
        } on CameraException {
          try {
            await tryInit(ResolutionPreset.medium, ImageFormatGroup.yuv420);
          } on CameraException {
            await tryInit(ResolutionPreset.medium, ImageFormatGroup.jpeg);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to initialize camera')),
        );
        setState(() {
          _cameraInitialized = false;
        });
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

  void _addUniqueMedia(_MediaItem item) {
    final already = _sessionMedia.any((m) {
      return m.id != null && item.id != null && m.id == item.id;
    });
    if (!already) {
      _sessionMedia.add(item);
    }
  }

  Future<void> _captureImage() async {
    if (!_cameraInitialized || _isCapturing || _cameraController == null) {
      return;
    }

    if (_capturedImages.length >= 6) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Maximum 6 images allowed')));
      return;
    }

    setState(() => _isCapturing = true);
    try {
      final image = await _safeTakePicture();

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      final empId = _employeeId ?? prefs.getInt('employee_id')?.toString();

      final int? documentTypeId = _docTypeId[_selectedDocumentType ?? 'Images'];
      if (!mounted) return;
      if (_selectedPremisesType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please select premises type")),
        );
        return;
      }
      final String premisesTypeName = _selectedPremisesType!;
      final int? documentSubTypeId = (_selectedKycDoc != null)
          ? _kycSubtypeId[_selectedKycDoc!]
          : (_selectedIncomeDoc != null)
          ? _incomeSubtypeId[_selectedIncomeDoc!]
          : (_selectedDocumentType == 'Property Documents')
          ? _selectedPropertyDocApiId
          : null;

      final now = DateTime.now();
      final captureDate = DateFormat('yyyy-MM-dd').format(now);
      final captureTime = DateFormat('HH:mm:ss.SSSSSS').format(now);
      final position = await Geolocator.getCurrentPosition();
      final ipAddress = await _getIpAddress();

      final uri = Uri.parse(ApiConstants.uploadImages(widget.enquiryId));

      final req = http.MultipartRequest('POST', uri);
      if (token != null) req.headers['Authorization'] = 'Bearer $token';

      req.fields['employee_code'] = empCode ?? '';
      req.fields['document_types'] = documentTypeId.toString();
      if (documentSubTypeId != null) {
        req.fields['document_sub_types'] = documentSubTypeId.toString();
      }
      req.fields['premises_type'] = premisesTypeName;
      req.fields['enquiry'] = widget.enquiryId.toString();
      req.fields['capture_date'] = captureDate;
      req.fields['capture_time'] = captureTime;
      req.fields['ip_address'] = ipAddress;
      req.fields['latitude'] = position.latitude.toStringAsFixed(6);
      req.fields['longitude'] = position.longitude.toStringAsFixed(6);

      req.files.add(
        await http.MultipartFile.fromPath('media_file', image.path),
      );

      final streamed = await client.send(req);
      final resp = await http.Response.fromStream(streamed);

      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final data = json.decode(resp.body);

        if (data['data'] != null && data['data'] is List) {
          for (var item in data['data']) {
            if (item['media_file'] != null) {
              final url = (item['media_file']);
              final id = item['id'];
              setState(() {
                setState(() {
                  _addUniqueMedia(
                    _MediaItem(
                      id: (id is int) ? id : int.tryParse('$id'),
                      url: url,
                      isPdf: false,
                      name: url.split('/').last,
                      employeeId: empId,
                      ipAddress: ipAddress,
                      captureDate: captureDate,
                      captureTime: captureTime,
                      latitude: position.latitude,
                      longitude: position.longitude,
                      premisesType: _selectedPremisesType,
                    ),
                  );
                });
              });
            }
          }
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Image captured "),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF0097DA),
          ),
        );
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Upload failed: ${resp.reasonPhrase}")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to capture & upload image')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<List<_MediaItem>> _fetchAllMediaByEnquiry() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final uri = Uri.parse(ApiConstants.viewAllMedia(widget.enquiryId));

    try {
      final resp = await client.get(
        uri,
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (resp.statusCode != 200) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to load media (${resp.statusCode})'),
            ),
          );
        }
        return [];
      }

      final decoded = json.decode(resp.body);
      final List<_MediaItem> items = [];

      List listData = [];
      if (decoded is Map && decoded['data'] is List) {
        listData = decoded['data'];
      } else if (decoded is List) {
        listData = decoded;
      }

      for (final item in listData) {
        if (item is Map && item['media_file'] is String) {
          final raw = item['media_file'] as String;
          final full = (raw);
          final id = (item['id'] is int)
              ? item['id'] as int
              : int.tryParse('${item['id']}');
          final isPdf = _isPdfPath(raw);
          final name = full.split('/').last;

          items.add(
            _MediaItem(
              id: id,
              url: full,
              isPdf: isPdf,
              name: name,
              employeeId: (item['employee_id']?.toString()),
              ipAddress: (item['ip_address']?.toString()),
              captureDate: (item['capture_date']?.toString()),
              captureTime: (item['capture_time']?.toString()),
              latitude: (item['latitude'] is num)
                  ? (item['latitude'] as num).toDouble()
                  : double.tryParse('${item['latitude']}'),
              longitude: (item['longitude'] is num)
                  ? (item['longitude'] as num).toDouble()
                  : double.tryParse('${item['longitude']}'),
              premisesType: item['premises_type']?.toString(),
            ),
          );
        }
      }

      return items;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error while loading media')),
        );
      }
      return [];
    }
  }

  Future<bool> _deleteMediaItem(int mediaId) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final uri = Uri.parse(ApiConstants.deleteMedia(widget.enquiryId, mediaId));

    try {
      final resp = await client.delete(
        uri,
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (resp.statusCode == 200 ||
          resp.statusCode == 202 ||
          resp.statusCode == 204 ||
          resp.statusCode == 404) {
        if (!mounted) return true;

        _pruneLocalMedia(id: mediaId);

        return true;
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Delete failed (${resp.statusCode})')),
          );
        }
        return false;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error while deleting')),
        );
      }
      return false;
    }
  }

  Future<void> _openMediaUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      final headers = {
        'Accept': '*/*',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final request = http.Request('GET', Uri.parse(url));

      request.headers.addAll(headers);

      final streamedResponse = await client.send(request);
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('File not found (${response.statusCode})')),
        );
        return;
      }

      final fileName = url.split('/').last;
      final tmp = File('${Directory.systemTemp.path}/$fileName');
      await tmp.writeAsBytes(response.bodyBytes);

      await OpenFilex.open(tmp.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to open file')));
      }
    }
  }

  Future<void> _viewMediaFromEnquiryApi() async {
    List<_MediaItem> media = await _fetchAllMediaByEnquiry();

    if (media.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No media available to view')),
        );
      }
      return;
    }

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInnerState) {
          return AlertDialog(
            title: const Text('Uploaded Media'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: media.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final m = media[i];
                  if (m.isPdf) {
                    return Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0x22000000)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.picture_as_pdf, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              m.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Open',
                            onPressed: () =>
                                _openMediaUrl(ApiConstants.viewMedia(m.url)),
                            icon: const Icon(Icons.open_in_new),
                          ),
                          if (m.id != null)
                            IconButton(
                              tooltip: 'Delete',
                              color: Colors.red,
                              onPressed: () async {
                                final ok = await _deleteMediaItem(m.id!);
                                if (ok) {
                                  setInnerState(() => media.removeAt(i));
                                }
                              },
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    );
                  } else {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 240,
                        width: double.infinity,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: FutureBuilder<Image>(
                                future: fetchUnsafeImage(
                                  ApiConstants.viewMedia(m.url),
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: 240,
                                ),
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const Center(
                                      child: CircularProgressIndicator(),
                                    );
                                  } else if (snapshot.hasError ||
                                      !snapshot.hasData) {
                                    return const ColoredBox(
                                      color: Color(0xFFE0E0E0),
                                      child: Center(
                                        child: Icon(Icons.broken_image),
                                      ),
                                    );
                                  } else {
                                    return snapshot.data!;
                                  }
                                },
                              ),
                            ),
                            _buildMetaOverlay(m),
                            if (m.id != null)
                              Positioned(
                                right: 8,
                                top: 8,
                                child: Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Open externally',
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black54,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () async {
                                        final uri = Uri.parse(
                                          ApiConstants.viewMedia(m.url),
                                        );

                                        if (await canLaunchUrl(uri)) {
                                          await launchUrl(
                                            uri,
                                            mode:
                                                LaunchMode.externalApplication,
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.open_in_new),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton(
                                      tooltip: 'Delete',
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.red,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: () async {
                                        final ok = await _deleteMediaItem(
                                          m.id!,
                                        );
                                        if (ok) {
                                          setInnerState(
                                            () => media.removeAt(i),
                                          );
                                        }
                                      },
                                      icon: const Icon(Icons.delete),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<Image> fetchUnsafeImage(
    String url, {
    BoxFit fit = BoxFit.cover,
    double? width,
    double? height,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    final httpClient = HttpClient()
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;

    final ioClient = IOClient(httpClient);

    final response = await ioClient.get(
      Uri.parse(url),
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
        'Accept': '*/*',
      },
    );

    final ct = response.headers['content-type'] ?? '';

    if (response.statusCode == 200 && ct.startsWith("image/")) {
      return Image.memory(
        response.bodyBytes,
        fit: fit,
        width: width,
        height: height,
      );
    } else {
      throw Exception(
        " Invalid image response: ${response.statusCode}, ct=$ct, body=${utf8.decode(response.bodyBytes)}",
      );
    }
  }

  Widget _buildMetaOverlay(_MediaItem m) {
    final lat = m.latitude?.toStringAsFixed(6);
    final lon = m.longitude?.toStringAsFixed(6);

    String? typeLabel;
    if (m.premisesType != null) {
      final asInt = int.tryParse(m.premisesType!);
      if (asInt != null) {
        typeLabel = _premisesLabelById[asInt] ?? m.premisesType;
      } else {
        typeLabel = m.premisesType;
      }
    }

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [const Color.fromRGBO(0, 0, 0, 0.65), Colors.transparent],
          ),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            height: 1.25,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (empCode != null) Text('Empcode: $empCode'),
              if (m.captureDate != null) Text('Date: ${m.captureDate}'),
              if (m.captureTime != null) Text('Time: ${m.captureTime}'),
              if (m.ipAddress != null) Text('IP: ${m.ipAddress}'),
              if (lat != null) Text('Lat: $lat'),
              if (lon != null) Text('Long: $lon'),
              if (typeLabel != null) Text('Type: $typeLabel'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cameraPreview() {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      // return const Center(child: Text("Camera not available"));
      return const Center(
        child: SizedBox(
          height: 28,
          width: 28,
          child: CircularProgressIndicator(strokeWidth: 2.8),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: _cameraController!.value.aspectRatio,
      child: CameraPreview(_cameraController!),
    );
  }

  void _pruneLocalMedia({int? id, String? url}) {
    if (!mounted) return;
    setState(() {
      _sessionMedia.removeWhere(
        (m) => (id != null && m.id == id) || (url != null && m.url == url),
      );
    });
  }

  Widget _uploadedMediaBelowButtons() {
    final imgs = _sessionMedia
        .where((m) => !m.isPdf && _isImagePath(m.url))
        .toList();

    if (imgs.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          const Text(
            'Capture Images',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),

          for (final m in imgs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    FutureBuilder<Image>(
                      future: fetchUnsafeImage(
                        _cacheBustedUrlFor(m),
                        width: double.infinity,
                        height: 240,
                        fit: BoxFit.cover,
                      ),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const SizedBox(
                            height: 240,
                            child: Center(child: CircularProgressIndicator()),
                          );
                        } else if (snapshot.hasError || !snapshot.hasData) {
                          return const ColoredBox(
                            color: Color(0xFFE0E0E0),
                            child: SizedBox(
                              height: 240,
                              child: Center(child: Icon(Icons.broken_image)),
                            ),
                          );
                        } else {
                          return snapshot.data!;
                        }
                      },
                    ),
                    _buildMetaOverlay(m),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<_MediaItem?> _uploadSingleImage(XFile image) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      final empId = _employeeId ?? prefs.getInt('employee_id')?.toString();

      final int? documentTypeId = _docTypeId[_selectedDocumentType ?? 'Images'];

      if (_selectedPremisesType == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please select premises type')),
          );
        }
        return null;
      }
      final String premisesTypeName = _selectedPremisesType!;
      final int? documentSubTypeId = (_selectedKycDoc != null)
          ? _kycSubtypeId[_selectedKycDoc!]
          : (_selectedIncomeDoc != null)
          ? _incomeSubtypeId[_selectedIncomeDoc!]
          : (_selectedDocumentType == 'Property Documents')
          ? _selectedPropertyDocApiId
          : null;

      final now = DateTime.now();
      final captureDate = DateFormat('yyyy-MM-dd').format(now);
      final captureTime = DateFormat('HH:mm:ss.SSSSSS').format(now);
      final position = await Geolocator.getCurrentPosition();
      final ipAddress = await _getIpAddress();

      final uri = Uri.parse(ApiConstants.uploadImages(widget.enquiryId));

      final req = http.MultipartRequest('POST', uri);
      if (token != null) req.headers['Authorization'] = 'Bearer $token';

      req.fields['employee_id'] = empId ?? '';
      req.fields['document_types'] = documentTypeId.toString();
      if (documentSubTypeId != null) {
        req.fields['document_sub_types'] = documentSubTypeId.toString();
      }

      req.fields['premises_type'] = premisesTypeName;
      req.fields['enquiry_id'] = widget.enquiryId.toString();

      req.fields['capture_date'] = captureDate;
      req.fields['capture_time'] = captureTime;
      req.fields['ip_address'] = ipAddress;
      req.fields['latitude'] = position.latitude.toStringAsFixed(6);
      req.fields['longitude'] = position.longitude.toStringAsFixed(6);

      req.files.add(
        await http.MultipartFile.fromPath('media_file', image.path),
      );

      final streamed = await client.send(req);
      final resp = await http.Response.fromStream(streamed);

      if (resp.statusCode != 200 && resp.statusCode != 201) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Upload failed: ${resp.reasonPhrase}")),
          );
        }
        return null;
      }

      final data = json.decode(resp.body);

      if (data is Map && data['data'] is List) {
        for (final it in (data['data'] as List)) {
          if (it is Map && it['media_file'] is String) {
            final url = it['media_file'] as String;
            final id = it['id'];
            final item = _MediaItem(
              id: (id is int) ? id : int.tryParse('$id'),
              url: url,
              isPdf: false,
              name: url.split('/').last,
              employeeId: empId,
              ipAddress: ipAddress,
              captureDate: captureDate,
              captureTime: captureTime,
              latitude: position.latitude,
              longitude: position.longitude,
              premisesType: _selectedPremisesType,
            );
            setState(() => _addUniqueMedia(item));
            return item;
          }
        }
      } else {
        final urlOrPath =
            (data['media_file'] ?? data['file'] ?? data['url'] ?? '')
                as String?;
        if (urlOrPath != null &&
            urlOrPath.isNotEmpty &&
            _isImagePath(urlOrPath)) {
          final item = _MediaItem(
            id: null,
            url: urlOrPath,
            isPdf: false,
            name: urlOrPath.split('/').last,
            employeeId: empId,
            ipAddress: ipAddress,
            captureDate: captureDate,
            captureTime: captureTime,
            latitude: position.latitude,
            longitude: position.longitude,
            premisesType: _selectedPremisesType,
          );
          setState(() => _addUniqueMedia(item));
          return item;
        }
      }
      return null;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Failed to upload image')));
      }
      return null;
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Image Page'),
        backgroundColor: const Color(0xFF0097DA),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 8.0,
                    ),
                    child: DropdownButtonFormField<String>(
                      value: _selectedDocumentType,
                      decoration: const InputDecoration(
                        labelText: "Documents",
                        labelStyle: TextStyle(color: Colors.black),
                        border: OutlineInputBorder(),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: Colors.black),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(
                            color: Colors.black,
                            width: 1.0,
                          ),
                        ),
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      items: _documentOptions
                          .map(
                            (doc) =>
                                DropdownMenuItem(value: doc, child: Text(doc)),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() {
                          _selectedDocumentType = value;
                          if (value == 'Property Documents') {
                            _fetchPropertyDocuments();
                          } else {
                            _propertyDocApiOptions.clear();
                            _selectedPropertyDocApiId = null;
                          }
                        });
                      },
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Please select a document'
                          : null,
                    ),
                  ),

                  if (_selectedDocumentType == 'KYC')
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 8.0,
                      ),
                      child: DropdownButtonFormField<String>(
                        value: _selectedKycDoc,
                        decoration: const InputDecoration(
                          labelText: "Select KYC Document",
                          labelStyle: TextStyle(color: Colors.black),
                          border: OutlineInputBorder(),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: Colors.black),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(
                              color: Colors.black,
                              width: 1.0,
                            ),
                          ),
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: _kycOptions
                            .map(
                              (doc) => DropdownMenuItem(
                                value: doc,
                                child: Text(doc),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _selectedKycDoc = value),
                        validator: (value) {
                          if (_selectedDocumentType == 'KYC' &&
                              (value == null || value.isEmpty)) {
                            return 'Please select a KYC document';
                          }
                          return null;
                        },
                      ),
                    ),

                  if (_selectedDocumentType == 'Income Documents')
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 8.0,
                      ),
                      child: DropdownButtonFormField<String>(
                        value: _selectedIncomeDoc,
                        decoration: const InputDecoration(
                          labelText: "Select Income Document",
                          labelStyle: TextStyle(color: Colors.black),
                          border: OutlineInputBorder(),
                          enabledBorder: OutlineInputBorder(
                            borderSide: BorderSide(color: Colors.black),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderSide: BorderSide(
                              color: Colors.black,
                              width: 1.0,
                            ),
                          ),
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: _incomeOptions
                            .map(
                              (doc) => DropdownMenuItem(
                                value: doc,
                                child: Text(doc),
                              ),
                            )
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _selectedIncomeDoc = value),
                        validator: (value) {
                          if (_selectedDocumentType == 'Income Documents' &&
                              (value == null || value.isEmpty)) {
                            return 'Please select an income document';
                          }
                          return null;
                        },
                      ),
                    ),

                  if (_selectedDocumentType == 'Property Documents')
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 8.0,
                      ),
                      child: _loadingPropertyDocs
                          ? const Center(child: CircularProgressIndicator())
                          : (_propertyDocError != null)
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Error: $_propertyDocError",
                                  style: const TextStyle(color: Colors.red),
                                ),
                                TextButton(
                                  onPressed: _fetchPropertyDocuments,
                                  child: const Text("Retry"),
                                ),
                              ],
                            )
                          : DropdownButtonFormField<int>(
                              value: _selectedPropertyDocApiId,
                              decoration: const InputDecoration(
                                labelText: "Select Property Document",
                                labelStyle: TextStyle(color: Colors.black),
                                border: OutlineInputBorder(),
                                enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(color: Colors.black),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderSide: BorderSide(
                                    color: Colors.black,
                                    width: 1.0,
                                  ),
                                ),
                              ),
                              items: _propertyDocApiOptions
                                  .map(
                                    (m) => DropdownMenuItem<int>(
                                      value: m['id'] as int,
                                      child: Text(m['name'] as String),
                                    ),
                                  )
                                  .toList(),

                              onChanged: (val) => setState(
                                () => _selectedPropertyDocApiId = val,
                              ),
                              validator: (val) {
                                if (_selectedDocumentType ==
                                        'Property Documents' &&
                                    _selectedPropertyDocApiId == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Please select a Property Document',
                                      ),
                                    ),
                                  );
                                  return 'Please select a Property Document';
                                }
                                return null;
                              },
                            ),
                    ),

                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 8.0,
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
                          borderSide: BorderSide(
                            color: Colors.black,
                            width: 1.0,
                          ),
                        ),
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      items: _premisesOptions
                          .map(
                            (type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _selectedPremisesType = value),
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Please select a type of premises'
                          : null,
                    ),
                  ),
                ],
              ),
            ),

            _cameraPreview(),

            const SizedBox(height: 16),

            if (_selectedDocumentType == 'KYC' ||
                _selectedDocumentType == 'Income Documents' ||
                _selectedDocumentType == 'Property Documents') ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.cloud_upload, size: 20),
                    label: const Text(
                      "Document Upload",
                      style: TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0097DA),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      if (!_formKey.currentState!.validate()) return;

                      await _pickPdf();

                      if (_pickedPdf == null && _uploadedPdfUrl == null) {
                        if (!context.mounted) return;
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('No PDF selected')),
                          );
                        }
                        return;
                      }

                      final ok = await uploadImages(navigateNext: false);
                      if (ok && mounted) {
                        setState(() {
                          _isDocumentUploaded = true;
                        });
                        await _reinitCameraIfNeeded();
                      }
                    },
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 6.0,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    (_uploadedPdfName != null && _uploadedPdfName!.isNotEmpty)
                        ? 'Uploaded: ${_uploadedPdfName!}'
                        : (_pickedPdf != null
                              ? 'Selected (not uploaded): ${_pickedPdf!.path.split('/').last}'
                              : 'No PDF selected'),
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              if (_isDocumentUploaded)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _viewMediaFromEnquiryApi,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0097DA),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text("View Media"),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
            ],

            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: _canCapture ? _captureImage : null,
                  icon: const Icon(Icons.camera_alt),
                  label: const Text("Capture Image"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0097DA),
                    foregroundColor: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),

                ElevatedButton.icon(
                  onPressed: (_canRecapture)
                      ? () async {
                          if (_selectedPremisesType == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Please select premises type"),
                              ),
                            );
                            return;
                          }

                          setState(() => _isCapturing = true);
                          try {
                            final last = _lastUploadedImage();
                            if (last != null) {
                              bool deleted = true;
                              if (last.id != null) {
                                deleted = await _deleteMediaItem(last.id!);
                              } else {
                                _pruneLocalMedia(url: last.url);
                              }
                              if (!deleted) {
                                return;
                              }
                            }

                            setState(() => _capturedImages.clear());

                            final image = await _safeTakePicture();

                            final uploaded = await _uploadSingleImage(image);
                            if (uploaded == null) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Upload failed')),
                              );
                              return;
                            }
                            await _refreshSessionMedia();

                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text("Image recaptured"),
                                duration: Duration(seconds: 2),
                                backgroundColor: Color(0xFF0097DA),
                              ),
                            );
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Failed to recapture image"),
                                ),
                              );
                            }
                          } finally {
                            if (mounted) setState(() => _isCapturing = false);
                          }
                        }
                      : null,

                  icon: const Icon(Icons.refresh),
                  label: const Text("ReCapture Image"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0097DA),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            _uploadedMediaBelowButtons(),

            const SizedBox(height: 10),

            Builder(
              builder: (_) {
                final localOnly = _capturedImages
                    .where((d) => !d.imageFile.path.startsWith('http'))
                    .toList();

                if (localOnly.isEmpty) return const SizedBox.shrink();

                return Column(
                  children: [
                    for (var data in localOnly)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            alignment: Alignment.bottomLeft,
                            children: [
                              data.imageFile.path.startsWith('http')
                                  ? Image.network(
                                      data.imageFile.path,
                                      width: double.infinity,
                                      height: 220,
                                      fit: BoxFit.cover,
                                    )
                                  : Image.file(
                                      File(data.imageFile.path),
                                      width: double.infinity,
                                      height: 220,
                                      fit: BoxFit.cover,
                                    ),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.65),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: DefaultTextStyle(
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    height: 1.25,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('EmpCode: ${empCode ?? "Unknown"}'),

                                      Text(
                                        'Date: ${data.dateTime.split(' ')[0]}',
                                      ),
                                      Text(
                                        'Time: ${data.dateTime.split(' ')[1]}',
                                      ),
                                      Text('IP: ${data.ipAddress}'),
                                      Text(
                                        'Lat: ${data.latitude.toStringAsFixed(6)}',
                                      ),
                                      Text(
                                        'Long: ${data.longitude.toStringAsFixed(6)}',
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
                  ],
                );
              },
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
                    if (!_formKey.currentState!.validate()) return;

                    final serverMedia = await _fetchAllMediaByEnquiry();
                    bool hasUploaded =
                        serverMedia.isNotEmpty || _sessionMedia.isNotEmpty;

                    if (!hasUploaded) {
                      final pendingLocalImages = _capturedImages
                          .where(
                            (img) => !img.imageFile.path.startsWith('http'),
                          )
                          .toList();

                      final hasPendingPdfToUpload =
                          _pickedPdf != null && _uploadedPdfUrl == null;

                      if (pendingLocalImages.isEmpty &&
                          !hasPendingPdfToUpload) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              "Please capture at least one image or upload a PDF",
                            ),
                            duration: Duration(seconds: 2),
                            backgroundColor: Color(0xFF0097DA),
                          ),
                        );
                        return;
                      }

                      final ok = await uploadImages(navigateNext: false);
                      if (!ok) return;

                      final afterUpload = await _fetchAllMediaByEnquiry();
                      hasUploaded =
                          afterUpload.isNotEmpty || _sessionMedia.isNotEmpty;

                      if (!hasUploaded) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Upload failed. Please try again."),
                            duration: Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                    }

                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Image Page Submitted Successfully"),
                        duration: Duration(seconds: 2),
                        backgroundColor: Color(0xFF0097DA),
                      ),
                    );

                    await Future.delayed(const Duration(milliseconds: 600));

                    await _cameraController?.dispose();
                    _cameraController = null;
                    _cameraInitialized = false;

                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => SelfiePage(
                          enquiryId: widget.enquiryId,
                          mobileNumber: '',
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0097DA),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text(
                    "Next",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
