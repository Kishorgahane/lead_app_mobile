import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/verification_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AddressPage extends StatefulWidget {
  final String loanType;
  final int enquiryId;
  final Map<String, dynamic>? existingAddressData;
  final Map<String, dynamic>? fullEnquiryData;
  final String mobileNumber;

  const AddressPage({
    super.key,
    required this.loanType,
    required this.enquiryId,
    this.existingAddressData,
    this.fullEnquiryData,
    required this.mobileNumber,
  });

  @override
  State<AddressPage> createState() => _AddressPageState();
}

String onlyDigits(String s) => s.replaceAll(RegExp(r'\D'), '');

bool strEq(String? a, String? b) =>
    (a ?? '').trim().toUpperCase() == (b ?? '').trim().toUpperCase();

class AddrBlock {
  final String? addr, city, district, state, zipcode;
  const AddrBlock({
    this.addr,
    this.city,
    this.district,
    this.state,
    this.zipcode,
  });
}

bool _hasValue(String? s) => (s ?? '').trim().isNotEmpty;

bool _blockHasMeaningful(AddrBlock b) =>
    _hasValue(b.addr) ||
    _hasValue(b.city) ||
    _hasValue(b.district) ||
    _hasValue(b.state) ||
    _hasValue(b.zipcode);

AddrBlock _mergeBlocks({AddrBlock? pref, AddrBlock? fallback}) => AddrBlock(
  addr: _hasValue(pref?.addr) ? pref!.addr : fallback?.addr,
  city: _hasValue(pref?.city) ? pref!.city : fallback?.city,
  district: _hasValue(pref?.district) ? pref!.district : fallback?.district,
  state: _hasValue(pref?.state) ? pref!.state : fallback?.state,
  zipcode: _hasValue(pref?.zipcode) ? pref!.zipcode : fallback?.zipcode,
);

AddrBlock residentialFrom(Map<String, dynamic> m) => AddrBlock(
  addr: m['residential_address']?.toString(),
  city: m['residential_city']?.toString(),
  district: (m['residential_district'] ?? m['residential_taluka'])?.toString(),
  state: m['residential_state']?.toString(),
  zipcode: m['residential_zipcode']?.toString(),
);

AddrBlock permanentFrom(Map<String, dynamic> m) => AddrBlock(
  addr: m['permanent_address']?.toString(),
  city: m['permanent_city']?.toString(),
  district: (m['permanent_district'] ?? m['permanent_taluka'])?.toString(),
  state: m['permanent_state']?.toString(),
  zipcode: m['permanent_zipcode']?.toString(),
);

class _AddressPageState extends State<AddressPage> {
  final _formKey = GlobalKey<FormState>();

  TextEditingController addressController = TextEditingController();
  final TextEditingController pincodeController = TextEditingController();
  final TextEditingController latitudeController = TextEditingController();
  final TextEditingController longitudeController = TextEditingController();

  final TextEditingController differentAddressController =
      TextEditingController();
  final TextEditingController differentPincodeController =
      TextEditingController();
  final TextEditingController differentLatitudeController =
      TextEditingController();
  final TextEditingController differentLongitudeController =
      TextEditingController();
  Map<String, dynamic>? existingLoanDetailsData;

  String? premisesType;
  String? premisesStatus;
  String? selectedState;
  String? selectedDistrict;
  String? selectedArea;
  List<String> areaList = [];

  String? differentPremisesType;
  String? differentPremisesStatus;
  String? differentSelectedState;
  String? differentSelectedDistrict;
  String? differentSelectedArea;
  List<String> differentAreaList = [];
  final client = HttpService().client;

  bool useDifferentAddress = false;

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

