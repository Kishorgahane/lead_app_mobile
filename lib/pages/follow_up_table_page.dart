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

  // data
  List<Map<String, dynamic>> _followUpData = [];
  List<Map<String, dynamic>> _filteredFollowUpData = [];

  final TextEditingController _searchController = TextEditingController();

  Map<String, int> employeeMap = {};

  // ui states
  bool _loading = false;
  bool _loadingNext = false;
  String? _error;

  // pagination state
  String? _nextUrl;
  String? _prevUrl;
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;
  final int _pageSize = 20;
  bool _hasAppended = false;

  // guards
  int _activeReq = 0; // invalidate late responses
  bool _pagingBusy = false;

  // helpers
  void _safeSetState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  String? _cleanPageUrl(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return null;
    return s;
  }

  int? _extractPageFromLink(String? link) {
    if (link == null || link.trim().isEmpty || link.toLowerCase() == 'null') {
      return null;
    }
    try {
      final u = Uri.parse(link);
      final p = int.tryParse(u.queryParameters['page'] ?? '');
      if (p != null && p > 0) return p;
    } catch (_) {}
    return null;
  }

  String _pageUrlFor(int page) {
    final base = ApiConstants.getTodayFollowUps();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$page&page_size=$_pageSize';
  }

  String _firstPageUrl() => _pageUrlFor(1);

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
    _activeReq++; // cancel inflight
    super.dispose();
  }

  void _filterFollowUpList() {
    final q = _searchController.text.toLowerCase();
    _safeSetState(() {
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

  Future<void> _loadFollowUps({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    final int reqId = ++_activeReq;

    try {
      if (reset) {
        _safeSetState(() {
          _loading = true;
          _error = null;

          _followUpData.clear();
          _filteredFollowUpData.clear();

          _currentPage = 1;
          _totalPages = 1;
          _totalCount = 0;
          _nextUrl = null;
          _prevUrl = null;

          _hasAppended = false;
        });
      } else {
        _safeSetState(() {
          _error = null;
          if (append) {
            _loadingNext = true;
          } else {
            _loading = true;
            _hasAppended = false;
          }
        });
      }

      final prefs = await SharedPreferences.getInstance();
      if (!mounted || reqId != _activeReq) return;

      final token = prefs.getString('access_token');
      if (token == null) {
        if (!mounted || reqId != _activeReq) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No access token found')));
        _safeSetState(() {
          _loading = false;
          _loadingNext = false;
        });
        return;
      }

      final requestUrl = url ?? _firstPageUrl();

      final resp = await client.get(
        Uri.parse(requestUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      if (!mounted || reqId != _activeReq) return;

      if (resp.statusCode != 200) {
        throw Exception('Failed to fetch follow-ups (${resp.statusCode})');
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(resp.body);
      } catch (_) {
        throw Exception('Invalid server JSON');
      }

      // normalize list node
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

      // filter to only today's followups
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

      // pagination meta
      final nextUrl = (decoded is Map) ? _cleanPageUrl(decoded['next']) : null;
      final prevUrl = (decoded is Map)
          ? _cleanPageUrl(decoded['previous'])
          : null;

      int currentPage = _currentPage;
      int totalPages = _totalPages;
      int totalCount = _totalCount;

      if (decoded is Map) {
        final cp = decoded['current_page'] ?? decoded['page'];
        if (cp is num) currentPage = cp.toInt();
        if (cp is String) currentPage = int.tryParse(cp) ?? currentPage;

        final tp = decoded['total_pages'];
        if (tp is num) totalPages = tp.toInt();
        if (tp is String) totalPages = int.tryParse(tp) ?? totalPages;

        final tc =
            decoded['total_count'] ?? decoded['count'] ?? decoded['total'];
        if (tc is num) totalCount = tc.toInt();
        if (tc is String) totalCount = int.tryParse(tc) ?? totalCount;

        if (totalPages <= 1 && totalCount > 0 && _pageSize > 0) {
          final calc = ((totalCount + _pageSize - 1) ~/ _pageSize);
          totalPages = calc == 0 ? 1 : calc;
        }
      }

      if (!mounted || reqId != _activeReq) return;

      _safeSetState(() {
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

        _loading = false;
        _loadingNext = false;
      });
    } catch (e) {
      if (!mounted || reqId != _activeReq) return;
      _safeSetState(() {
        _loading = false;
        _loadingNext = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _goToNextPage({bool append = false}) async {
    if (_pagingBusy) return;
    _pagingBusy = true;
    try {
      final nextPage =
          _extractPageFromLink(_nextUrl) ??
          ((_currentPage < _totalPages) ? (_currentPage + 1) : _currentPage);
      await _loadFollowUps(
        url: _pageUrlFor(nextPage),
        append: append,
        reset: false,
      );
    } finally {
      _pagingBusy = false;
    }
  }

  Future<void> _goToPrevPage() async {
    if (_pagingBusy) return;
    _pagingBusy = true;
    try {
      final prevPage =
          _extractPageFromLink(_prevUrl) ??
          ((_currentPage > 1) ? (_currentPage - 1) : 1);
      await _loadFollowUps(
        url: _pageUrlFor(prevPage),
        append: false,
        reset: false,
      );
    } finally {
      _pagingBusy = false;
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
          Navigator.maybeOf(ctx)?.pop();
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
    final hasPrevSafe = (_cleanPageUrl(_prevUrl) != null) || (_currentPage > 1);
    final hasNextSafe =
        (_cleanPageUrl(_nextUrl) != null) || (_currentPage < _totalPages);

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

                        final srNo = _hasAppended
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

                                              _safeSetState(() {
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
                  hasPrev: hasPrevSafe,
                  hasNext: hasNextSafe,
                  isLoadingNext: _loadingNext,
                  onPrev: hasPrevSafe ? _goToPrevPage : null,
                  onNextReplace: hasNextSafe
                      ? () => _goToNextPage(append: false)
                      : null,
                  onNextAppend: hasNextSafe
                      ? () => _goToNextPage(append: true)
                      : null,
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
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invalid date format')),
                    );
                  }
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
