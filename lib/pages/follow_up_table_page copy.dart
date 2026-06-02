import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/application_details_page.dart';
import 'package:berarlead/pages/assigned_employee_page.dart';
import 'package:berarlead/widgets/pagination_page.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FollowUpTablePage extends StatefulWidget {
  const FollowUpTablePage({super.key});

  @override
  State<FollowUpTablePage> createState() => _FollowUpTablePageState();
}

class _FollowUpTablePageState extends State<FollowUpTablePage> {
  final client = HttpService().client;

  List<Map<String, dynamic>> _followUpData = [];
  List<Map<String, dynamic>> _filteredFollowUpData = [];

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, String>> assignData = [];
  Map<String, int> employeeMap = {};

  bool _loading = false;
  bool _loadingNext = false;
  String? _error;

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
    _searchController.addListener(_filterFollowUpList);
    _loadFollowUps(reset: true);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterFollowUpList);
    _searchController.dispose();
    super.dispose();
  }

  void _filterFollowUpList() {
    final q = _searchController.text.toLowerCase();
    setState(() {
      if (q.isEmpty) {
        _filteredFollowUpData = List<Map<String, dynamic>>.from(_followUpData);
      } else {
        _filteredFollowUpData = _followUpData.where((item) {
          final name = (item['name'] ?? '').toString().toLowerCase();
          final phone = (item['phone'] ?? '').toString().toLowerCase();
          return name.contains(q) || phone.contains(q);
        }).toList();
      }
    });
  }

  String _firstPageUrl() {
    final base = ApiConstants.getTodayFollowUps();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$_page&page_size=$_pageSize';
  }

  Future<void> _loadFollowUps({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;

        _followUpData.clear();
        _filteredFollowUpData.clear();

        _currentPage = 1;
        _totalPages = 1;
        _totalCount = 0;
        _nextUrl = null;
        _prevUrl = null;

        _page = 1;
        _hasAppended = false;
      });
    } else {
      setState(() {
        _error = null;
        if (append) {
          _loadingNext = true;
        } else {
          _loading = true;
          _hasAppended = false;
        }
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) throw Exception('No access token found');

      final requestUrl = url ?? _firstPageUrl();

      final resp = await client.get(
        Uri.parse(requestUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      if (resp.statusCode != 200) {
        throw Exception('Failed to fetch follow-ups (${resp.statusCode})');
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(resp.body);
      } catch (_) {
        throw Exception('Invalid server JSON');
      }

      List listNode;
      if (decoded is Map &&
          decoded['results'] is Map &&
          (decoded['results'] as Map)['data'] is List) {
        listNode = ((decoded['results'] as Map)['data'] as List);
      } else if (decoded is Map && decoded['data'] is List) {
        listNode = decoded['data'] as List;
      } else if (decoded is Map && decoded['results'] is List) {
        listNode = decoded['results'] as List;
      } else if (decoded is List) {
        listNode = decoded;
      } else if (decoded is Map) {
        final firstList = decoded.values.firstWhere(
          (v) => v is List,
          orElse: () => const [],
        );
        listNode = (firstList is List) ? firstList : const [];
      } else {
        listNode = const [];
      }

      final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final rows = <Map<String, dynamic>>[];
      for (final e in listNode) {
        if (e is! Map) continue;
        final enquiry = Map<String, dynamic>.from(e);
        final List<dynamic> loanDetails =
            enquiry['enquiry_loan_details'] as List<dynamic>? ?? const [];

        final bool hasToday = loanDetails.any((ld) {
          final s = (ld as Map)['followup_pickup_date'];
          return s != null && s.toString() == todayStr;
        });
        if (!hasToday) continue;

        final String name = (enquiry['name'] ?? enquiry['customer_name'] ?? '')
            .toString();
        final String phone =
            (enquiry['mobile_number'] ?? enquiry['phone'] ?? '').toString();
        final String status = (enquiry['is_status']?.toString() == '1')
            ? 'Active'
            : 'Closed';

        rows.add({
          'name': name,
          'status': status,
          'phone': phone,
          'enquiry': enquiry,
        });
      }

      String? nextUrl = (decoded is Map && decoded['next'] is String)
          ? (decoded['next'] as String).trim()
          : null;
      String? prevUrl = (decoded is Map && decoded['previous'] is String)
          ? (decoded['previous'] as String).trim()
          : null;

      int currentPage = _currentPage;
      int totalPages = _totalPages;
      int totalCount = _totalCount;
      int pageSize = _pageSize;

      if (decoded is Map) {
        currentPage = (decoded['current_page'] is num)
            ? (decoded['current_page'] as num).toInt()
            : (decoded['page'] is num)
            ? (decoded['page'] as num).toInt()
            : int.tryParse(
                    '${decoded['current_page'] ?? decoded['page'] ?? _currentPage}',
                  ) ??
                  _currentPage;

        totalPages = (decoded['total_pages'] is num)
            ? (decoded['total_pages'] as num).toInt()
            : _totalPages;

        totalCount = (decoded['total_count'] is num)
            ? (decoded['total_count'] as num).toInt()
            : (decoded['count'] is num)
            ? (decoded['count'] as num).toInt()
            : (decoded['total'] is num)
            ? (decoded['total'] as num).toInt()
            : _totalCount;

        pageSize = (decoded['page_size'] is num)
            ? (decoded['page_size'] as num).toInt()
            : (decoded['per_page'] is num)
            ? (decoded['per_page'] as num).toInt()
            : (decoded['limit'] is num)
            ? (decoded['limit'] as num).toInt()
            : _pageSize;

        if ((totalPages == _totalPages || totalPages <= 1) &&
            totalCount > 0 &&
            pageSize > 0) {
          totalPages = ((totalCount + pageSize - 1) ~/ pageSize);
          if (totalPages == 0) totalPages = 1;
        }
      }

      if (!append && currentPage == 1 && pageSize == _pageSize) {
        pageSize = rows.length;
      }

      if (!mounted) return;
      setState(() {
        if (append) {
          _followUpData.addAll(rows);
          _hasAppended = true;
        } else {
          _followUpData = rows;
        }
        _filteredFollowUpData = List<Map<String, dynamic>>.from(_followUpData);

        _nextUrl = nextUrl;
        _prevUrl = prevUrl;
        _currentPage = currentPage;
        _totalPages = totalPages;
        _totalCount = totalCount;
        _pageSize = pageSize;

        _loading = false;
        _loadingNext = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingNext = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _goToNextPage({bool append = false}) async {
    if (_nextUrl != null) {
      await _loadFollowUps(url: _nextUrl, append: append, reset: false);
    } else {
      _page++;
      final base = ApiConstants.getTodayFollowUps();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadFollowUps(url: url, append: append, reset: false);
    }
  }

  Future<void> _goToPrevPage() async {
    if (_prevUrl != null) {
      await _loadFollowUps(url: _prevUrl, append: false, reset: false);
    } else {
      if (_page > 1) _page--;
      final base = ApiConstants.getTodayFollowUps();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadFollowUps(url: url, append: false, reset: false);
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadFollowUps(url: _firstPageUrl(), append: false, reset: true);
  }

  Future<void> _submitFollowUpUpdate({
    required int enquiryId,
    required DateTime nextFollowUpDate,
    required String uiStatus,
    required String remark,
    required BuildContext ctx,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Auth token missing')));
        return;
      }

      final String statusApi = uiStatus.trim().toLowerCase().startsWith('a')
          ? 'active'
          : 'closed';
      final String dateApi = DateFormat('yyyy-MM-dd').format(nextFollowUpDate);

      final body = {
        "enquiry_id": enquiryId,
        "next_followup_date": dateApi,
        "status": statusApi,
        "remark": remark.trim(),
      };

      final url = ApiConstants.updateNextFollowUpDate();

      final resp = await client.post(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (resp.statusCode != 200 && resp.statusCode != 201) {
        String msg = 'Failed to update follow-up (${resp.statusCode})';
        try {
          final decoded = jsonDecode(resp.body);
          msg = decoded['message']?.toString() ?? msg;
        } catch (_) {}
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Follow-up updated successfully'),
          backgroundColor: Color(0xFF0097DA),
          duration: Duration(seconds: 2),
        ),
      );

      await _loadFollowUps(url: null, append: false, reset: false);

      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final nav = Navigator.maybeOf(ctx);
          nav?.pop();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Error: $_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          )
        : _filteredFollowUpData.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text("No follow-ups for today."),
            ),
          )
        : SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            scrollDirection: Axis.vertical,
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
                        labelText: 'Search by name or phone',
                        labelStyle: TextStyle(
                          color: Colors.black,
                          fontSize: 14,
                        ),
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
                SizedBox(
                  width: MediaQuery.of(context).size.width,
                  child: Table(
                    border: TableBorder.all(color: Colors.grey, width: 1),
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    columnWidths: const {
                      0: FlexColumnWidth(1),
                      1: FlexColumnWidth(3),
                      2: FlexColumnWidth(2),
                      3: FlexColumnWidth(4),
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
                                'Status',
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
                      ..._filteredFollowUpData.asMap().entries.map((entry) {
                        final int i = entry.key;
                        final Map<String, dynamic> item = entry.value;

                        final appendView = _hasAppended;
                        final srNo = appendView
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
                                child: Text((item['name'] ?? '').toString()),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Center(
                                child: Text((item['status'] ?? '').toString()),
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
                                    child: ElevatedButton(
                                      onPressed: () =>
                                          _showFollowUpDialog(context, i),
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
                                        Icons.event_note,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                ApplicationDetailsPage(
                                                  applicationData:
                                                      item['enquiry'],
                                                ),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.blue,
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.remove_red_eye,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: ElevatedButton(
                                      onPressed: () async {
                                        final String phone =
                                            (item['phone'] ?? '').toString();
                                        final Uri phoneUri = Uri(
                                          scheme: 'tel',
                                          path: phone,
                                        );
                                        if (await canLaunchUrl(phoneUri)) {
                                          await launchUrl(
                                            phoneUri,
                                            mode:
                                                LaunchMode.externalApplication,
                                          );
                                        } else {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Could not launch phone dialer',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green,
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.call,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  SizedBox(
                                    width: 28,
                                    height: 28,
                                    child: ElevatedButton(
                                      onPressed: () {
                                        final Map<String, dynamic> enquiryObj =
                                            Map<String, dynamic>.from(
                                              item['enquiry'] ?? {},
                                            );
                                        final int enquiryId =
                                            (enquiryObj['id'] as int?) ?? 0;
                                        final String enquiryName =
                                            (item['name'] ?? '').toString();

                                        showDialog(
                                          context: context,
                                          builder: (_) => AssignedEmployeeDialog(
                                            enquiryItem: {
                                              'id': enquiryId,
                                              'name': enquiryName,
                                            },
                                            employeeMap: employeeMap,
                                            rowIndex: i,
                                            onAssign: (enquiryId, employeeId, remark) {
                                              final newAssigneeName =
                                                  employeeMap.keys.firstWhere(
                                                    (k) =>
                                                        employeeMap[k] ==
                                                        employeeId,
                                                    orElse: () => "<unknown>",
                                                  );

                                              setState(() {
                                                _filteredFollowUpData[i]['assignedTo'] =
                                                    newAssigneeName;

                                                final backingIdx = _followUpData
                                                    .indexWhere(
                                                      (row) =>
                                                          ((row['enquiry']?['id']
                                                                  as int?) ??
                                                              -1) ==
                                                          ((item['enquiry']?['id']
                                                                  as int?) ??
                                                              -2),
                                                    );
                                                if (backingIdx != -1) {
                                                  _followUpData[backingIdx]['assignedTo'] =
                                                      newAssigneeName;
                                                }
                                              });
                                            },
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.blue,
                                        padding: EdgeInsets.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.person_add_alt_1,
                                        color: Colors.white,
                                        size: 18,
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

                PaginationPage(
                  currentPage: _currentPage,
                  totalPages: _totalPages,
                  totalCount: _totalCount,
                  hasPrev: _prevUrl != null,
                  hasNext: _nextUrl != null,
                  isLoadingNext: _loadingNext,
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
          );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0097DA),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Today's Follow Up",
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
      body: RefreshIndicator(onRefresh: _resetToFirstPage, child: body),
    );
  }

  void _showFollowUpDialog(BuildContext context, int index) {
    final TextEditingController dateController = TextEditingController();
    final TextEditingController remarkController = TextEditingController();
    String selectedStatus = (_filteredFollowUpData[index]['status'] ?? 'Active')
        .toString();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: Column(
            children: [
              const Text(
                'Follow Up',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                (_filteredFollowUpData[index]['name'] ?? '').toString(),
                style: const TextStyle(fontSize: 16, color: Colors.black),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: dateController,
                    readOnly: true,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      labelText: 'Next Follow-up Date',
                      suffixIcon: Icon(Icons.calendar_today),
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    validator: (value) => (value == null || value.isEmpty)
                        ? 'Please select a date'
                        : null,
                    onTap: () async {
                      final DateTime? picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2023),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        dateController.text = DateFormat(
                          'dd-MM-yyyy',
                        ).format(picked);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedStatus,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    items: ['Active', 'Closed'].map((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      );
                    }).toList(),
                    onChanged: (newValue) => selectedStatus = newValue!,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: remarkController,
                    maxLines: 2,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                      labelText: 'Remark',
                      labelStyle: TextStyle(color: Colors.black),
                      border: OutlineInputBorder(),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 1.0),
                      ),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                        ? 'Please enter a remark'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFF0097DA),
              ),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.white),
              ),
            ),
            ElevatedButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;

                DateTime nextDate;
                try {
                  nextDate = DateFormat(
                    'dd-MM-yyyy',
                  ).parseStrict(dateController.text);
                } catch (_) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid date format')),
                  );
                  return;
                }

                final String remark = remarkController.text.trim();
                final String uiStatus = selectedStatus;
                final int enquiryId =
                    (_filteredFollowUpData[index]['enquiry']?['id'] as int?) ??
                    0;

                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) =>
                      const Center(child: CircularProgressIndicator()),
                );

                await _submitFollowUpUpdate(
                  enquiryId: enquiryId,
                  nextFollowUpDate: nextDate,
                  uiStatus: uiStatus,
                  remark: remark,
                  ctx: context,
                );

                if (!context.mounted) return;
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0097DA),
              ),
              child: const Text(
                'Submit',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }
}
