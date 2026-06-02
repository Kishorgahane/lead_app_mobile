import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/images_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class LoanDetailsPage extends StatefulWidget {
  final String loanType;
  final int enquiryId;
  final Map<String, dynamic>? existingLoanDetails;
  final String mobileNumber;

  const LoanDetailsPage({
    super.key,
    required this.loanType,
    required this.enquiryId,
    this.existingLoanDetails,
    required this.mobileNumber,
  });

  @override
  State<LoanDetailsPage> createState() => _LoanDetailsPageState();
}

class LoanType {
  final int id;
  final String name;

  LoanType({required this.id, required this.name});

  factory LoanType.fromJson(Map<String, dynamic> json) {
    return LoanType(id: json['id'], name: json['name']);
  }
}

class LoanAmountRange {
  final int id;
  final String loanAmountFrom;
  final String loanAmountTo;

  LoanAmountRange({
    required this.id,
    required this.loanAmountFrom,
    required this.loanAmountTo,
  });

  factory LoanAmountRange.fromJson(Map<String, dynamic> json) {
    return LoanAmountRange(
      id: json['id'],
      loanAmountFrom: (json['loan_amount_from'] ?? '').toString(),
      loanAmountTo: (json['loan_amount_to'] ?? '').toString(),
    );
  }

  String get displayValue {
    if (loanAmountFrom.isEmpty && loanAmountTo.isEmpty) {
      return 'Not specified';
    } else if (loanAmountFrom.isEmpty) {
      return 'Up to $loanAmountTo';
    } else if (loanAmountTo.isEmpty) {
      return '$loanAmountFrom and above';
    } else {
      return '$loanAmountFrom to $loanAmountTo';
    }
  }
}

class PropertyType {
  final int id;
  final String name;

  PropertyType({required this.id, required this.name});

  factory PropertyType.fromJson(Map<String, dynamic> json) {
    return PropertyType(id: json['id'], name: json['name']);
  }
}

class PropertyDocument {
  final int id;
  final String name;

  PropertyDocument({required this.id, required this.name});

  factory PropertyDocument.fromJson(Map<String, dynamic> json) {
    return PropertyDocument(id: json['id'], name: json['name']);
  }
}

class _LoanDetailsPageState extends State<LoanDetailsPage> {
  final _formKey = GlobalKey<FormState>();
  int? selectedLoanTypeId;
  int? selectedLoanAmountRangeId;
  int? selectedPropertyTypeId;

  String? selectedLoanAmount;
  String? selectedPropertyType;
  String? selectedPropertyDocumentType;
  String? enquiryType;
  DateTime? selectedDate;
  String? selectedLoanRequiredOn;
  String? selectedIncomeDocument;
  bool _showEnquiryError = false;

  final TextEditingController registrationNoController =
      TextEditingController();
  final TextEditingController propertyValueController = TextEditingController();
  final TextEditingController remarkController = TextEditingController();
  final TextEditingController _propertyDocNumberController =
      TextEditingController();
  late TextEditingController _loanTypeController;
  final List<String> infoTypes = ['Income', 'Vehicle', 'Property'];
  final List<String> incomeDocument = [
    'Salary Slip',
    'ITR',
    'Banking',
    'Form16',
  ];
  List<LoanType> _loanTypes = [];
  bool _isLoadingLoanTypes = true;
  List<LoanAmountRange> _loanAmountRanges = [];
  List<PropertyType> _propertyTypes = [];
  List<PropertyDocument> _propertyDocuments = [];
  int? selectedPropertyDocumentId;
  final client = HttpService().client;
  List<String> endUseOptions = [];
  Map<String, int> endUseMap = {};
  String? selectedEndUse;
  int? selectedEndUseId;
  bool _isLoadingEndUse = true;

