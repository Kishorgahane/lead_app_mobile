import 'dart:async';
import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/application_details_page.dart';
import 'package:berarlead/pages/assigned_employee_page.dart';
import 'package:berarlead/utils/follow_up_bus.dart';
import 'package:berarlead/widgets/pagination_page.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class TodayEnquires extends StatefulWidget {
  const TodayEnquires({super.key});

  @override
  State<TodayEnquires> createState() => TodayEnquiresState();
}

class TodayEnquiresState extends State<TodayEnquires> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _isLoading = true;
  bool _isLoadingNext = false;

  StreamSubscription<FollowUpEvent>? _sub;

  final client = HttpService().client;

  List<Map<String, String>> todayData = [];
  Map<String, int> employeeMap = {};
  List<Map<String, String>> assignData = [];
  List<Map<String, String>> allenquiresData = [];

  String? _nextUrl;
  String? _prevUrl;
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;

  final int _pageSize = 20;

  bool _hasAppended = false;

  String _firstPageUrl() => _pageUrl(1);

  int _activeReq = 0;
  bool _pagingBusy = false;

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
    final base = ApiConstants.todayEnquiries();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$page&page_size=$_pageSize';
  }

  List<Map<String, String>> get filteredData {
    if (_searchQuery.isEmpty) return todayData;
    return todayData
        .where(
          (item) => (item['name'] ?? '').toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ),
        )
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _loadToday(reset: true);

    _sub = FollowUpBus.stream.listen((e) {
      final idx = todayData.indexWhere(
        (it) => it['id'] == e.enquiryId.toString(),
      );
      if (idx != -1) {
        _safeSetState(() {
          todayData[idx]['status'] = e.uiStatus;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _activeReq++;
    _searchController.dispose();
    super.dispose();
  }

  String _pageUrl(int page) {
    final base = ApiConstants.todayEnquiries();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$page&page_size=$_pageSize';
  }

  Future<void> _loadToday({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    final int reqId = ++_activeReq;

    try {
      if (reset) {
        _safeSetState(() {
          _isLoading = true;
          todayData.clear();
          _currentPage = 1;
          _totalPages = 1;
          _totalCount = 0;
          _nextUrl = null;
          _prevUrl = null;
          _hasAppended = false;
        });
      } else {
        _safeSetState(() {
          if (append) {
            _isLoadingNext = true;
          } else {
            _isLoading = true;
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
        ).showSnackBar(const SnackBar(content: Text('Auth token missing')));
        _safeSetState(() {
          _isLoading = false;
          _isLoadingNext = false;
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
        throw Exception('HTTP ${resp.statusCode}');
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(resp.body);
      } catch (_) {
        throw Exception('Invalid server JSON');
      }

      List dataList;
      if (decoded is Map &&
          decoded['results'] is Map &&
          (decoded['results'] as Map)['data'] is List) {
        dataList = ((decoded['results'] as Map)['data'] as List);
      } else if (decoded is Map && decoded['data'] is List) {
        dataList = decoded['data'] as List;
      } else if (decoded is Map && decoded['results'] is List) {
        dataList = decoded['results'] as List;
      } else if (decoded is List) {
        dataList = decoded;
      } else if (decoded is Map) {
        final firstList = decoded.values.firstWhere(
          (v) => v is List,
          orElse: () => const [],
        );
        dataList = (firstList is List) ? firstList : const [];
      } else {
        dataList = const [];
      }

      final mapped = dataList.map<Map<String, String>>((raw) {
        final m = (raw as Map).cast<String, dynamic>();

        final id = (m['id'] ?? m['enquiry_id'] ?? m['pk'] ?? '').toString();

        final name =
            (m['name'] ??
                    m['customer_name'] ??
                    m['applicant_name'] ??
                    m['full_name'] ??
                    'Unknown')
                .toString();

        final status =
            (m['is_status_display'] ??
                    m['status_display'] ??
                    m['ui_status'] ??
                    m['status'] ??
                    m['state'] ??
                    'Active')
                .toString();

        final phone =
            (m['mobile_number'] ??
                    m['phone'] ??
                    m['mobile'] ??
                    m['official_contact_number'] ??
                    m['business_contact_number'] ??
                    m['phone_number'] ??
                    '')
                .toString();

        return {'id': id, 'name': name, 'status': status, 'phone': phone};
      }).toList();

      final nextUrl = (decoded is Map) ? _cleanPageUrl(decoded['next']) : null;
      final prevUrl = (decoded is Map)
          ? _cleanPageUrl(decoded['previous'])
          : null;

      int currentPage = _currentPage;
      int totalPages = _totalPages;
      int totalCount = _totalCount;

      if (decoded is Map) {
        final cp = decoded['current_page'] ?? decoded['page'];
        if (cp is num) {
          currentPage = cp.toInt();
        } else if (cp is String) {
          currentPage = int.tryParse(cp) ?? currentPage;
        }

        final tp = decoded['total_pages'];
        if (tp is num) totalPages = tp.toInt();

        final tc =
            decoded['total_count'] ?? decoded['count'] ?? decoded['total'];
        if (tc is num) totalCount = tc.toInt();

        if (totalPages <= 1 && totalCount > 0 && _pageSize > 0) {
          final calc = ((totalCount + _pageSize - 1) ~/ _pageSize);
          totalPages = calc == 0 ? 1 : calc;
        }
      }

      if (!mounted || reqId != _activeReq) return;

      _safeSetState(() {
        if (append) {
          todayData.addAll(mapped);
          _hasAppended = true;
        } else {
          todayData = mapped;
        }

        _nextUrl = nextUrl;
        _prevUrl = prevUrl;
        _currentPage = currentPage;
        _totalPages = totalPages;
        _totalCount = totalCount;

        _isLoading = false;
        _isLoadingNext = false;
      });
    } catch (e) {
      if (!mounted || reqId != _activeReq) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to load: $e')));
      _safeSetState(() {
        _isLoading = false;
        _isLoadingNext = false;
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
      await _loadToday(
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
      await _loadToday(url: _pageUrlFor(prevPage), append: false, reset: false);
    } finally {
      _pagingBusy = false;
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadToday(url: _pageUrl(1), append: false, reset: true);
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
      FollowUpBus.emit(FollowUpEvent(enquiryId, uiStatus));

      if (!mounted) return;
      Navigator.of(context).maybePop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPrevSafe = (_cleanPageUrl(_prevUrl) != null) || (_currentPage > 1);
    final hasNextSafe =
        (_cleanPageUrl(_nextUrl) != null) || (_currentPage < _totalPages);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0097DA),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "Today Enquires",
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _resetToFirstPage,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                scrollDirection: Axis.vertical,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchController,
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            labelText: 'Search by name',
                            labelStyle: const TextStyle(
                              color: Colors.black,
                              fontSize: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.search,
                              color: Colors.black,
                              size: 20,
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 12,
                            ),
                            border: const OutlineInputBorder(),
                            enabledBorder: const OutlineInputBorder(),
                            focusedBorder: const OutlineInputBorder(
                              borderSide: BorderSide(color: Colors.black),
                            ),
                          ),
                          onChanged: (value) =>
                              _safeSetState(() => _searchQuery = value),
                        ),
                      ),
                    ),

                    SizedBox(
                      width: MediaQuery.of(context).size.width,
                      child: Table(
                        border: TableBorder.all(color: Colors.grey, width: 1),
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        columnWidths: const {
                          0: FlexColumnWidth(1),
                          1: FlexColumnWidth(4),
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
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Center(
                                  child: Text(
                                    'Name',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Center(
                                  child: Text(
                                    'Status',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsets.all(8.0),
                                child: Center(
                                  child: Text(
                                    'Action',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          ...filteredData.asMap().entries.map((entry) {
                            final i = entry.key;
                            final item = entry.value;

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
                                    child: Text(item['name'] ?? ''),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8.0),
                                  child: Center(
                                    child: Text(item['status'] ?? ''),
                                  ),
                                ),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: ElevatedButton(
                                        onPressed: () =>
                                            _showFollowUpDialog(context, item),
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
                                        onPressed: () async {
                                          final id = item['id'];
                                          final url =
                                              ApiConstants.getEnquiryById(id!);

                                          final prefs =
                                              await SharedPreferences.getInstance();
                                          final token = prefs.getString(
                                            'access_token',
                                          );

                                          if (token == null) {
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Access token missing',
                                                ),
                                              ),
                                            );
                                            return;
                                          }

                                          try {
                                            final response = await client.get(
                                              Uri.parse(url),
                                              headers: {
                                                'Authorization':
                                                    'Bearer $token',
                                                'Content-Type':
                                                    'application/json',
                                              },
                                            );

                                            if (response.statusCode == 200) {
                                              final json = jsonDecode(
                                                response.body,
                                              );
                                              if (json['success'] == true &&
                                                  json['data'] != null) {
                                                if (!context.mounted) return;
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        ApplicationDetailsPage(
                                                          applicationData:
                                                              json['data'],
                                                        ),
                                                  ),
                                                );
                                              } else {
                                                throw Exception(
                                                  'Unexpected response structure',
                                                );
                                              }
                                            } else {
                                              throw Exception(
                                                'Failed to load details: ${response.statusCode}',
                                              );
                                            }
                                          } catch (e) {
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text('Error: $e'),
                                              ),
                                            );
                                          }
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
                                          final Uri phoneUri = Uri(
                                            scheme: 'tel',
                                            path: item['phone'],
                                          );
                                          if (await canLaunchUrl(phoneUri)) {
                                            await launchUrl(phoneUri);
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
                                          final int enquiryId =
                                              int.tryParse(item['id'] ?? '0') ??
                                              0;
                                          final String enquiryName =
                                              item['name'] ?? '';

                                          showDialog(
                                            context: context,
                                            builder: (_) => AssignedEmployeeDialog(
                                              enquiryItem: {
                                                'id': enquiryId,
                                                'name': enquiryName,
                                              },
                                              employeeMap: employeeMap,
                                              rowIndex: i,
                                              onAssign:
                                                  (
                                                    enquiryId,
                                                    employeeId,
                                                    remark,
                                                  ) {
                                                    final newAssigneeName =
                                                        employeeMap.keys
                                                            .firstWhere(
                                                              (k) =>
                                                                  employeeMap[k] ==
                                                                  employeeId,
                                                              orElse: () =>
                                                                  "<unknown>",
                                                            );

                                                    _safeSetState(() {
                                                      final idx = filteredData
                                                          .indexWhere(
                                                            (r) =>
                                                                r['id'] ==
                                                                item['id'],
                                                          );
                                                      if (idx != -1) {
                                                        filteredData[idx]['assignedTo'] =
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
                      isLoadingNext: _isLoadingNext,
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
              ),
            ),
    );
  }

  void _showFollowUpDialog(BuildContext context, Map<String, String> item) {
    final TextEditingController dateController = TextEditingController();
    final TextEditingController remarkController = TextEditingController();

    String selectedStatus = item['status'] ?? 'Active';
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
                item['name'] ?? '',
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
              style: ElevatedButton.styleFrom(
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

                await _submitFollowUpUpdate(
                  enquiryId: int.tryParse(item['id'] ?? '0') ?? 0,
                  nextFollowUpDate: nextDate,
                  uiStatus: selectedStatus,
                  remark: remarkController.text.trim(),
                  ctx: context,
                );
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
