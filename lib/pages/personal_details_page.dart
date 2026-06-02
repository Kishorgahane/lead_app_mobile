import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:berarlead/pages/address_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:berarlead/http_service.dart';

class PersonalDetailsPage extends StatefulWidget {
  const PersonalDetailsPage({super.key, required enquiryId});

  @override
  State<PersonalDetailsPage> createState() => _PersonalDetailsPageState();
}

class BusinessNature {
  final int id;
  final String name;
  BusinessNature({required this.id, required this.name});

  factory BusinessNature.fromJson(Map<String, dynamic> j) =>
      BusinessNature(id: j['id'] as int, name: (j['name'] ?? '').toString());
}

class KycDoc {
  final int id;
  final String name;
  final String code;
  const KycDoc({required this.id, required this.name, required this.code});
}

class _PersonalDetailsPageState extends State<PersonalDetailsPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _customerNameController = TextEditingController();
  final TextEditingController _existingcustomerNameController =
      TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _existingmobileController =
      TextEditingController();
  final TextEditingController _lanController = TextEditingController();
  final TextEditingController _businessNameController = TextEditingController();
  final TextEditingController _businessPlaceController =
      TextEditingController();
  final TextEditingController _businessContactController =
      TextEditingController();
  final TextEditingController _natureOfBusinessController =
      TextEditingController();
  final TextEditingController _incomeController = TextEditingController();
  final TextEditingController _employeeNameController = TextEditingController();
  final TextEditingController _noofyearsinserviceController =
      TextEditingController();
  final TextEditingController _officialContactController =
      TextEditingController();
  final TextEditingController _natureOfServiceController =
      TextEditingController();
  final TextEditingController _monthlyincomeController =
      TextEditingController();
  final TextEditingController _kycNumberController = TextEditingController();

  int? savedEnquiryId;
  Map<String, dynamic>? savedAddressData;

  String? _rawExistingMobile;
  String? _rawOfficialContact;
  String? _rawBusinessContact;
  String? _rawKycNumber;

  String customerType = 'New Customer';
  String? _interested;
  String? _kycCollected;
  String? selectedLoanType;
  String? selectedOccupationType;
  bool _showChoiceErrors = false;

  List<String> loanTypes = [];
  Map<String, int> loanTypeMap = {};
  final List<String> occupationTypes = ['Salaried', 'Self-employed'];

  final client = HttpService().client;

  String? _rawPan;
  String? _rawVoterId;
  String? _rawDrivingLicense;

  Map<String, int> businessNatureMap = {};
  String? selectedNatureOfBusiness;
  List<BusinessNature> businessNatures = [];
  int? selectedBusinessNatureId;

  final List<KycDoc> _kycDocs = const [
    KycDoc(id: 1, name: 'Aadhaar Card', code: 'AADHAAR'),
    KycDoc(id: 2, name: 'PAN Card', code: 'PAN'),
    KycDoc(id: 3, name: 'Voter ID', code: 'VOTER'),
    KycDoc(id: 4, name: 'Driving Licence', code: 'DL'),
  ];
  int? _kycDocumentId;

  KycDoc? _findKycById(int? id) {
    if (id == null) return null;
    for (final k in _kycDocs) {
      if (k.id == id) return k;
    }
    return null;
  }

  KycDoc? _findKycByName(String? name) {
    if (name == null) return null;
    final n = name.toLowerCase().trim();
    for (final k in _kycDocs) {
      if (k.name.toLowerCase().trim() == n) return k;
    }
    return null;
  }

  String _maskMobileNumber(String? mobile) {
    if (mobile == null || mobile.isEmpty) return '';
    if (mobile.length <= 4) return '*' * mobile.length;
    final visibleDigits = 2;
    final start = mobile.substring(0, visibleDigits);
    final end = mobile.substring(mobile.length - visibleDigits);
    final masked = '*' * (mobile.length - (2 * visibleDigits));
    return '$start$masked$end';
  }

  String _maskMobile(String? number) {
    if (number == null || number.length != 10) return number ?? '';
    return '${number.substring(0, 2)}******${number.substring(8)}';
  }

  // String _maskAadhar(String? number) {
  //   if (number == null || number.length != 12) return number ?? '';
  //   return '${number.substring(0, 2)}XX-XXXX-XX${number.substring(10)}';
  // }

  String _maskPAN(String? number) {
    if (number == null || number.length != 10) return number ?? '';
    return '${number.substring(0, 2)}XXXXXX${number.substring(8)}';
  }

  String _maskVoterId(String? number) {
    if (number == null || number.length < 6) return number ?? '';
    return '${number.substring(0, 2)}XXXXXX${number.substring(number.length - 2)}';
  }

  String _maskDrivingLicense(String? number) {
    if (number == null || number.length < 8) return number ?? '';
    return '${number.substring(0, 2)}XXXXXX${number.substring(number.length - 4)}';
  }

  String _maskKYCByCode(String? code, String? number) {
    switch ((code ?? '').toUpperCase()) {
      // case 'AADHAAR':
      //   return _maskAadhar(number);
      case 'PAN':
        return _maskPAN(number);
      case 'VOTER':
        return _maskVoterId(number);
      case 'DL':
        return _maskDrivingLicense(number);
      default:
        return number ?? '';
    }
  }

  bool _isMasked(String? s) => s?.contains(RegExp(r'[*xX]')) ?? false;

  String _digitsOnly(String? s) => s?.replaceAll(RegExp(r'\D'), '') ?? '';

  String _removeMaskKeepAlnum(String? s) =>
      s?.replaceAll(RegExp(r'[*xX\s-]'), '').toUpperCase() ?? '';

  String phoneForApi(String? maskedText, String? raw) =>
      _isMasked(maskedText) ? (raw ?? '') : _digitsOnly(maskedText);

  String kycForApi({
    required String? maskedText,
    required String? raw,
    required String? docType,
  }) {
    if (_isMasked(maskedText)) return raw ?? '';
    final t = (maskedText ?? '').toUpperCase();
    if ((docType ?? '').toLowerCase().contains('aadhaar')) {
      return _digitsOnly(t);
    }
    return _removeMaskKeepAlnum(t);
  }

  void _applyKycBySelection() {
    final k = _findKycById(_kycDocumentId);
    if (k == null) {
      _rawKycNumber = null;
      _kycNumberController.clear();
      return;
    }
    switch (k.code.toUpperCase()) {
      case 'PAN':
        _rawKycNumber = _rawPan;
        break;
      case 'VOTER':
        _rawKycNumber = _rawVoterId;
        break;
      case 'DL':
        _rawKycNumber = _rawDrivingLicense;
        break;
      case 'AADHAAR':
        // _rawKycNumber = _rawAadhaar;
        break;
    }
    _kycNumberController.text = _maskKYCByCode(k.code, _rawKycNumber);
  }

  Future<void> fetchLoanTypes() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null) {
      return;
    }
    try {
      final response = await client.get(
        Uri.parse(ApiConstants.getProductTypes),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> decoded = jsonDecode(response.body);
        final List<dynamic> data = decoded['data'] ?? [];

        setState(() {
          loanTypes = data.map((e) => e['name'].toString()).toList();
          loanTypeMap = {for (var e in data) e['name'].toString(): e['id']};
        });
      } else {
        throw Exception('Failed to load loan types');
      }
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> fetchNatureOfBusinesses() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null) {
      return;
    }

    try {
      final response = await client.get(
        Uri.parse(ApiConstants.getNatureOfBusinesses),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> decoded = jsonDecode(response.body);
        final List<dynamic> data = decoded['data'] ?? [];
        setState(() {
          businessNatures = data
              .map((e) => BusinessNature.fromJson(e))
              .toList();
        });
      } else {
        throw Exception('Failed to load nature-of-businesses');
      }
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> submitPersonalDetails({int? enquiryId}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Authentication token missing'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    Map<String, int> occupationTypeMap = {'Salaried': 1, 'Self-employed': 2};

    if (!occupationTypeMap.containsKey(selectedOccupationType)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a valid Occupation'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final url = Uri.parse(ApiConstants.postLeadEnquiry);

    final selKyc = _findKycById(_kycDocumentId);

    final Map<String, dynamic> payload = {
      "name": customerType == 'New Customer'
          ? _customerNameController.text.trim()
          : _existingcustomerNameController.text.trim(),

      "mobile_number": customerType == 'New Customer'
          ? _digitsOnly(_mobileController.text)
          : phoneForApi(_existingmobileController.text, _rawExistingMobile),

      "lan_number": customerType == 'Existing Customer'
          ? _lanController.text.trim()
          : null,

      "occupation": occupationTypeMap[selectedOccupationType],
      "employer_name": _employeeNameController.text.trim(),
      "number_of_years_service":
          int.tryParse(_noofyearsinserviceController.text) ?? 0,

      "official_contact_number": phoneForApi(
        _officialContactController.text,
        _rawOfficialContact,
      ),

      "nature_of_service": _natureOfServiceController.text.trim(),
      "monthly_income": _monthlyincomeController.text.trim(),

      "business_name": _businessNameController.text.trim(),
      "business_place": _businessPlaceController.text.trim(),

      "business_contact_number": phoneForApi(
        _businessContactController.text,
        _rawBusinessContact,
      ),

      "nature_of_business": selectedBusinessNatureId,
      "income": _incomeController.text.trim(),

      "interested": _interested == 'Yes',
      "kyc_collected": _kycCollected == 'Yes',

      "kyc_document": _kycDocumentId,

      "kyc_number": kycForApi(
        maskedText: _kycNumberController.text,
        raw: _rawKycNumber,
        docType: selKyc?.name,
      ),

      "loan_type": selectedLoanType != null
          ? loanTypeMap[selectedLoanType]
          : null,
    };

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(payload),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final int createdEnquiryId = data['data']['id'];
        final List<dynamic> enquiryAddresses =
            data['data']['enquiry_addresses'] ?? [];

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Personal details submitted successfully"),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );

        await Future.delayed(const Duration(milliseconds: 500));

        final serverMobile = data['data']['mobile_number']?.toString();
        final enteredMobileNew = _mobileController.text.trim();
        final enteredMobileExisting = _existingmobileController.text
            .replaceAll('*', '')
            .trim();

        final mobileToCarry = (serverMobile?.isNotEmpty ?? false)
            ? serverMobile!
            : (customerType == 'New Customer'
                  ? enteredMobileNew
                  : enteredMobileExisting);

        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddressPage(
              loanType: selectedLoanType!,
              enquiryId: createdEnquiryId,
              mobileNumber: mobileToCarry,
              existingAddressData: enquiryAddresses.isNotEmpty
                  ? enquiryAddresses[0]
                  : null,
            ),
          ),
        );
      } else {
        throw Exception(data['message'] ?? 'Submission failed');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  bool _isFetching = false;

  Future<void> fetchExistingCustomerData() async {
    if (_isFetching) return;
    _isFetching = true;

    T? get<T>(Map m, String k) {
      final v = m[k];
      if (v == null) return null;
      if (T == String) return v.toString() as T;
      if (T == int) return int.tryParse(v.toString()) as T?;
      if (T == double) return double.tryParse(v.toString()) as T?;
      if (T == bool) {
        final s = v.toString().toLowerCase();
        return (s == '1' || s == 'true' || s == 'yes') as T;
      }
      return v as T?;
    }

    Map<String, dynamic>? firstResultMap(dynamic data) {
      if (data is Map && data['results'] is List) {
        final list = data['results'] as List;
        if (list.isNotEmpty && list.first is Map<String, dynamic>) {
          return list.first as Map<String, dynamic>;
        }
      }
      if (data is Map<String, dynamic>) return data;
      return null;
    }

    String onlyDigits(String s) => s.replaceAll(RegExp(r'\D'), '');

    String? mapLoanTypeFromName(String? display) {
      if (display == null || display.trim().isEmpty) return null;
      final norm = display.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      for (final e in loanTypeMap.entries) {
        final keyNorm = e.key.toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9]'),
          '',
        );
        if (keyNorm == norm) return e.key;
      }
      for (final e in loanTypeMap.entries) {
        final keyNorm = e.key.toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9]'),
          '',
        );
        if (norm.contains(keyNorm) || keyNorm.contains(norm)) return e.key;
      }
      return null;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      if (token == null || token.isEmpty) {
        return;
      }

      final lan = _lanController.text.trim();
      final mobile = onlyDigits(_existingmobileController.text.trim());

      if (lan.isEmpty && mobile.isEmpty) {
        return;
      }

      final payload = <String, dynamic>{
        if (lan.isNotEmpty) 'lan_number': lan,
        if (mobile.isNotEmpty) 'mobile_number': mobile,
      };

      final response = await client.post(
        Uri.parse(ApiConstants.getExistingCustomer),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'session-key': ApiConstants.sessionkey,
        },
        body: jsonEncode(payload),
      );

      if (response.statusCode != 200) {
        return;
      }

      final decoded = jsonDecode(response.body);

      if (decoded['success'] != true) {
        return;
      }

      final data = (decoded['data'] as Map<String, dynamic>?) ?? {};
      final src = firstResultMap(data);
      if (src == null) {
        return;
      }

      final String customerName = get<String>(src, 'customer_name') ?? '';

      final String lanNumber = get<String>(src, 'loan_account') ?? '';

      final String? primaryMobile = get<String>(src, 'primary_mobile_number');
      final String? officialMobile = get<String>(src, 'primary_mobile_number');
      final String? businessMobile = get<String>(src, 'primary_mobile_number');

     
      final dynamic kycDocServer = src['kyc_document'];
      int? kycId;
      if (kycDocServer is int) {
        kycId = kycDocServer;
      } else if (kycDocServer is String) {
        final kd = _findKycByName(kycDocServer);
        if (kd != null) kycId = kd.id;
      }
      final String? kycNumber = get<String>(src, 'kyc_number');

      String? loanTypeKey;
      final int? loanTypeId = get<int>(src, 'loan_type');
      if (loanTypeId != null) {
        final entry = loanTypeMap.entries.firstWhere(
          (e) => e.value == loanTypeId,
          orElse: () => const MapEntry('', 0),
        );
        loanTypeKey = entry.key.isEmpty ? null : entry.key;
      } else {
        final displayLoan =
            get<String>(src, 'product_name') ?? get<String>(src, 'scheme_name');
        loanTypeKey = mapLoanTypeFromName(displayLoan);
      }

      String? occupationType;
      final occRaw = src['occupation'];
      if (occRaw != null) {
        occupationType = (occRaw.toString() == '1')
            ? 'Salaried'
            : 'Self-employed';
      }

      final String? employerName = get<String>(src, 'employer_name');
      final String? yearsInService = get<String>(
        src,
        'number_of_years_service',
      );
      final String? natureOfService = get<String>(src, 'nature_of_service');
      final String? monthlyIncome = get<String>(src, 'monthly_income');

      final String? businessName = get<String>(src, 'business_name');
      final String? businessPlace = get<String>(src, 'business_place');
      final String? natureOfBusiness = get<String>(src, 'nature_of_business');
      final String? income = get<String>(src, 'income');

      final bool interested = get<bool>(src, 'interested') ?? false;
      final bool kycCollected = get<bool>(src, 'kyc_collected') ?? false;

      // final String? aadhaarNo = get<String>(src, 'aadhar_no');
      final String? panNo = get<String>(src, 'pan');
      final String? voterId = get<String>(src, 'voter_id');
      final String? dlNo = get<String>(src, 'driving_license_no');

      final int savedId = get<int>(src, 'id') ?? get<int>(src, 'loan_id') ?? 0;
      Map<String, dynamic>? firstAddress;
      final addrs = src['enquiry_addresses'];
      if (addrs is List &&
          addrs.isNotEmpty &&
          addrs.first is Map<String, dynamic>) {
        firstAddress = addrs.first as Map<String, dynamic>;
      }

      setState(() {
        _rawExistingMobile = primaryMobile;
        _rawOfficialContact = officialMobile;
        _rawBusinessContact = businessMobile;
        _rawKycNumber = kycNumber;

        _existingcustomerNameController.text = customerName;
        _lanController.text = lanNumber;
        _existingmobileController.text = _maskMobileNumber(_rawExistingMobile);

        selectedLoanType = loanTypeKey;
        selectedOccupationType = occupationType;

        _employeeNameController.text = employerName ?? '';
        _noofyearsinserviceController.text = yearsInService ?? '';
        _officialContactController.text = _maskMobile(_rawOfficialContact);
        _natureOfServiceController.text = natureOfService ?? '';
        _monthlyincomeController.text = monthlyIncome ?? '';

        _businessNameController.text = businessName ?? '';
        _businessPlaceController.text = businessPlace ?? '';
        _businessContactController.text = _maskMobile(_rawBusinessContact);
        _natureOfBusinessController.text = natureOfBusiness ?? '';
        _incomeController.text = income ?? '';

        _interested = interested ? 'Yes' : 'No';
        _kycCollected = kycCollected ? 'Yes' : 'No';

        _kycDocumentId = kycId;

        _rawPan = panNo;
        _rawVoterId = voterId;
        _rawDrivingLicense = dlNo;

        savedEnquiryId = savedId;
        savedAddressData = firstAddress;

        final k = _findKycById(_kycDocumentId);
        _kycNumberController.text = _maskKYCByCode(k?.code, _rawKycNumber);
      });
      _applyKycBySelection();
    } finally {
      _isFetching = false;
    }
  }

  @override
  void initState() {
    super.initState();
    fetchLoanTypes();
    fetchNatureOfBusinesses();
    fetchExistingCustomerData();

    _lanController.addListener(() {
      if (_lanController.text.trim().length >= 6) {
        fetchExistingCustomerData();
      }
    });

    _existingmobileController.addListener(() {
      final mobile = _existingmobileController.text.trim();
      if (mobile.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(mobile)) {
        _businessContactController.text = mobile;
        _officialContactController.text = mobile;
        fetchExistingCustomerData();
      }
    });

    _mobileController.addListener(() {
      if (_mobileController.text.length == 10 &&
          RegExp(r'^[6-9]\d{9}$').hasMatch(_mobileController.text)) {
        _businessContactController.text = _mobileController.text;
        _officialContactController.text = _mobileController.text;
      }
    });
  }

  @override
  void dispose() {
    _customerNameController.dispose();
    _mobileController.dispose();
    _existingcustomerNameController.dispose();
    _existingmobileController.dispose();
    _businessNameController.dispose();
    _businessPlaceController.dispose();
    _businessContactController.dispose();
    _natureOfBusinessController.dispose();
    _incomeController.dispose();
    _employeeNameController.dispose();
    _noofyearsinserviceController.dispose();
    _officialContactController.dispose();
    _natureOfServiceController.dispose();
    _monthlyincomeController.dispose();
    _kycNumberController.dispose();
    _lanController.dispose();
    super.dispose();
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.black),
      border: const OutlineInputBorder(),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black, width: 1.5),
      ),
    );
  }

  Widget _buildCustomerTypeSelector() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: customerType == 'New Customer'
                ? const Color(0xFF0097DA)
                : Colors.grey[300],
            foregroundColor: customerType == 'New Customer'
                ? Colors.white
                : Colors.black,
          ),
          onPressed: () {
            setState(() {
              customerType = 'New Customer';
            });
          },
          child: const Text("New Customer"),
        ),
        const SizedBox(width: 10),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: customerType == 'Existing Customer'
                ? const Color(0xFF0097DA)
                : Colors.grey[300],
            foregroundColor: customerType == 'Existing Customer'
                ? Colors.white
                : Colors.black,
          ),
          onPressed: () {
            setState(() {
              customerType = 'Existing Customer';
            });
          },
          child: const Text("Existing Customer"),
        ),
      ],
    );
  }

  Widget buildCustomerNameField(TextEditingController controller) {
    return TextFormField(
      controller: controller,
      decoration: _inputDecoration('Customer Name'),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
      ],
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter customer name';
        }
        if (!RegExp(r'^[a-zA-Z\s]+$').hasMatch(value)) {
          return 'Only letters are allowed';
        }
        return null;
      },
    );
  }

  Widget buildMobileField(TextEditingController controller) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      inputFormatters: [
        LengthLimitingTextInputFormatter(10),
        FilteringTextInputFormatter.digitsOnly,
      ],
      decoration: _inputDecoration('Mobile Number'),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter mobile number';
        }
        if (value.contains('*') || value.contains('x') || value.contains('X')) {
          return null;
        }
        if (!RegExp(r'^[6-9]\d{9}$').hasMatch(value)) {
          return 'Enter valid 10-digit mobile number';
        }
        return null;
      },
    );
  }

  Widget _buildRadioGroup({
    required String title,
    required String? value,
    required void Function(String?) onChanged,
    bool showError = false,
  }) {
    final shouldShowError = showError && value == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "$title :",
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        Row(
          children: ["Yes", "No"].map((option) {
            return Expanded(
              child: RadioListTile<String>(
                title: Text(option),
                value: option,
                groupValue: value,
                onChanged: (v) {
                  onChanged(v);
                  if (_showChoiceErrors && v != null) setState(() {});
                },
              ),
            );
          }).toList(),
        ),
        if (shouldShowError)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.0),
            child: Text(
              "Please select an option",
              style: TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
      ],
    );
  }

  void _onNextPressed() async {
    final isValid = _formKey.currentState!.validate();
    _showChoiceErrors = true;

    bool showError = false;
    if (_interested == null ||
        _kycCollected == null ||
        (_kycCollected == 'Yes' &&
            (_kycDocumentId == null || _kycNumberController.text.isEmpty))) {
      showError = true;
    }

    setState(() {});

    if (!isValid || showError) return;

    if (selectedLoanType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a loan type')),
      );
      return;
    }

    if (customerType == 'New Customer') {
      await submitPersonalDetails();
      return;
    }

    if (savedEnquiryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please wait, loading customer data")),
      );
      return;
    }

    await submitPersonalDetails(enquiryId: savedEnquiryId);
    if (!mounted) return;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Personal Details",
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0097DA),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              _buildCustomerTypeSelector(),
              const SizedBox(height: 24),

              if (customerType == 'New Customer') ...[
                buildCustomerNameField(_customerNameController),
                const SizedBox(height: 16),
                buildMobileField(_mobileController),
                const SizedBox(height: 16),
              ],

              if (customerType == 'Existing Customer') ...[
                TextFormField(
                  controller: _lanController,
                  keyboardType: TextInputType.text,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(18),
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                  ],
                  decoration: _inputDecoration('LAN Number'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: Divider(color: Colors.grey.shade400)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8.0),
                      child: Text(
                        'OR',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.grey.shade400)),
                  ],
                ),
                const SizedBox(height: 12),
                buildMobileField(_existingmobileController),
                const SizedBox(height: 16),
                buildCustomerNameField(_existingcustomerNameController),
                const SizedBox(height: 16),
              ],

              DropdownButtonFormField<String>(
                value: selectedLoanType,
                isExpanded: true,
                decoration: _inputDecoration('Loan Type'),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                items: loanTypes
                    .map(
                      (type) =>
                          DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => selectedLoanType = value),
                validator: (value) =>
                    value == null ? 'Please select a loan type' : null,
              ),
              const SizedBox(height: 16),

              DropdownButtonFormField<String>(
                value: selectedOccupationType,
                isExpanded: true,
                decoration: _inputDecoration('Occupation Type'),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                items: occupationTypes
                    .map(
                      (type) =>
                          DropdownMenuItem(value: type, child: Text(type)),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() {
                    selectedOccupationType = value;
                    selectedNatureOfBusiness = null;
                    _employeeNameController.clear();
                    _noofyearsinserviceController.clear();
                    _natureOfServiceController.clear();
                    _monthlyincomeController.clear();
                    _businessNameController.clear();
                    _businessPlaceController.clear();
                    _natureOfBusinessController.clear();
                    _incomeController.clear();
                  });
                },
                validator: (value) =>
                    value == null ? 'Please select a occupation type' : null,
              ),
              const SizedBox(height: 16),

              if (selectedOccupationType == 'Self-employed') ...[
                TextFormField(
                  controller: _businessNameController,
                  decoration: _inputDecoration('Business Name'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                  ],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _businessPlaceController,
                  decoration: _inputDecoration('Business Place'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                  ],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _businessContactController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(10),
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: _inputDecoration('Business Contact Number'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter business contact number';
                    }
                    if (value.contains('*') ||
                        value.contains('x') ||
                        value.contains('X')) {
                      return null;
                    }
                    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(value)) {
                      return 'Enter valid 10-digit contact number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<int>(
                  value: selectedBusinessNatureId,
                  isExpanded: true,
                  decoration: _inputDecoration('Nature of Business'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  items: businessNatures.map((bn) {
                    return DropdownMenuItem<int>(
                      value: bn.id,
                      child: Text(bn.name),
                    );
                  }).toList(),
                  onChanged: (value) =>
                      setState(() => selectedBusinessNatureId = value),
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: _incomeController,
                  decoration: _inputDecoration(' Annually Income(Lakhs)'),
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 16),
              ] else if (selectedOccupationType == 'Salaried') ...[
                TextFormField(
                  controller: _employeeNameController,
                  decoration: _inputDecoration('Employer Name'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                  ],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _noofyearsinserviceController,
                  decoration: _inputDecoration('No. of years in Service'),
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _officialContactController,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(10),
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: _inputDecoration('Official Contact Number'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter official contact number';
                    }
                    if (value.contains('*') ||
                        value.contains('x') ||
                        value.contains('X')) {
                      return null;
                    }
                    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(value)) {
                      return 'Enter valid 10-digit contact number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _natureOfServiceController,
                  decoration: _inputDecoration('Nature of Service'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                  ],
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _monthlyincomeController,
                  decoration: _inputDecoration('Annually Income (Lakhs)'),
                  keyboardType: TextInputType.number,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 16),
              ],

              _buildRadioGroup(
                title: 'Interested',
                value: _interested,
                onChanged: (value) => setState(() => _interested = value),
                showError: _showChoiceErrors,
              ),

              _buildRadioGroup(
                title: 'KYC Collected',
                value: _kycCollected,
                onChanged: (value) {
                  setState(() {
                    _kycCollected = value;
                    if (value == "No") {
                      _kycDocumentId = null;
                      _kycNumberController.clear();
                    }
                  });
                  if (value == "Yes") _applyKycBySelection();
                },
                showError: _showChoiceErrors,
              ),
              const SizedBox(height: 16),

              if (_kycCollected == 'Yes') ...[
                DropdownButtonFormField<int>(
                  value: _kycDocumentId,
                  decoration: _inputDecoration('Select KYC Document'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  isExpanded: true,
                  items: _kycDocs
                      .map(
                        (k) => DropdownMenuItem<int>(
                          value: k.id,
                          child: Text(k.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() => _kycDocumentId = value);
                    _applyKycBySelection();
                  },
                  validator: (value) {
                    if (_kycCollected == 'Yes' && value == null) {
                      return 'Please select a KYC document';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                if (_kycDocumentId != null)
                  Builder(
                    builder: (_) {
                      final k = _findKycById(_kycDocumentId);
                      final isAadhaar = (k?.code.toUpperCase() == 'AADHAAR');
                      return TextFormField(
                        controller: _kycNumberController,
                        textCapitalization: TextCapitalization.characters,
                        keyboardType: isAadhaar
                            ? TextInputType.number
                            : TextInputType.text,
                        inputFormatters: isAadhaar
                            ? <TextInputFormatter>[
                                LengthLimitingTextInputFormatter(12),
                                FilteringTextInputFormatter.digitsOnly,
                              ]
                            : <TextInputFormatter>[
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[A-Z0-9]'),
                                ),
                              ],
                        decoration: _inputDecoration(
                          'Enter ${k?.name ?? 'KYC'} Number',
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        validator: (value) {
                          if (_kycCollected == 'Yes' &&
                              _kycDocumentId != null) {
                            final v = (value ?? '').trim();
                            if (v.isEmpty) {
                              return 'Please enter ${(k?.name ?? 'KYC').toLowerCase()} number';
                            }
                        
                            if (RegExp(r'[*xX]').hasMatch(v)) return null;

                            switch (k?.code) {
                              case 'AADHAAR':
                                final digits = v.replaceAll(RegExp(r'\D'), '');
                                if (digits.length != 12) {
                                  return 'Aadhaar must be 12 digits';
                                }
                                break;
                              case 'PAN':
                                if (!RegExp(
                                  r'^[A-Z]{5}[0-9]{4}[A-Z]$',
                                ).hasMatch(v)) {
                                  return 'PAN format: ABCDE1234F';
                                }
                                break;
                              case 'VOTER':
                                if (!RegExp(r'^[A-Z0-9]{10}$').hasMatch(v)) {
                                  return 'Voter ID format: ABC1234567';
                                }
                                break;
                              case 'DL':
                                if (!RegExp(r'^[A-Z0-9]{15,18}$').hasMatch(v)) {
                                  return 'Driving Licence example: MH1420151234567';
                                }
                                break;
                            }
                          }
                          return null;
                        },
                      );
                    },
                  ),

                const SizedBox(height: 16),
              ],

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _onNextPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0097DA),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text(
                    'Next',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
