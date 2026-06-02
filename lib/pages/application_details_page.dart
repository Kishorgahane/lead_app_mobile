import 'package:flutter/material.dart';

class ApplicationDetailsPage extends StatelessWidget {
  final Map<String, dynamic> applicationData;

  Map<String, dynamic>? _firstMap(dynamic list) {
    if (list is List && list.isNotEmpty && list.first is Map) {
      return Map<String, dynamic>.from(list.first as Map);
    }
    return null;
  }

  Map<String, dynamic>? _mapFromKeys(
    Map<String, dynamic> src,
    List<String> keys,
  ) {
    for (final k in keys) {
      final v = src[k];
      if (v is Map<String, dynamic>) return v;
      if (v is Map) return Map<String, dynamic>.from(v);
    }
    return null;
  }

  List<Widget> _ensureRowsOrEmpty(
    List<Widget> rows, {
    String message = 'No data available',
  }) {
    if (rows.whereType<Widget>().isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            message,
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        ),
      ];
    }
    return rows;
  }

  const ApplicationDetailsPage({super.key, required this.applicationData});

  String _buildFieldWithStatus(
    String? value,
    dynamic status, {
    bool mask = false,
    String maskType = 'mobile',
  }) {
    if (value == null || value.isEmpty) {
      return 'NA';
    }
    return mask ? maskValue(value, type: maskType) : value;
  }

  String maskValue(String? value, {String type = 'mobile'}) {
    if (value == null || value.isEmpty) return 'NA';

    switch (type) {
      case 'mobile':
        if (value.length <= 4) return value;
        return value.substring(0, 2) +
            ('x' * (value.length - 4)) +
            value.substring(value.length - 2);

      case 'aadhaar':
        if (value.length <= 4) return value;
        return value.substring(0, 2) +
            ('x' * (value.length - 4)) +
            value.substring(value.length - 2);

      case 'pan':
        if (value.length <= 4) return value;
        return value.substring(0, 2) +
            ('x' * (value.length - 4)) +
            value.substring(value.length - 2);

      case 'voter':
        if (value.length <= 4) return value;
        return value.substring(0, 2) +
            ('x' * (value.length - 4)) +
            value.substring(value.length - 2);

      case 'driving':
        if (value.length <= 6) return value;
        return value.substring(0, 2) +
            ('x' * (value.length - 6)) +
            value.substring(value.length - 4);

      case 'email':
        final parts = value.split('@');
        if (parts.length != 2) return value;
        final name = parts[0];
        final domain = parts[1];
        if (name.length <= 2) return "${name[0]}***@$domain";
        return '${name.substring(0, 2)}${'*' * (name.length - 2)}@$domain';

      default:
        return value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String kycType =
        applicationData['kyc_document']?.toString().toLowerCase() ?? '';
    final String kycNumber = applicationData['kyc_number']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Application Details',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0097DA),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _headerCard(),

            _sectionCard('Personal Details', [
              _dataRow('Customer Name', applicationData['name'] ?? ''),
              _dataRow(
                'Mobile Number',
                maskValue(applicationData['mobile_number']),
              ),
              _dataRow('LAN Number', applicationData['lan_number'] ?? ''),
              _dataRow(
                'Loan Type',
                (applicationData['loan_type_display'] ?? '').toString(),
              ),
              _dataRow(
                'Interested',
                applicationData['interested'] == true ? 'Yes' : 'No',
              ),
              _dataRow(
                'KYC Collected',
                applicationData['kyc_collected'] == true ? 'Yes' : 'No',
              ),

              _dataRow(
                'Aadhaar Card',
                kycType == '1' ? maskValue(kycNumber, type: 'aadhaar') : '',
              ),
              _dataRow(
                'PAN Card',
                kycType == '2' ? maskValue(kycNumber, type: 'pan') : '',
              ),
              _dataRow(
                'Voter ID',
                kycType == '3' ? maskValue(kycNumber, type: 'voter') : '',
              ),
              _dataRow(
                'Driving Licence',
                kycType == '4' ? maskValue(kycNumber, type: 'driving') : '',
              ),
            ]),

            _sectionCard('Self-Employed', [
              _dataRow('Business Name', applicationData['business_name'] ?? ''),
              _dataRow(
                'Business Place',
                applicationData['business_place'] ?? '',
              ),
              _dataRow(
                'Business Contact Number',
                maskValue(
                  applicationData['business_contact_number'],
                  type: 'mobile',
                ),
              ),
              _dataRow(
                'Nature of Business',
                applicationData['nature_of_business_display'] ?? '',
              ),
              _dataRow('Income', applicationData['income'] ?? ''),
            ]),

            _sectionCard('Salaried', [
              _dataRow('Employee Name', applicationData['employer_name'] ?? ''),
              _dataRow(
                'No. of years in Service',
                applicationData['number_of_years_service'] ?? '',
              ),
              _dataRow(
                'Official Contact Number',
                maskValue(
                  applicationData['official_contact_number'],
                  type: 'mobile',
                ),
              ),
              _dataRow(
                'Nature of Service',
                applicationData['nature_of_service'] ?? '',
              ),
              _dataRow(
                'Monthly Income',
                applicationData['monthly_income'] ?? '',
              ),
            ]),

            _sectionCard(
              'Address Details',
              (() {
                final address = _firstMap(applicationData['enquiry_addresses']);

                final rows = <Widget>[
                  _dataRow("Type of Premises", address?['premises_type']),
                  _dataRow("Premises Status", address?['premises_status']),
                  _dataRow("Address", address?['address']),
                  _dataRow("Pincode", address?['pincode']?.toString()),
                  _dataRow("State", address?['state']),
                  _dataRow("District", address?['district']),
                  _dataRow("Area", address?['area']),
                ];

                return _ensureRowsOrEmpty(
                  rows,
                  message: 'No address details available',
                );
              })(),
            ),

            _sectionCard(
              'Different Address Details',
              (() {
                final differentAddress = _firstMap(
                  applicationData['enquiry_addresses'],
                );

                final rows = <Widget>[
                  _dataRow(
                    'Type of Premises',
                    differentAddress?['different_premises_type'],
                  ),
                  _dataRow(
                    'Premises Status',
                    differentAddress?['different_premises_status'],
                  ),
                  _dataRow('Address', differentAddress?['different_address']),
                  _dataRow(
                    'Pincode',
                    differentAddress?['different_pincode']?.toString(),
                  ),
                  _dataRow('State', differentAddress?['different_state']),
                  _dataRow('District', differentAddress?['different_district']),
                  _dataRow('Area', differentAddress?['different_area']),
                ];

                return _ensureRowsOrEmpty(
                  rows,
                  message: 'No different address details available',
                );
              })(),
            ),

            _sectionCard(
              'Loan Details',
              (() {
                final loan = _firstMap(applicationData['enquiry_loan_details']);
                final rows = <Widget>[
                  _dataRow(
                    'Loan Type',
                    loan?['loan_type_display']?.toString() ??
                        loan?['loan_type']?.toString(),
                  ),
                  _dataRow(
                    'Loan Amount',
                    loan?['loan_amount_range_display']?.toString() ??
                        loan?['loan_amount']?.toString(),
                  ),
                  _dataRow(
                    'Property Type',
                    loan?['property_document_type_display'] ??
                        loan?['property_type'],
                  ),
                  _dataRow(
                    'Property Document',
                    loan?['property_document_number'],
                  ),
                  _dataRow('Property Value', loan?['property_value']),
                  _dataRow(
                    'Loan Required On',
                    loan?['loan_required_on_display'],
                  ),
                  _dataRow(
                    'Vehicle Registration No',
                    applicationData['vehicle_registration_number'],
                  ),
                  _dataRow('Income Documents', loan?['income_document']),
                  _dataRow('Enquiry Type', loan?['enquiry_type_display']),
                  _dataRow('Remark', loan?['remark']),
                ];

                return _ensureRowsOrEmpty(
                  rows,
                  message: 'No loan details available',
                );
              })(),
            ),

            _sectionCard(
              'Verification',
              (() {
                final ver =
                    _mapFromKeys(applicationData, [
                      'enquiry_verification',
                      'verification',
                      'customer_verification',
                      'existing_verification',
                    ]) ??
                    {};
                final rows = <Widget>[
                  _dataRow(
                    'Mobile Number',
                    _buildFieldWithStatus(
                      ver['mobile']?.toString(),
                      ver['mobile_status'],
                      mask: true,
                    ),
                  ),
                  _dataRow(
                    'Email ID',
                    _buildFieldWithStatus(
                      ver['email']?.toString(),
                      ver['email_verified'],
                      mask: true,
                      maskType: 'email',
                    ),
                  ),
                  _dataRow(
                    'Aadhaar Number',
                    _buildFieldWithStatus(
                      ver['aadhaar']?.toString(),
                      ver['aadhaar_verified'],
                      mask: true,
                      maskType: 'aadhaar',
                    ),
                  ),
                ];

                return _ensureRowsOrEmpty(
                  rows,
                  message: 'No verification data available',
                );
              })(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerCard() {
    final enquiryVerification = applicationData['enquiry_verification'] ?? {};

    final bool isAadhaarVerified =
        enquiryVerification['aadhaar_verified'] == true;
    final bool isMobileVerified = enquiryVerification['mobile_status'] == 1;
    final bool isEmailVerified = enquiryVerification['email_verified'] == true;

    final Color aadhaarColor = isAadhaarVerified ? Colors.green : Colors.red;
    final Color mobileColor = isMobileVerified ? Colors.green : Colors.red;
    final Color emailColor = isEmailVerified ? Colors.green : Colors.red;

    final String aadhaarStatusText = isAadhaarVerified
        ? 'Verified'
        : 'Not Verified';
    final String mobileStatusText = isMobileVerified
        ? 'Verified'
        : 'Not Verified';
    final String emailStatusText = isEmailVerified
        ? 'Verified'
        : 'Not Verified';

    final String status = (applicationData['status'] ?? 'Closed').toString();
    final Color statusColor = status.toLowerCase() == 'active'
        ? Colors.green
        : Colors.red;

    return Card(
      color: Colors.lightBlue.shade50,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (applicationData['name'] ?? '').toString(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.black, fontSize: 14),
                    children: [
                      const TextSpan(text: 'Status: '),
                      TextSpan(
                        text: status,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const TextSpan(text: ' | Aadhaar: '),
                      TextSpan(
                        text: aadhaarStatusText,
                        style: TextStyle(
                          color: aadhaarColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(color: Colors.black, fontSize: 14),
                    children: [
                      const TextSpan(text: 'Mobile: '),
                      TextSpan(
                        text: mobileStatusText,
                        style: TextStyle(
                          color: mobileColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const TextSpan(text: ' | Email: '),
                      TextSpan(
                        text: emailStatusText,
                        style: TextStyle(
                          color: emailColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),
            Text(
              'Existing Customer: ${applicationData['is_existing_customer'] == true ? 'Yes' : 'No'}',
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(String title, List<Widget> rows) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      color: Colors.lightBlue.shade50,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const Divider(thickness: 1),
            ...rows,
          ],
        ),
      ),
    );
  }

  Widget _dataRow(String label, dynamic value) {
    final displayValue = (value != null && value.toString().trim().isNotEmpty)
        ? value.toString()
        : 'NA';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const Text(' : ', style: TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(displayValue)),
        ],
      ),
    );
  }
}
