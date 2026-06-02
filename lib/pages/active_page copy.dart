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

class ActivePage extends StatefulWidget {
  const ActivePage({super.key});

  @override
  State<ActivePage> createState() => _ActivePageState();
}

class _ActivePageState extends State<ActivePage> {
  List<Map<String, dynamic>> _activeData = [];
  List<Map<String, dynamic>> _filtered = [];
  List<Map<String, String>> assignData = [];
  Map<String, int> employeeMap = {};
  final client = HttpService().client;

  final TextEditingController _searchController = TextEditingController();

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
    _searchController.addListener(_filter);
    _loadActive(reset: true);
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
        _filtered = List<Map<String, dynamic>>.from(_activeData);
      } else {
        _filtered = _activeData.where((row) {
          final name = (row['name'] ?? '').toString().toLowerCase();
          final phone = (row['phone'] ?? '').toString().toLowerCase();
          return name.contains(q) || phone.contains(q);
        }).toList();
      }
    });
  }

  String _firstPageUrl() {
    final base = ApiConstants.getActiveEnquiries();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$_page&page_size=$_pageSize';
  }

  Future<void> _loadActive({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _activeData.clear();
        _filtered.clear();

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
        throw Exception(
          'Failed to fetch active enquiries (${resp.statusCode})',
        );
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

      final rows = <Map<String, dynamic>>[];
      for (final e in listNode) {
        if (e is! Map) continue;
        final enquiry = Map<String, dynamic>.from(e);

        final name =
            (enquiry['name'] ??
                    enquiry['customer_name'] ??
                    enquiry['full_name'] ??
                    '')
                .toString();

        final phone =
            (enquiry['mobile_number'] ??
                    enquiry['phone'] ??
                    enquiry['contact'] ??
                    '')
                .toString();

        rows.add({
          'name': name,
          'status': 'Active',
          'phone': phone,
          'enquiry': enquiry,
        });
      }

      String? nextUrl = (decoded is Map && decoded['next'] is String)
          ? decoded['next'] as String
          : null;
      String? prevUrl = (decoded is Map && decoded['previous'] is String)
          ? decoded['previous'] as String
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
          _activeData.addAll(rows);
          _hasAppended = true;
        } else {
          _activeData = rows;
        }
        _filtered = List<Map<String, dynamic>>.from(_activeData);

        _nextUrl = nextUrl?.trim();
        _prevUrl = prevUrl?.trim();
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
      await _loadActive(url: _nextUrl, append: append, reset: false);
    } else {
      _page++;
      final base = ApiConstants.getActiveEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadActive(url: url, append: append, reset: false);
    }
  }

  Future<void> _goToPrevPage() async {
    if (_prevUrl != null) {
      await _loadActive(url: _prevUrl, append: false, reset: false);
    } else {
      if (_page > 1) _page--;
      final base = ApiConstants.getActiveEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadActive(url: url, append: false, reset: false);
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadActive(url: _firstPageUrl(), append: false, reset: true);
  }

  Future<void> _submitPTP({
    required int enquiryId,
    required DateTime nextDate,
    required String remark,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (!mounted) return;
      if (token == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Auth token missing')));
        return;
      }

      final body = {
        "enquiry_id": enquiryId,
        "next_followup_date": DateFormat('yyyy-MM-dd').format(nextDate),
        "status": "active",
        "remark": remark.trim(),
      };

      final resp = await client.post(
        Uri.parse(ApiConstants.updateNextFollowUpDate()),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (resp.statusCode != 200 && resp.statusCode != 201) {
        String msg = 'Failed to set next follow-up (${resp.statusCode})';
        try {
          final d = jsonDecode(resp.body);
          msg = d['message']?.toString() ?? msg;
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
          content: Text('Next follow-up saved'),
          backgroundColor: Color(0xFF0097DA),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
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
        : _filtered.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No active enquiries.'),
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
                        labelText: 'Search by name ',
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
                      ..._filtered.asMap().entries.map((entry) {
                        final i = entry.key;
                        final row = entry.value;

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
                                child: Text((row['name'] ?? '').toString()),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Center(
                                child: Text((row['status'] ?? '').toString()),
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
                                          _showActiveDialog(context, i),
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
                                                      row['enquiry'],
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
                                        final phone = (row['phone'] ?? '')
                                            .toString();
                                        final uri = Uri(
                                          scheme: 'tel',
                                          path: phone,
                                        );
                                        if (await canLaunchUrl(uri)) {
                                          await launchUrl(
                                            uri,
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
                                              row['enquiry'] ?? {},
                                            );
                                        final int enquiryId =
                                            (enquiryObj['id'] as int?) ?? 0;
                                        final String enquiryName =
                                            (row['name'] ?? '').toString();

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
                                                _filtered[i]['assignedTo'] =
                                                    newAssigneeName;

                                                final backingIdx = _activeData
                                                    .indexWhere(
                                                      (r) =>
                                                          ((r['enquiry']?['id']
                                                                  as int?) ??
                                                              -1) ==
                                                          ((row['enquiry']?['id']
                                                                  as int?) ??
                                                              -2),
                                                    );
                                                if (backingIdx != -1) {
                                                  _activeData[backingIdx]['assignedTo'] =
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
        title: const Text('Active', style: TextStyle(color: Colors.white)),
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

  void _showActiveDialog(BuildContext context, int index) {
    final TextEditingController followUpDateController =
        TextEditingController();
    final TextEditingController remarkController = TextEditingController();
    String selectedStatus = 'Converted to loan';
    final formKey = GlobalKey<FormState>();

    DateTime? followUpDate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Column(
            children: [
              const Text(
                'Active',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                (_filtered[index]['name'] ?? '').toString(),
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
                    items:
                        const ['Converted to loan', 'Cancel', 'Reject', 'PTP']
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                    onChanged: (v) => setS(() => selectedStatus = v!),
                  ),
                  const SizedBox(height: 12),

                  if (selectedStatus == 'PTP') ...[
                    TextFormField(
                      controller: followUpDateController,
                      readOnly: true,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: DateTime.now().add(
                            const Duration(days: 1),
                          ),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                        );
                        if (picked != null) {
                          setS(() {
                            followUpDate = picked;
                            followUpDateController.text = DateFormat(
                              'dd-MM-yyyy',
                            ).format(picked);
                          });
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Next Follow-Up Date',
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
                        suffixIcon: Icon(Icons.calendar_today),
                      ),
                      validator: (value) {
                        if (selectedStatus == 'PTP' && followUpDate == null) {
                          return 'Please select follow-up date';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],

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
                    validator: (v) => (v == null || v.trim().isEmpty)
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

                final enquiryId =
                    (_filtered[index]['enquiry']?['id'] as int?) ?? 0;

                if (selectedStatus == 'PTP') {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) =>
                        const Center(child: CircularProgressIndicator()),
                  );

                  try {
                    await _submitPTP(
                      enquiryId: enquiryId,
                      nextDate: DateFormat(
                        'dd-MM-yyyy',
                      ).parseStrict(followUpDateController.text),
                      remark: remarkController.text,
                    );
                  } catch (_) {}

                  if (context.mounted && Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Saved locally: $selectedStatus'),
                      backgroundColor: Color(0xFF0097DA),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }

                if (context.mounted) {
                  Navigator.of(ctx).pop();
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
        ),
      ),
    );
  }
}
