import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/widgets/pagination_page.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/personal_details_page.dart';
import 'package:berarlead/pages/address_page.dart';
import 'package:berarlead/pages/loan_details_page.dart';
import 'package:berarlead/pages/verification_page.dart';
import 'package:berarlead/pages/images_page.dart';
import 'package:berarlead/pages/selfie_page.dart';

class IncompleteTodayPage extends StatefulWidget {
  const IncompleteTodayPage({super.key});

  @override
  State<IncompleteTodayPage> createState() => _IncompleteTodayPageState();
}

class _IncompleteTodayPageState extends State<IncompleteTodayPage> {
  final TextEditingController _searchController = TextEditingController();
  final _client = HttpService().client;

  List<Map<String, dynamic>> _data = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = false;
  bool _loadingPage = false;

  String? _nextUrl;
  String? _prevUrl;
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;

  int _page = 1;
  int _pageSize = 20;

  bool _hasAppended = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_filter);
    _loadDrafts(reset: true);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filter);
    _searchController.dispose();
    super.dispose();
  }

  void _filter() {
    final q = _searchController.text.trim().toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filtered = List<Map<String, dynamic>>.from(_data);
      } else {
        _filtered = _data.where((row) {
          final name = (row['name'] ?? '').toString().toLowerCase();
          final mobile = (row['mobile'] ?? '').toString().toLowerCase();
          return name.contains(q) || mobile.contains(q);
        }).toList();
      }
    });
  }

  String _firstPageUrl() {
    final base = ApiConstants.getTodayIncomplete();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$_page&page_size=$_pageSize';
  }

  Future<void> _loadDrafts({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    if (reset) {
      setState(() {
        _loading = true;
        _data = [];
        _filtered = [];
        _currentPage = 1;
        _totalPages = 1;
        _totalCount = 0;
        _nextUrl = null;
        _prevUrl = null;
        _page = 1;
        _pageSize = _pageSize;
        _hasAppended = false;
      });
    } else {
      setState(() {
        if (append) {
          _loadingPage = true;
        } else {
          _loading = true;
          _hasAppended = false;
        }
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Missing access token')));
        }
        setState(() {
          _loading = false;
          _loadingPage = false;
        });
        return;
      }

      final requestUrl = url ?? _firstPageUrl();

      final resp = await _client.get(
        Uri.parse(requestUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      );

      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }

      final decoded = json.decode(resp.body);

      List items = const [];
      if (decoded is List) {
        items = decoded;
      } else if (decoded is Map<String, dynamic>) {
        final node = decoded['results'] ?? decoded['data'] ?? decoded['items'];
        if (node is List) {
          items = node;
        } else {
          final firstList = decoded.values.firstWhere(
            (v) => v is List,
            orElse: () => const [],
          );
          items = firstList is List ? firstList : const [];
        }
      }
      final mapped = items.map<Map<String, dynamic>>((e) {
        if (e is! Map) {
          return {'id': null, 'name': '', 'mobile': null, 'is_steps': 1};
        }

        final id = e['id'] ?? e['enquiry_id'] ?? e['lead_id'];
        final name = e['name'] ?? e['customer_name'] ?? e['full_name'] ?? '';
        final mobile =
            e['mobile_number'] ?? e['mobile'] ?? e['phone'] ?? e['contact'];
        final isSteps = e['is_steps'];

      
        final hasAddress =
            (e['enquiry_addresses'] is List) &&
            (e['enquiry_addresses'] as List).isNotEmpty;
        final hasVerification = e['enquiry_verification'] != null;
        final hasLoan =
            (e['enquiry_loan_details'] is List) &&
            (e['enquiry_loan_details'] as List).isNotEmpty;
        final hasImages =
            (e['enquiry_images'] is List) &&
            (e['enquiry_images'] as List).isNotEmpty;
        final hasSelfies =
            (e['enquiry_selfies'] is List) &&
            (e['enquiry_selfies'] as List).isNotEmpty;

        return {
          'id': (id is num) ? id.toInt() : int.tryParse('$id'),
          'name': (name ?? '').toString().trim(),
          'mobile': (mobile ?? '').toString().trim().isEmpty
              ? null
              : mobile.toString().trim(),
          'is_steps': (isSteps is num)
              ? isSteps.toInt()
              : int.tryParse('${isSteps ?? ''}') ?? 1,
          'is_steps_display': e['is_steps_display'],

        
          'has_address': hasAddress,
          'has_verification': hasVerification,
          'has_loan': hasLoan,
          'has_images': hasImages,
          'has_selfies': hasSelfies,
        };
      }).toList();

      final onlyIncomplete = mapped.where((row) {
        final step = (row['is_steps'] ?? 0) as int;
        return step < 6;
      }).toList();

      String? nextUrl;
      String? prevUrl;
      int currentPage = _currentPage;
      int totalPages = _totalPages;
      int totalCount = _totalCount;
      int pageSize = _pageSize;

      if (decoded is Map<String, dynamic>) {
        nextUrl = (decoded['next'] as String?)?.trim();
        prevUrl = (decoded['previous'] as String?)?.trim();
        currentPage = (decoded['current_page'] is num)
            ? (decoded['current_page'] as num).toInt()
            : int.tryParse('${decoded['current_page'] ?? _currentPage}') ??
                  _currentPage;
        totalPages = (decoded['total_pages'] is num)
            ? (decoded['total_pages'] as num).toInt()
            : int.tryParse('${decoded['total_pages'] ?? _totalPages}') ??
                  _totalPages;
        totalCount = (decoded['total_count'] is num)
            ? (decoded['total_count'] as num).toInt()
            : int.tryParse('${decoded['total_count'] ?? _totalCount}') ??
                  _totalCount;

        pageSize = (decoded['page_size'] is num)
            ? (decoded['page_size'] as num).toInt()
            : (decoded['per_page'] is num)
            ? (decoded['per_page'] as num).toInt()
            : (decoded['limit'] is num)
            ? (decoded['limit'] as num).toInt()
            : _pageSize;
      }

      if (!append && (currentPage == 1) && pageSize == _pageSize) {
        pageSize = onlyIncomplete.length;
      }

      setState(() {
        if (append) {
          _data.addAll(onlyIncomplete);
          _hasAppended = true;
        } else {
          _data = onlyIncomplete;
        }
        _filtered = List<Map<String, dynamic>>.from(_data);

        _nextUrl = nextUrl;
        _prevUrl = prevUrl;
        _currentPage = currentPage;
        _totalPages = totalPages;
        _totalCount = totalCount;
        _pageSize = pageSize;

        _loading = false;
        _loadingPage = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load today\'s drafts: $e')),
        );
      }
      setState(() {
        _loading = false;
        _loadingPage = false;
      });
    }
  }

  Future<void> _goToNextPage({bool append = false}) async {
    if (_nextUrl != null) {
      await _loadDrafts(url: _nextUrl, append: append, reset: false);
    } else {
      _page++;
      final base = ApiConstants.getTodayIncomplete();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadDrafts(url: url, append: append, reset: false);
    }
  }

  Future<void> _goToPrevPage() async {
    if (_prevUrl != null) {
      await _loadDrafts(url: _prevUrl, append: false, reset: false);
    } else {
      if (_page > 1) _page--;
      final base = ApiConstants.getTodayIncomplete();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadDrafts(url: url, append: false, reset: false);
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadDrafts(url: _firstPageUrl(), append: false, reset: true);
  }

  Future<void> _onEdit(Map<String, dynamic> row) async {
    final id = row['id'] as int?;
    if (id == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No enquiry id available for this draft')),
      );
      return;
    }

    final mobile =
        (row['mobile'] as String?) ?? (row['mobile_number'] as String?) ?? '';

    
    final hasAddress = row['has_address'] == true;
    final hasVerification = row['has_verification'] == true;
    final hasLoan = row['has_loan'] == true;
    final hasImages = row['has_images'] == true;
    final hasSelfies = row['has_selfies'] == true;


    int completed = 1; 
    if (hasAddress) completed = 2;
    if (hasVerification) completed = 3;
    if (hasLoan) completed = 4;
    if (hasImages) completed = 5;
    if (hasSelfies) completed = 6;

    
    final nextStep = (completed + 1).clamp(1, 6);

    
    Widget page;
    switch (nextStep) {
      case 1:
        page = PersonalDetailsPage(enquiryId: id);
        break;
      case 2:
        page = AddressPage(enquiryId: id, mobileNumber: mobile, loanType: '');
        break;
      case 3:
        page = VerificationPage(
          enquiryId: id,
          mobileNumber: mobile,
          loanType: '',
        );
        break;
      case 4:
        page = LoanDetailsPage(
          enquiryId: id,
          mobileNumber: mobile,
          loanType: '',
        );
        break;
      case 5:
        page = ImagesPage(enquiryId: id, mobileNumber: mobile);
        break;
      case 6:
      default:
        page = SelfiePage(enquiryId: id, mobileNumber: mobile);
        break;
    }

    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await _resetToFirstPage();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0097DA),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Today Incomplete',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh first page',
            onPressed: _resetToFirstPage,
            icon: const Icon(Icons.refresh, color: Colors.white),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _resetToFirstPage,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: SizedBox(
                  height: 40,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      labelText: 'Search by name or mobile',
                      labelStyle: TextStyle(color: Colors.black, fontSize: 14),
                      prefixIcon: Icon(
                        Icons.search,
                        color: Colors.black,
                        size: 20,
                      ),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 1),
                      ),
                    ),
                  ),
                ),
              ),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24.0),
                  child: Center(child: CircularProgressIndicator()),
                ),

              if (!_loading)
                SizedBox(
                  width: width,
                  child: Table(
                    border: TableBorder.all(color: Colors.grey, width: 1),
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    columnWidths: const {
                      0: FlexColumnWidth(1),
                      1: FlexColumnWidth(5),
                      2: FlexColumnWidth(3),
                      3: FlexColumnWidth(2),
                    },
                    children: [
                      const TableRow(
                        decoration: BoxDecoration(color: Color(0xFFE0F7FA)),
                        children: [
                          Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Center(
                              child: Text(
                                'Sr',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Center(
                              child: Text(
                                'Name',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Center(
                              child: Text(
                                'Mobile',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(8.0),
                            child: Center(
                              child: Text(
                                'Action',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                      ),
                      ..._filtered.asMap().entries.map((entry) {
                        final i = entry.key;
                        final row = entry.value;

                        final bool appendView = _hasAppended;
                        final int srNo = appendView
                            ? (i + 1)
                            : (((_currentPage - 1) * _pageSize) + i + 1);

                        return TableRow(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Center(child: Text('$srNo')),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Center(
                                child: Text((row['name'] ?? '').toString()),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Center(
                                child: Text((row['mobile'] ?? '-').toString()),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: Tooltip(
                                      message: 'Edit',
                                      child: ElevatedButton(
                                        onPressed: () => _onEdit(row),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFF0DCAF0,
                                          ),
                                          padding: EdgeInsets.zero,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.edit,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                ),

              if (!_loading && _filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24.0),
                  child: Text(
                    'No today\'s incomplete enquiries found.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ),

              if (!_loading)
                PaginationPage(
                  currentPage: _currentPage,
                  totalPages: _totalPages,
                  totalCount: _totalCount,
                  hasPrev: _prevUrl != null,
                  hasNext: _nextUrl != null,
                  isLoadingNext: _loadingPage,
                  onPrev: (_prevUrl == null) ? null : _goToPrevPage,
                  onNextReplace: (_nextUrl == null)
                      ? null
                      : () => _goToNextPage(append: false),
                  onNextAppend: (_nextUrl == null)
                      ? null
                      : () => _goToNextPage(append: true),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