  @override
  void initState() {
    super.initState();

    _loanTypeController = TextEditingController(text: widget.loanType);

    fetchLoanTypes().then((_) async {
      await prefillLoanTypeFromExistingData(mobile: widget.mobileNumber);
    });

    fetchLoanAmountRanges();
    fetchPropertyTypes();
    fetchPropertyDocuments();
    fetchEndUsers();
  }

  Future<void> fetchPropertyDocuments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      if (token == null) throw Exception('Authentication token not found');

      final response = await client.get(
        Uri.parse(ApiConstants.propertyDocuments),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List docs = decoded['results'] ?? [];
        setState(() {
          _propertyDocuments = docs
              .map((e) => PropertyDocument.fromJson(e))
              .toList();
        });
      } else {
        throw Exception('Failed to load property documents');
      }
    } catch (e) {
      setState(() {});
    }
  }

  Future<void> fetchLoanTypes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final response = await client.get(
        Uri.parse(ApiConstants.getProductTypes),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final dynamic decoded = jsonDecode(response.body);
        final List<dynamic> jsonList =
            decoded is Map<String, dynamic> && decoded.containsKey('data')
            ? decoded['data']
            : decoded;

        List<LoanType> fetchedLoanTypes = jsonList
            .map((e) => LoanType.fromJson(e))
            .toList();
        if (_loanTypeController.text.isNotEmpty) {
          final match = fetchedLoanTypes.firstWhere(
            (type) =>
                type.name.toLowerCase().trim() ==
                _loanTypeController.text.toLowerCase().trim(),
            orElse: () => LoanType(id: -1, name: ''),
          );
          if (match.id != -1) {
          } else {}
        }
        setState(() {
          _loanTypes = fetchedLoanTypes;
          _isLoadingLoanTypes = false;

          if (!_loanTypes.any(
            (type) => type.name == _loanTypeController.text,
          )) {
            _loanTypeController.clear();
            selectedLoanTypeId = null;
          } else {
            final selected = _loanTypes.firstWhere(
              (type) => type.name == _loanTypeController.text,
            );
            selectedLoanTypeId = selected.id;
          }
        });
      } else {
        throw Exception('Failed to load loan types');
      }
    } catch (e) {
      setState(() {
        _isLoadingLoanTypes = false;
      });
    }
  }

  Future<void> fetchLoanAmountRanges() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final response = await client.get(
        Uri.parse(ApiConstants.loanAmountRanges),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonMap = jsonDecode(response.body);

        final List<dynamic> jsonList = jsonMap['data'];

        setState(() {
          _loanAmountRanges = jsonList
              .map((e) => LoanAmountRange.fromJson(e))
              .toList();
        });
      } else {
        throw Exception('Failed to load loan amount ranges');
      }
    } catch (e) {
      setState(() {});
    }
  }

  Future<void> fetchPropertyTypes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      if (token == null) {
        throw Exception('Authentication token not found');
      }

      final response = await client.get(
        Uri.parse(ApiConstants.propertyTypes),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> jsonMap = jsonDecode(response.body);
        final List<dynamic> jsonList = jsonMap['data'];

        setState(() {
          _propertyTypes = jsonList
              .map((e) => PropertyType.fromJson(e))
              .toList();
        });
      } else {
        throw Exception('Failed to load property types');
      }
    } catch (e) {
      setState(() {});
    }
  }

  Future<void> fetchEndUsers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) throw Exception('Authentication token not found');

      final response = await client.get(
        Uri.parse(ApiConstants.getEndUsers),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        final List list = decoded is List
            ? decoded
            : (decoded is Map<String, dynamic>)
            ? (decoded['data'] ??
                  decoded['results'] ??
                  decoded['end_users'] ??
                  [])
            : [];

        final options = <String>[];
        final map = <String, int>{};
        for (final item in list) {
          if (item is Map) {
            final id = (item['id'] as num?)?.toInt();
            final label =
                (item['name'] ??
                        item['value'] ??
                        item['title'] ??
                        item['end_user'] ??
                        '')
                    .toString()
                    .trim();
            if (id != null && label.isNotEmpty) {
              options.add(label);
              map[label] = id;
            }
          }
        }
        setState(() {
          endUseOptions = options;
          endUseMap = map;
          _isLoadingEndUse = false;
        });
      } else {
        throw Exception('Failed to load end users');
      }
    } catch (e) {
      setState(() => _isLoadingEndUse = false);
    }
  }

  Future<void> submitLoanDetails() async {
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
    const Map<String, String> loanRequiredOnMap = {
      'Income': '1',
      'Vehicle': '2',
      'Property': '3',
    };

    const Map<String, int> enquiryTypeMap = {'Hot': 1, 'Cold': 2};

    final loanRequiredOnApi = selectedLoanRequiredOn != null
        ? loanRequiredOnMap[selectedLoanRequiredOn!]
        : null;

    final enquiryTypeApi = enquiryType != null
        ? enquiryTypeMap[enquiryType!]
        : null;

    final body = {
      "loan_amount_range": selectedLoanAmountRangeId,
      "loan_type": selectedLoanTypeId,
      "property_type": selectedPropertyTypeId,
      "property_document_type": selectedPropertyDocumentId,
      "property_document_number":
          _propertyDocNumberController.text.trim().isEmpty
          ? null
          : _propertyDocNumberController.text.trim(),
      "property_value": propertyValueController.text.trim().isEmpty
          ? null
          : propertyValueController.text.trim(),
      "loan_required_on": loanRequiredOnApi,
      "vehicle_registration_number":
          registrationNoController.text.trim().isEmpty
          ? null
          : registrationNoController.text.trim(),
      "income_document": selectedIncomeDocument,
      "followup_pickup_date": selectedDate != null
          ? DateFormat('yyyy-MM-dd').format(selectedDate!)
          : null,
      "end_user": selectedEndUseId,
      "enquiry_type": enquiryTypeApi,
      "remark": remarkController.text.trim().isEmpty
          ? null
          : remarkController.text.trim(),
      "enquiry": widget.enquiryId,
    };

    body.removeWhere((key, value) => value == null);

    final url = Uri.parse(ApiConstants.submitLoanDetails(widget.enquiryId));
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    try {
      final response = await client.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );
      if (!mounted) return;

      if (response.statusCode == 200 || response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Loan details submitted successfully"),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ImagesPage(
              enquiryId: widget.enquiryId,
              mobileNumber: widget.mobileNumber,
            ),
          ),
        );
      } else {
        final error = jsonDecode(response.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error['message'] ?? 'Failed to save loan details'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Something went wrong. Please try again.'),
        ),
      );
    }
  }

  Future<void> prefillLoanTypeFromExistingData({
    String? mobile,
    String? lan,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null || token.isEmpty) {
        return;
      }

      Map<String, dynamic> payload = {};
      String digitsOnly(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');
      if ((lan ?? '').trim().isNotEmpty) {
        payload['lan_number'] = lan!.trim();
      } else if ((mobile ?? '').trim().isNotEmpty) {
        payload['mobile_number'] = digitsOnly(mobile);
      } else {
        return;
      }

      final resp = await client.post(
        Uri.parse(ApiConstants.getExistingCustomer),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'session-key': ApiConstants.sessionkey,
        },
        body: jsonEncode(payload),
      );
      if (resp.statusCode != 200) return;

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      if (decoded['success'] != true) return;

      final data = (decoded['data'] as Map<String, dynamic>?) ?? {};
      final results = (data['results'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (results.isEmpty) {
        return;
      }

      DateTime? parseDate(String? s) =>
          (s == null || s.isEmpty) ? null : DateTime.tryParse(s);
      Map<String, dynamic> best = results.first;
      final active = results
          .where((m) => (m['loan_status']?.toString() ?? '') == 'A')
          .toList();
      if (active.isNotEmpty) {
        best = active.first;
      } else {
        results.sort((a, b) {
          final da =
              parseDate(a['disbursal_date']?.toString()) ?? DateTime(1900);
          final db =
              parseDate(b['disbursal_date']?.toString()) ?? DateTime(1900);
          return db.compareTo(da);
        });
        best = results.first;
      }

      final rawProductName = best['product_name']?.toString();
      final rawSchemeName = best['scheme_name']?.toString();
      final rawProductCode = best['product_code']?.toString();

      String norm(String? s) =>
          (s ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

      final targetNorms = <String>{
        norm(rawProductName),
        norm(rawSchemeName),
        norm(rawProductCode),
      }..removeWhere((s) => s.isEmpty);

      if (_loanTypes.isEmpty) {
        return;
      }

      LoanType? matched;
      for (final lt in _loanTypes) {
        final ltNorm = norm(lt.name);
        if (targetNorms.contains(ltNorm)) {
          matched = lt;
          break;
        }
        if (targetNorms.any((t) => ltNorm.contains(t) || t.contains(ltNorm))) {
          matched ??= lt;
        }
      }

      if (matched == null) {
        return;
      }

      if (!mounted) return;
      setState(() {
        _loanTypeController.text = matched!.name;
        selectedLoanTypeId = matched.id;

        selectedPropertyType = null;
        selectedPropertyTypeId = null;
        selectedLoanRequiredOn = null;
        selectedIncomeDocument = null;
      });

      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> saveFollowUpEntry(
    String name,
    String phone,
    DateTime followUpDate,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    const String key = 'follow_up_list';

    final String formattedDate = DateFormat('yyyy-MM-dd').format(followUpDate);

    List<String> existingData = prefs.getStringList(key) ?? [];

    List<Map<String, dynamic>> parsedEntries = existingData
        .map((e) => jsonDecode(e) as Map<String, dynamic>)
        .toList();

    parsedEntries.removeWhere(
      (entry) => entry['phone'] == phone && entry['date'] == formattedDate,
    );

    final Map<String, dynamic> newEntry = {
      'name': name,
      'phone': phone,
      'status': 'Active',
      'date': formattedDate,
    };

    parsedEntries.add(newEntry);

    final List<String> updatedData = parsedEntries
        .map((e) => jsonEncode(e))
        .toList();
    await prefs.setStringList(key, updatedData);
  }

  bool isSecuredType() {
    final type = _loanTypeController.text.toLowerCase();
    return type.contains('secured msme') || type.contains('lap');
  }

  bool isUnsecuredType() {
    final type = _loanTypeController.text.toLowerCase();
    return type.contains('pl unsecured') ||
        type.contains('refinance - tw') ||
        type.contains('two wheeler');
  }

  @override
  void dispose() {
    _loanTypeController.dispose();
    _propertyDocNumberController.dispose();
    registrationNoController.dispose();
    super.dispose();
  }

  InputDecoration getBlackBorderInputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.black),
      border: const OutlineInputBorder(),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black, width: 1.0),
      ),
    );
  }

  void _onNextPressed() {
    final isValid = _formKey.currentState!.validate();

    setState(() => _showEnquiryError = true);

    if (!isValid || enquiryType == null) return;

    submitLoanDetails();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Details Page'),
        backgroundColor: const Color(0xFF0097DA),
        foregroundColor: Colors.white,
      ),
      body: _isLoadingLoanTypes
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      value:
                          _loanTypes.any(
                            (type) => type.name == _loanTypeController.text,
                          )
                          ? _loanTypeController.text
                          : null,
                      decoration: getBlackBorderInputDecoration('Loan Type'),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      items: _loanTypes.map((loanType) {
                        return DropdownMenuItem(
                          value: loanType.name,
                          child: Text(loanType.name),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          _loanTypeController.text = value!;
                          final selectedLoan = _loanTypes.firstWhere(
                            (type) => type.name == value,
                          );
                          selectedLoanTypeId = selectedLoan.id;

                          selectedPropertyType = null;
                          selectedPropertyTypeId = null;
                          selectedLoanRequiredOn = null;
                          selectedIncomeDocument = null;
                        });
                      },
                      validator: (value) => value == null || value.isEmpty
                          ? 'Please select loan type'
                          : null,
                    ),

                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      value: selectedLoanAmount,
                      isExpanded: true,
                      decoration: getBlackBorderInputDecoration('Loan Amount'),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      items: _loanAmountRanges.map((range) {
                        return DropdownMenuItem(
                          value: range.displayValue,
                          child: Text(range.displayValue),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          selectedLoanAmount = value;
                          final selectedAmount = _loanAmountRanges.firstWhere(
                            (range) => range.displayValue == value,
                          );
                          selectedLoanAmountRangeId = selectedAmount.id;
                        });
                      },
                      validator: (value) => value == null || value.isEmpty
                          ? 'Please select loan amount'
                          : null,
                    ),

                    const SizedBox(height: 16),

                    if (isSecuredType()) ...[
                      DropdownButtonFormField<String>(
                        value: selectedPropertyType,
                        isExpanded: true,
                        decoration: getBlackBorderInputDecoration(
                          'Property Type',
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: _propertyTypes.map((type) {
                          return DropdownMenuItem(
                            value: type.name,
                            child: Text(type.name),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedPropertyType = value;
                            final selectedProperty = _propertyTypes.firstWhere(
                              (type) => type.name == value,
                            );
                            selectedPropertyTypeId = selectedProperty.id;
                          });
                        },
                        validator: (value) => value == null
                            ? 'Please select property type'
                            : null,
                      ),

                      const SizedBox(height: 16),

                      DropdownButtonFormField<String>(
                        value:
                            _propertyDocuments.any(
                              (d) => d.name == selectedPropertyDocumentType,
                            )
                            ? selectedPropertyDocumentType
                            : null,
                        isExpanded: true,
                        decoration: getBlackBorderInputDecoration(
                          'Property Document',
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: _propertyDocuments.map((doc) {
                          return DropdownMenuItem(
                            value: doc.name,
                            child: Text(doc.name),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedPropertyDocumentType = value;
                            selectedPropertyDocumentId = _propertyDocuments
                                .firstWhere((d) => d.name == value)
                                .id;
                            _propertyDocNumberController.clear();
                          });
                        },
                        validator: (value) => value == null
                            ? 'Please select a property document'
                            : null,
                      ),

                      if (selectedPropertyDocumentType != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _propertyDocNumberController,
                              textCapitalization: TextCapitalization.characters,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(
                                    r'[a-zA-Z0-9@#&()_+\-=\[\]{};:"\\|,.<>\/? ]',
                                  ),
                                ),
                              ],
                              decoration: getBlackBorderInputDecoration(
                                'Enter ${selectedPropertyDocumentType!} Number',
                              ),
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                            ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: propertyValueController,
                        decoration: getBlackBorderInputDecoration(
                          'Property Value (Lakhs)',
                        ),
                        keyboardType: TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'^\d*\.?\d{0,2}'),
                          ),
                        ],
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter property value';
                          }
                          if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value)) {
                            return 'Enter a valid amount (e.g. 12.5 or 100)';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (isUnsecuredType()) ...[
                      DropdownButtonFormField<String>(
                        value: selectedLoanRequiredOn,
                        isExpanded: true,
                        decoration: getBlackBorderInputDecoration(
                          'Loan Required On',
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: infoTypes.map((type) {
                          return DropdownMenuItem(
                            value: type,
                            child: Text(type),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedLoanRequiredOn = value;
                            registrationNoController.clear();
                          });
                        },
                        validator: (value) => value == null
                            ? 'Please select loan required'
                            : null,
                      ),

                      const SizedBox(height: 16),

                      if (selectedLoanRequiredOn == 'Vehicle') ...[
                        TextFormField(
                          controller: registrationNoController,
                          textCapitalization: TextCapitalization.characters,
                          autovalidateMode: AutovalidateMode.onUserInteraction,

                          decoration: getBlackBorderInputDecoration(
                            'Vehicle Registration No',
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[A-Za-z0-9]'),
                            ),
                          ],
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Please enter vehicle registration number';
                            }
                            final RegExp regExp = RegExp(r'^[A-Za-z0-9]+$');
                            if (!regExp.hasMatch(value.trim())) {
                              return 'Only letters and digits allowed';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 12),

                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {},
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0097DA),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(25),
                                  ),
                                ),
                                child: const Text(
                                  "Verify",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () {},
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0097DA),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(25),
                                  ),
                                ),
                                child: const Text(
                                  "View Details",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],

                      DropdownButtonFormField<String>(
                        value: selectedIncomeDocument,
                        isExpanded: true,
                        decoration: getBlackBorderInputDecoration(
                          'Income Documents',
                        ),
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        items: incomeDocument.map((amount) {
                          return DropdownMenuItem(
                            value: amount,
                            child: Text(amount),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            selectedIncomeDocument = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    FormField<DateTime>(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (value) {
                        if (selectedDate == null) {
                          return 'Please select a follow-up pickup date';
                        }
                        return null;
                      },
                      builder: (FormFieldState<DateTime> state) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: selectedDate ?? DateTime.now(),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime(2101),
                                );
                                if (picked != null) {
                                  setState(() {
                                    selectedDate = picked;
                                  });
                                  state.didChange(picked);
                                }
                              },
                              child: InputDecorator(
                                decoration: getBlackBorderInputDecoration(
                                  'Follow-up Pickup Date',
                                ).copyWith(errorText: state.errorText),
                                child: Text(
                                  selectedDate == null
                                      ? 'Select Date'
                                      : DateFormat(
                                          'yyyy-MM-dd',
                                        ).format(selectedDate!),
                                  style: selectedDate == null
                                      ? TextStyle(color: Colors.grey.shade600)
                                      : const TextStyle(color: Colors.black),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),

                    DropdownButtonFormField<int>(
                      value: selectedEndUseId,
                      isExpanded: true,
                      decoration: getBlackBorderInputDecoration('End Use'),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      items: endUseOptions
                          .map((label) {
                            final id = endUseMap[label];
                            if (id == null) return null;
                            return DropdownMenuItem<int>(
                              value: id,
                              child: Text(label),
                            );
                          })
                          .whereType<DropdownMenuItem<int>>()
                          .toList(),
                      onChanged: _isLoadingEndUse
                          ? null
                          : (id) {
                              setState(() {
                                selectedEndUseId = id;
                              });
                            },
                      validator: (id) =>
                          id == null ? 'Please select end use' : null,
                    ),

                    const SizedBox(height: 16),

                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        "Enquiry Type:",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text("Hot"),
                            value: "Hot",
                            groupValue: enquiryType,
                            onChanged: (value) {
                              setState(() {
                                enquiryType = value;
                                if (_showEnquiryError && value != null) {}
                              });
                            },
                          ),
                        ),
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text("Cold"),
                            value: "Cold",
                            groupValue: enquiryType,
                            onChanged: (value) {
                              setState(() {
                                enquiryType = value;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_showEnquiryError && enquiryType == null)
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: EdgeInsets.only(left: 12.0, top: 4),
                          child: Text(
                            'Please select enquiry type',
                            style: TextStyle(color: Colors.red, fontSize: 12),
                          ),
                        ),
                      ),

                    const SizedBox(height: 16),
                    TextFormField(
                      controller: remarkController,
                      maxLines: 2,
                      decoration: getBlackBorderInputDecoration('Remark'),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[a-zA-Z0-9\s.,;:/\-]'),
                        ),
                      ],
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter remark';
                        }
                        if (!RegExp(
                          r'^[a-zA-Z0-9\s.,;:/\-]+$',
                        ).hasMatch(value)) {
                          return 'Only letters, numbers, spaces, and . , ; : / - allowed';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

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
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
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