  Future<void> _prefillFromExistingApi() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null || token.isEmpty) {
        return;
      }

      final mob = onlyDigits(widget.mobileNumber);
      if (mob.isEmpty) {
        return;
      }

      final resp = await client.post(
        Uri.parse(ApiConstants.getExistingCustomer),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'session-key': ApiConstants.sessionkey,
        },
        body: jsonEncode({'mobile_number': mob}),
      );

      if (resp.statusCode != 200) {
        return;
      }

      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      if (decoded['success'] != true) {
        return;
      }

      final data = decoded['data'] as Map<String, dynamic>? ?? {};
      final results =
          (data['results'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          [];
      if (results.isEmpty) {
        return;
      }

      final m = results.first;
      final res = residentialFrom(m);
      final perm = permanentFrom(m);

      setState(() {
        addressController.text = (res.addr ?? '').trim();
        pincodeController.text = (res.zipcode ?? '').trim();
        selectedState = res.state;
        selectedDistrict = res.district;

        final permanentHasData = _blockHasMeaningful(perm);
        useDifferentAddress = permanentHasData;

        if (useDifferentAddress) {
          final mergedPerm = _mergeBlocks(pref: perm, fallback: res);

          differentAddressController.text = (mergedPerm.addr ?? '').trim();
          differentPincodeController.text = (mergedPerm.zipcode ?? '').trim();
          differentSelectedState = mergedPerm.state;
          differentSelectedDistrict = mergedPerm.district;
        } else {
          differentAddressController.clear();
          differentPincodeController.clear();
          differentSelectedState = null;
          differentSelectedDistrict = null;
          differentSelectedArea = null;
          differentAreaList = [];
        }
      });

      if (pincodeController.text.length == 6) {
        await fetchCoordinatesFromPincode(pincodeController.text);
        final targetCity = _hasValue(res.city) ? res.city! : '';
        if (targetCity.isNotEmpty) {
          final match = areaList.firstWhere(
            (a) => a.toUpperCase() == targetCity.toUpperCase(),
            orElse: () => '',
          );
          if (match.isNotEmpty) setState(() => selectedArea = match);
        }
      }

      if (useDifferentAddress && differentPincodeController.text.length == 6) {
        await fetchCoordinatesFromPincode(
          differentPincodeController.text,
          forDifferentAddress: true,
        );
        final permCity = _hasValue(perm.city) ? perm.city! : (res.city ?? '');
        if (permCity.isNotEmpty) {
          final match = differentAreaList.firstWhere(
            (a) => a.toUpperCase() == permCity.toUpperCase(),
            orElse: () => '',
          );
          if (match.isNotEmpty) setState(() => differentSelectedArea = match);
        }
      }
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> submitAddressDetails() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token == null) {
      showError('Authentication token not found');
      return;
    }

    final url = Uri.parse(ApiConstants.address(widget.enquiryId));

    final Map<String, dynamic> payload = {
      "premises_type": premisesType,
      "premises_status": premisesStatus,
      "address": addressController.text.trim(),
      "pincode": pincodeController.text.trim(),
      "latitude": latitudeController.text.trim(),
      "longitude": longitudeController.text.trim(),
      "state": selectedState,
      "district": selectedDistrict,
      "area": selectedArea,
      "use_different_address": useDifferentAddress,
      "different_premises_type": useDifferentAddress
          ? differentPremisesType
          : null,
      "different_premises_status": useDifferentAddress
          ? differentPremisesStatus
          : null,
      "different_address": useDifferentAddress
          ? differentAddressController.text.trim()
          : null,
      "different_pincode": useDifferentAddress
          ? differentPincodeController.text.trim()
          : null,
      "different_latitude": useDifferentAddress
          ? differentLatitudeController.text.trim()
          : null,
      "different_longitude": useDifferentAddress
          ? differentLongitudeController.text.trim()
          : null,
      "different_state": useDifferentAddress ? differentSelectedState : null,
      "different_district": useDifferentAddress
          ? differentSelectedDistrict
          : null,
      "different_area": useDifferentAddress ? differentSelectedArea : null,
    };

    try {
      final response = await client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(payload),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 201 || response.statusCode == 200) {
        final loanDetailsList = data['data']['enquiry_loan_details'] ?? [];
        existingLoanDetailsData = loanDetailsList.isNotEmpty
            ? loanDetailsList[0]
            : null;

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Address submitted successfully'),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );

        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VerificationPage(
              enquiryId: widget.enquiryId,
              mobileNumber: widget.mobileNumber,
              loanType: widget.loanType,
            ),
          ),
        );
      } else {
        showError('⛔ Error: ${data['message'] ?? 'Submission failed'}');
      }
    } catch (e) {
      showError('⛔ Error: $e');
    }
  }

  @override
  void initState() {
    super.initState();

    if (widget.existingAddressData != null) {
      final a = widget.existingAddressData!;

      setState(() {
        addressController.text = (a['address'] ?? '').toString();
        pincodeController.text = (a['pincode'] ?? '').toString();
        latitudeController.text = (a['latitude'] ?? '').toString();
        longitudeController.text = (a['longitude'] ?? '').toString();

        selectedState = (a['state'] ?? '').toString().isEmpty
            ? null
            : a['state'].toString();
        selectedDistrict = (a['district'] ?? '').toString().isEmpty
            ? null
            : a['district'].toString();
      });

      if (pincodeController.text.length == 6) {
        fetchCoordinatesFromPincode(pincodeController.text).then((_) {
          final area = (a['area'] ?? '').toString();
          if (area.isNotEmpty) {
            final match = areaList.firstWhere(
              (x) => x.toUpperCase() == area.toUpperCase(),
              orElse: () => '',
            );
            if (match.isNotEmpty) setState(() => selectedArea = match);
          }
        });
      }
      _prefillFromExistingApi();
    } else {
      _prefillFromExistingApi();
    }
  }

  Future<void> fetchCoordinatesFromPincode(
    String pincode, {
    bool forDifferentAddress = false,
  }) async {
    if (pincode.isEmpty || pincode.length != 6) {
      return;
    }

    final geoUrl = Uri.parse(
      ApiConstants.getGeoCoordinates(pincode, ApiConstants.geoApiKey),
    );

    final postOfficeUrl = Uri.parse(ApiConstants.getPostalInfo(pincode));

    print("Geo URL: $geoUrl");
    print("Pincode URL: $postOfficeUrl");

    try {
      // ================= GEO API =================
      print("STEP 1 - GEO API CALL");

      final geoResponse = await client.get(geoUrl);

      print("STEP 2 - GEO RESPONSE");
      print("Geo Status Code: ${geoResponse.statusCode}");

      if (geoResponse.statusCode == 200) {
        final geoData = jsonDecode(geoResponse.body);

        final results = geoData['results'];

        if (results != null && results.isNotEmpty) {
          final geometry = results[0]['geometry'];

          final lat = geometry['lat'].toString();
          final lng = geometry['lng'].toString();

          if (forDifferentAddress) {
            differentLatitudeController.text = lat;
            differentLongitudeController.text = lng;
          } else {
            latitudeController.text = lat;
            longitudeController.text = lng;
          }
        }
      }

      // ================= PINCODE API =================
      print("STEP 3 - PINCODE API CALL");

      final postalResponse = await client.post(
        postOfficeUrl,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({"pincode": pincode}),
      );

      print("STEP 4 - PINCODE RESPONSE");
      print("Pincode Status Code: ${postalResponse.statusCode}");
      print("Pincode Response Body: ${postalResponse.body}");

      if (postalResponse.statusCode == 200) {
        final postalData = jsonDecode(postalResponse.body);

        // YOUR API RETURNS "data"
        final List<dynamic> postOffices = postalData['data'];

        if (postOffices.isNotEmpty) {
          final firstOffice = postOffices[0];

          setState(() {
            if (forDifferentAddress) {
              // STATE
              differentSelectedState = firstOffice['statename'] ?? '';

              // DISTRICT
              differentSelectedDistrict = firstOffice['district'] ?? '';

              // AREA LIST
              differentAreaList = postOffices
                  .map<String>((e) => e['officename'].toString())
                  .toSet()
                  .toList();

              // DEFAULT AREA
              differentSelectedArea = differentAreaList.first;
            } else {
              // STATE
              selectedState = firstOffice['statename'] ?? '';

              // DISTRICT
              selectedDistrict = firstOffice['district'] ?? '';

              // AREA LIST
              areaList = postOffices
                  .map<String>((e) => e['officename'].toString())
                  .toSet()
                  .toList();

              // DEFAULT AREA
              selectedArea = areaList.first;
            }
          });
        } else {
          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Invalid Pincode"),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        print("PINCODE API FAILED");
      }
    } catch (e) {
      print("API ERROR => $e");

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
      );
    }
  }

  // Future<void> fetchCoordinatesFromPincode(
  //   String pincode, {
  //   bool forDifferentAddress = false,
  // }) async {
  //   final geoUrl = Uri.parse(
  //     ApiConstants.getGeoCoordinates(pincode, ApiConstants.geoApiKey),
  //   );

  //   final postOfficeUrl = Uri.parse(ApiConstants.getPostalInfo(pincode));

  //   print("Geo URL: $geoUrl");
  //   print("Postal URL: $postOfficeUrl");

  //   try {
  //     // ================= GEO API =================
  //     print("STEP 1 - GEO API CALL");

  //     final geoResponse = await client.get(geoUrl);

  //     print("STEP 2 - GEO RESPONSE");
  //     print("Geo Status Code: ${geoResponse.statusCode}");

  //     if (geoResponse.statusCode == 200) {
  //       final data = jsonDecode(geoResponse.body);

  //       print("Geo Response Body: ${geoResponse.body}");

  //       final results = data['results'];

  //       if (results != null && results.isNotEmpty) {
  //         final geometry = results[0]['geometry'];

  //         if (forDifferentAddress) {
  //           differentLatitudeController.text = geometry['lat'].toString();

  //           differentLongitudeController.text = geometry['lng'].toString();
  //         } else {
  //           latitudeController.text = geometry['lat'].toString();

  //           longitudeController.text = geometry['lng'].toString();
  //         }
  //       }
  //     }

  //     // ================= POSTAL API =================
  //     print("STEP 3 - POSTAL API CALL");

  //     final postalResponse = await client.get(postOfficeUrl);

  //     print("STEP 4 - POSTAL RESPONSE");
  //     print("Postal Status Code: ${postalResponse.statusCode}");
  //     print("Postal Response Body: ${postalResponse.body}");

  //     if (postalResponse.statusCode == 200) {
  //       final postalData = jsonDecode(postalResponse.body);

  //       // data.gov.in uses "records"
  //       final postOffices = postalData['records'];

  //       if (postOffices != null && postOffices.isNotEmpty) {
  //         setState(() {
  //           if (forDifferentAddress) {
  //             differentSelectedState = postOffices[0]['statename'];

  //             differentSelectedDistrict = postOffices[0]['district'];

  //             differentAreaList = List<String>.from(
  //               postOffices.map((e) => e['officename'].toString()),
  //             );

  //             differentSelectedArea = differentAreaList.first;
  //           } else {
  //             selectedState = postOffices[0]['statename'];

  //             selectedDistrict = postOffices[0]['district'];

  //             areaList = List<String>.from(
  //               postOffices.map((e) => e['officename'].toString()),
  //             );

  //             selectedArea = areaList.first;
  //           }
  //         });
  //       } else {
  //         if (!mounted) return;

  //         ScaffoldMessenger.of(context).showSnackBar(
  //           const SnackBar(
  //             content: Text("Invalid Pincode"),
  //             backgroundColor: Colors.red,
  //             duration: Duration(seconds: 2),
  //           ),
  //         );
  //       }
  //     }
  //   } catch (e) {
  //     print("API ERROR => $e");

  //     if (!mounted) return;

  //     ScaffoldMessenger.of(context).showSnackBar(
  //       SnackBar(
  //         content: Text("Error: $e"),
  //         backgroundColor: Colors.red,
  //         duration: const Duration(seconds: 2),
  //       ),
  //     );
  //   }
  // }

  // Future<void> fetchCoordinatesFromPincode(
  //   String pincode, {
  //   bool forDifferentAddress = false,
  // }) async {
  //   final geoUrl = Uri.parse(
  //     ApiConstants.getGeoCoordinates(pincode, ApiConstants.geoApiKey),
  //   );

  //   final postOfficeUrl = Uri.parse(ApiConstants.getPostalInfo(pincode));

  //   print("Geo URL: $geoUrl");
  //   print("Postal URL: $postOfficeUrl");

  //   try {
  //     final geoResponse = await client.get(geoUrl);
  //     if (geoResponse.statusCode == 200) {
  //       final data = jsonDecode(geoResponse.body);
  //       final results = data['results'];
  //       if (results != null && results.isNotEmpty) {
  //         final geometry = results[0]['geometry'];
  //         if (forDifferentAddress) {
  //           differentLatitudeController.text = geometry['lat'].toString();
  //           differentLongitudeController.text = geometry['lng'].toString();
  //         } else {
  //           latitudeController.text = geometry['lat'].toString();
  //           longitudeController.text = geometry['lng'].toString();
  //         }
  //       }
  //     }

  //     final postalResponse = await client.get(postOfficeUrl);
  //     if (postalResponse.statusCode == 200) {
  //       final postalData = jsonDecode(postalResponse.body);
  //       final postOffices = postalData[0]['PostOffice'];

  //       if (postOffices != null && postOffices.isNotEmpty) {
  //         setState(() {
  //           if (forDifferentAddress) {
  //             differentSelectedState = postOffices[0]['State'];
  //             differentSelectedDistrict = postOffices[0]['District'];
  //             differentAreaList = List<String>.from(
  //               postOffices.map((e) => e['Name']),
  //             );
  //             differentSelectedArea = differentAreaList.first;
  //           } else {
  //             selectedState = postOffices[0]['State'];
  //             selectedDistrict = postOffices[0]['District'];
  //             areaList = List<String>.from(postOffices.map((e) => e['Name']));
  //             selectedArea = areaList.first;
  //           }
  //         });
  //       } else {
  //         if (!mounted) return;
  //         ScaffoldMessenger.of(context).showSnackBar(
  //           SnackBar(
  //             content: Text("Invalid Pincode"),
  //             backgroundColor: Colors.red,
  //             duration: Duration(seconds: 2),
  //           ),
  //         );
  //       }
  //     }
  //   } catch (e) {
  //     if (!mounted) return;
  //     ScaffoldMessenger.of(context).showSnackBar(
  //       SnackBar(
  //         content: Text("Error: $e"),
  //         backgroundColor: Colors.red,
  //         duration: const Duration(seconds: 2),
  //       ),
  //     );
  //   }
  // }

  void showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Address Page'),
        backgroundColor: const Color(0xFF0097DA),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 6),

                DropdownButtonFormField<String>(
                  value: premisesType,
                  items: ['Residence', 'Office', 'Shop']
                      .map(
                        (type) =>
                            DropdownMenuItem(value: type, child: Text(type)),
                      )
                      .toList(),
                  decoration: getBlackBorderInputDecoration('Type of Premises'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Premises Type is required';
                    }
                    return null;
                  },
                  onChanged: (value) => setState(() => premisesType = value),
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: premisesStatus,
                  items: ['Rented', 'Owned', 'Not Confirm']
                      .map(
                        (status) => DropdownMenuItem(
                          value: status,
                          child: Text(status),
                        ),
                      )
                      .toList(),
                  decoration: getBlackBorderInputDecoration('Premises Status'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Premises Status is required';
                    }
                    return null;
                  },
                  onChanged: (value) => setState(() => premisesStatus = value),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: addressController,
                  maxLines: 2,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  cursorColor: Colors.black,
                  decoration: getBlackBorderInputDecoration('Address'),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'[a-zA-Z0-9\s,./\-;]'),
                    ),
                  ],
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Address is required';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                TextFormField(
                  controller: pincodeController,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  decoration: getBlackBorderInputDecoration('Pincode'),
                  cursorColor: Colors.black,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Pincode is required';
                    }
                    if (value.length != 6) return 'Pincode must be 6 digits';
                    return null;
                  },
                  onChanged: (value) {
                    if (value.length == 6) {
                      fetchCoordinatesFromPincode(value);
                    }
                  },
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: latitudeController,
                  decoration: getBlackBorderInputDecoration('Latitude'),
                  cursorColor: Colors.black,
                ),
                const SizedBox(height: 16),

                TextField(
                  controller: longitudeController,
                  decoration: getBlackBorderInputDecoration('Longitude'),
                  cursorColor: Colors.black,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedState,
                  items: selectedState != null
                      ? [
                          DropdownMenuItem(
                            value: selectedState,
                            child: Text(selectedState!),
                          ),
                        ]
                      : [],

                  decoration: getBlackBorderInputDecoration('State'),
                  onChanged: (value) => setState(() => selectedState = value),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedDistrict,
                  items: selectedDistrict != null
                      ? [
                          DropdownMenuItem(
                            value: selectedDistrict,
                            child: Text(selectedDistrict!),
                          ),
                        ]
                      : [],
                  decoration: getBlackBorderInputDecoration('District'),
                  onChanged: (value) =>
                      setState(() => selectedDistrict = value),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedArea,
                  items: areaList
                      .map(
                        (area) =>
                            DropdownMenuItem(value: area, child: Text(area)),
                      )
                      .toList(),
                  decoration: getBlackBorderInputDecoration('Area'),

                  onChanged: (value) => setState(() => selectedArea = value),
                ),
                const SizedBox(height: 20),
                CheckboxListTile(
                  title: const Text("Use different address"),
                  value: useDifferentAddress,
                  onChanged: (bool? value) =>
                      setState(() => useDifferentAddress = value ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const SizedBox(height: 6),

                if (useDifferentAddress) ...[
                  DropdownButtonFormField<String>(
                    value: differentPremisesType,
                    items: ['Residence', 'Office', 'Shop']
                        .map(
                          (type) =>
                              DropdownMenuItem(value: type, child: Text(type)),
                        )
                        .toList(),
                    decoration: getBlackBorderInputDecoration(
                      'Type of Premises',
                    ),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Premises Type is required';
                      }
                      return null;
                    },
                    onChanged: (value) =>
                        setState(() => differentPremisesType = value),
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    value: differentPremisesStatus,
                    items: ['Rented', 'Owned', 'Not Confirm']
                        .map(
                          (status) => DropdownMenuItem(
                            value: status,
                            child: Text(status),
                          ),
                        )
                        .toList(),
                    decoration: getBlackBorderInputDecoration(
                      'Premises Status',
                    ),
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Premises Status is required';
                      }
                      return null;
                    },
                    onChanged: (value) =>
                        setState(() => differentPremisesStatus = value),
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: differentAddressController,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    maxLines: 2,
                    decoration: getBlackBorderInputDecoration('Address'),
                    cursorColor: Colors.black,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[a-zA-Z0-9\s,./\-;]'),
                      ),
                    ],
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Address is required';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),
                  TextFormField(
                    controller: differentPincodeController,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: 6,
                    decoration: getBlackBorderInputDecoration('Pincode'),
                    cursorColor: Colors.black,

                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Pincode is required';
                      }
                      if (value.length != 6) return 'Pincode must be 6 digits';
                      return null;
                    },
                    onChanged: (value) {
                      if (value.length == 6) {
                        fetchCoordinatesFromPincode(
                          value,
                          forDifferentAddress: true,
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: differentLatitudeController,
                    decoration: getBlackBorderInputDecoration('Latitude'),
                    cursorColor: Colors.black,
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: differentLongitudeController,
                    decoration: getBlackBorderInputDecoration('Longitude'),
                    cursorColor: Colors.black,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: differentSelectedState,
                    items: differentSelectedState != null
                        ? [
                            DropdownMenuItem(
                              value: differentSelectedState,
                              child: Text(differentSelectedState!),
                            ),
                          ]
                        : [],
                    decoration: getBlackBorderInputDecoration('State'),
                    onChanged: (value) =>
                        setState(() => differentSelectedState = value),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: differentSelectedDistrict,
                    items: differentSelectedDistrict != null
                        ? [
                            DropdownMenuItem(
                              value: differentSelectedDistrict,
                              child: Text(differentSelectedDistrict!),
                            ),
                          ]
                        : [],
                    decoration: getBlackBorderInputDecoration('District'),
                    onChanged: (value) =>
                        setState(() => differentSelectedDistrict = value),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: differentSelectedArea,
                    items: differentAreaList
                        .map(
                          (area) =>
                              DropdownMenuItem(value: area, child: Text(area)),
                        )
                        .toList(),
                    decoration: getBlackBorderInputDecoration('Area'),
                    onChanged: (value) =>
                        setState(() => differentSelectedArea = value),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () {
                      if (_formKey.currentState!.validate()) {
                        submitAddressDetails();
                      }
                    },
                    child: const Text(
                      'Next',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
