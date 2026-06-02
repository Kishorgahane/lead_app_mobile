class ApiConstants {
  // Base URLs
  // static const String baseUrl = 'http://172.20.10.2:8000/api';
  // static const String baseUrl = 'http://192.168.10.159:8000/api';
  static const String baseUrl = 'https://lead.berarfinance.com/leadapi/api';

  static const String sessionkey = '89f3d48c-835e-4d8f-b1a1-f71c21a89643';

  // static const String geoBaseUrl =
  //     'https://api.opencagedata.com/geocode/v1/json';
  static const String geoBaseUrl =
      'https://maps.googleapis.com/maps/api/geocode/json';
  static const String postalBaseUrl =
      'https://lead.berarfinance.com/leadapi/api/lead/pincode/';
  // static const String postalBaseUrl = 'http://api.postalpincode.in/pincode';
  // static const String postalBaseUrl =
  //     'https://api.data.gov.in/resource/5c2f62fe-5afa-4119-a499-fec9d604d5bd?api-key=579b464db66ec23bdd000001c4475b81f62b49975b00cc778af7c25e&format=json&limit=300&filters[pincode]=';
  static const String baseAuthUrl =
      'https://lead.berarfinance.com/api/api/auth_system';

  // Auth
  static const String loginOtp = '$baseUrl/auth_system/lead-login/';
  static const String verifyOtp = '$baseUrl/auth_system/verify-otp/';
  static const String resendOtp = '$baseUrl/auth_system/lead-login/';

  //Dashboard Count
  static String countAllEnquiries() =>
      '$baseUrl/lead/enquiries/?count_only=true';
  static String countAllActive() =>
      '$baseUrl/lead/enquiries/active/?count_only=true';
  static String countAllClosed() =>
      '$baseUrl/lead/enquiries/closed/?count_only=true';
  static String countAllFollowUp() =>
      '$baseUrl/lead/enquiries/followup/?count_only=true';
  static String allCounts() => '$baseUrl/lead/enquiries/all_counts/';

  static String countAssignedLeads({
    int? employeeId,
    int? branchId,
    required bool countOnly,
  }) => '$baseUrl/lead/enquiries/assigned_lead/?count_only=true';
  static String countTickets({bool countOnly = true, int? employeeId}) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final q = <String>[if (countOnly) 'count_only=true', '_ts=$ts'].join('&');
    return '$baseUrl/lead/enquiries/ticket/?$q';
  }

  // Personal Details
  static const String getProductTypes = '$baseUrl/lead/product-types/';
  static const String getNatureOfBusinesses =
      '$baseUrl/lead/nature-of-businesses/';
  static const String postLeadEnquiry = '$baseUrl/lead/enquiries/';
  static const String getExistingCustomer =
      '$baseUrl/lead/enquiries/existing-data/';

  // Address Page
  static String address(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/address/';
  // static String getGeoCoordinates(String pincode, String apiKey) =>
  //     '$geoBaseUrl?q=$pincode+India&key=$apiKey';
  static String getGeoCoordinates(String pincode, String apiKey) =>
      '$geoBaseUrl?address=$pincode,India&key=$apiKey';
  // static String getPostalInfo(String pincode) => '$postalBaseUrl/$pincode/';
  static String getPostalInfo(String pincode) =>
      '$postalBaseUrl?pincode=$pincode';
  // static const String geoApiKey = '30d881e2ea9947e9a1b4ad5d67917fb4';
  static const String geoApiKey = 'AIzaSyDPQ4z_afHYLiu9-t7i0yPzeGuhlcauLqs';

  // Loan Details
  static const String loanAmountRanges = '$baseUrl/lead/loan-amount-ranges/';
  static const String propertyTypes = '$baseUrl/lead/property-types/';
  static const String propertyDocuments = '$baseUrl/lead/property-documents/';
  static const String getEndUsers = '$baseUrl/lead/enquiries/end-user/';
  static String submitLoanDetails(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/loan_details/';

  //Verification Page
  static String mobileSendOtp(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/verification/';
  static String emailSendOtp(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/verification/';
  static String allVerifyOtp(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/otp_verification/';
  static String verificationComplete(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/verification/complete/';

  //Image Page
  static String uploadImages(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/images/';
  static String deleteMedia(int enquiryId, Object mediaId) =>
      '$baseUrl/lead/enquiries/$enquiryId/images/$mediaId/';
  static String viewAllMedia(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/images';
  static String viewMedia(String path) {
    return "$baseUrl/lead$path";
  }

  //Selfie Page
  static String uploadSelfie(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/selfie/';
  static String deleteSelfie(int enquiryId, Object selfieId) =>
      '$baseUrl/lead/enquiries/$enquiryId/delete-selfie/$selfieId/';

  //ALl Enquires
  static String getAllEnquiries() => '$baseUrl/lead/enquiries/';
  static String getEnquiryById(String id) => '$baseUrl/lead/enquiries/$id/';

  // Today Follow up
  static String getTodayFollowUps() => '$baseUrl/lead/enquiries/followup/';
  static String updateNextFollowUpDate() =>
      '$baseUrl/lead/enquiries/followup/update/';

  // Active
  static String getActiveEnquiries() => '$baseUrl/lead/enquiries/active/';

  // Closed
  static String getClosedEnquiries() => '$baseUrl/lead/enquiries/closed/';
  static String reopenEnquiry(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/reopen/';

  // Assign Employee
  static String getAssigned() => '$baseUrl/lead/enquiries/assigned_lead/';

  // Assigned Branch/employee/assign
  static String getBranchEmployees(int id) =>
      '$baseUrl/lead/enquiries/lead_assign/branch-employees/';
  static String getEmployees(int branchId) =>
      '$baseUrl/lead/enquiries/lead_assign/branch-employees/?branch_id=$branchId';
  static String assignLead(int enquiryId) =>
      '$baseUrl/lead/enquiries/$enquiryId/lead_assign/';

  // Ticket
  static String createTicket() => '$baseUrl/lead/enquiries/ticket/';

  // All Incomplete
  static String getAllIncomplete() => '$baseUrl/lead/enquiries/draft/';

  // Today Incomplete
  static String getTodayIncomplete() => '$baseUrl/lead/enquiries/today-draft/';

  // Today enquires
  static String todayEnquiries() => '$baseUrl/lead/enquiries/today/';

  // Logout
  static String logoutUrl() => '$baseUrl/logout/';
}
