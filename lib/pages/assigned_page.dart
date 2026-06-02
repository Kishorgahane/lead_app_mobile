import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/application_details_page.dart';
import 'package:berarlead/pages/assigned_employee_page.dart';
import 'package:berarlead/widgets/pagination_page.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class AssignedPage extends StatefulWidget {
  const AssignedPage({super.key});

  @override
  State<AssignedPage> createState() => _AssignedPageState();
}

class _AssignedPageState extends State<AssignedPage> {
  final client = HttpService().client;

  // data
  List<Map<String, String>> _assignData = [];
  List<Map<String, String>> _filteredAssignData = [];

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> employees = [];
  Map<String, int> employeeMap = {};
  Map<String, String> cachedAssignments = {};

  // ui flags
  bool _isLoading = true;
  bool _loadingNext = false;

  // pagination meta
  String? _nextUrl;
  String? _prevUrl;
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;
  final int _pageSize = 20;
  bool _hasAppended = false;

  // guards
  int _reqGuard = 0; // ignore late responses
  bool _pagingBusy = false;

  @override
  void initState() {
    super.initState();
    _fetchAssigned(reset: true);
    _searchController.addListener(_filterAssignedList);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterAssignedList);
    _searchController.dispose();
    _reqGuard++; // invalidate in-flight loads
    super.dispose();
  }

  // ---------- helpers ----------
  void _filterAssignedList() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredAssignData = List<Map<String, String>>.from(_assignData);
      } else {
        _filteredAssignData = _assignData.where((item) {
          final name = item['name']?.toLowerCase() ?? '';
          final assignedTo = item['assignedTo']?.toLowerCase() ?? '';
          return name.contains(query) || assignedTo.contains(query);
        }).toList();
      }
    });
  }

  void _safeSet(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  String? _cleanLink(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty || s.toLowerCase() == 'null') return null;
    return s;
  }

  int? _pageFromLink(String? link) {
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

  String _pageUrl(int page) {
    final base = ApiConstants.getAssigned();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$page&page_size=$_pageSize';
  }

  String _firstPageUrl() => _pageUrl(1);

  // ---------- data loader ----------
  Future<void> _fetchAssigned({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    final guard = ++_reqGuard;

    if (reset) {
      _safeSet(() {
        _isLoading = true;

        _assignData.clear();
        _filteredAssignData.clear();

        _currentPage = 1;
        _totalPages = 1;
        _totalCount = 0;
        _nextUrl = null;
        _prevUrl = null;

        _hasAppended = false;
      });
    } else {
      _safeSet(() {
        if (append) {
          _loadingNext = true;
        } else {
          _isLoading = true;
          _hasAppended = false;
        }
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || guard != _reqGuard) return;

      final token = prefs.getString('access_token');
      if (token == null) {
        _safeSet(() {
          _isLoading = false;
          _loadingNext = false;
        });
        return;
      }

      final requestUrl = url ?? _firstPageUrl();

      final response = await client.get(
        Uri.parse(requestUrl),
        headers: {
          "Authorization": "Bearer $token",
          "Content-Type": "application/json",
          "Accept": "application/json",
        },
      );
      if (!mounted || guard != _reqGuard) return;

      if (response.statusCode != 200) {
        _safeSet(() {
          _isLoading = false;
          _loadingNext = false;
        });
        return;
      }

      dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        _safeSet(() {
          _isLoading = false;
          _loadingNext = false;
        });
        return;
      }

      List<dynamic> rows = [];
      if (decoded is Map &&
          decoded['results'] is Map &&
          (decoded['results'] as Map)['data'] is List) {
        rows = ((decoded['results'] as Map)['data'] as List);
      } else if (decoded is Map && decoded['results'] is List) {
        rows = List<dynamic>.from(decoded['results']);
      } else if (decoded is Map && decoded['data'] is List) {
        rows = List<dynamic>.from(decoded['data']);
      } else if (decoded is Map) {
        final possibleKeys = ['items', 'records', 'payload', 'response'];
        for (final k in possibleKeys) {
          if (decoded[k] is List) {
            rows = List<dynamic>.from(decoded[k]);
            break;
          }
        }
        if (rows.isEmpty) {
          final firstList = decoded.values.firstWhere(
            (v) => v is List,
            orElse: () => const [],
          );
          rows = firstList is List
              ? List<dynamic>.from(firstList)
              : <dynamic>[];
        }
      } else if (decoded is List) {
        rows = decoded;
      }

      final mapped = rows.map<Map<String, String>>((item) {
        if (item is Map) {
          final phone = (item['mobile_number'] ?? item['phone'] ?? '')
              .toString();
          return {
            'id': (item['id'] ?? item['ID'] ?? item['uuid'] ?? '').toString(),
            'name': (item['name'] ?? item['full_name'] ?? item['title'] ?? '')
                .toString(),
            'assignedTo':
                (item['assigned_to'] ??
                        item['assignee'] ??
                        item['assignedTo'] ??
                        '')
                    .toString(),
            'phone': phone,
          };
        }
        return {
          'id': '',
          'name': item.toString(),
          'assignedTo': '',
          'phone': '',
        };
      }).toList();

      // pagination meta
      final nextUrl = (decoded is Map) ? _cleanLink(decoded['next']) : null;
      final prevUrl = (decoded is Map) ? _cleanLink(decoded['previous']) : null;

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

        if ((totalPages <= 1) && totalCount > 0) {
          final calc = ((totalCount + _pageSize - 1) ~/ _pageSize);
          totalPages = calc == 0 ? 1 : calc;
        }
      }

      // When API doesn't send page_size for first page, use the mapped length for table SR no math
      // (PaginationPage को हम safe hasPrev/Next से drive करेंगे)
      _safeSet(() {
        if (append) {
          _assignData.addAll(mapped);
          _hasAppended = true;
        } else {
          _assignData = mapped;
        }
        _filteredAssignData = List<Map<String, String>>.from(_assignData);

        _nextUrl = nextUrl;
        _prevUrl = prevUrl;
        _currentPage = currentPage;
        _totalPages = totalPages;
        _totalCount = totalCount;

        _isLoading = false;
        _loadingNext = false;
      });
    } catch (_) {
      if (!mounted || guard != _reqGuard) return;
      _safeSet(() {
        _isLoading = false;
        _loadingNext = false;
      });
    }
  }

  // ---------- paging ----------
  Future<void> _goToNextPage({bool append = false}) async {
    if (_pagingBusy) return;
    _pagingBusy = true;
    try {
      final nextPage =
          _pageFromLink(_nextUrl) ??
          ((_currentPage < _totalPages) ? (_currentPage + 1) : _currentPage);
      await _fetchAssigned(
        url: _pageUrl(nextPage),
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
          _pageFromLink(_prevUrl) ??
          ((_currentPage > 1) ? (_currentPage - 1) : 1);
      await _fetchAssigned(
        url: _pageUrl(prevPage),
        append: false,
        reset: false,
      );
    } finally {
      _pagingBusy = false;
    }
  }

  Future<void> _resetToFirstPage() async {
    await _fetchAssigned(url: _firstPageUrl(), append: false, reset: true);
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0097DA),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: const Text('Assigned', style: TextStyle(color: Colors.white)),
          actions: [
            IconButton(
              tooltip: 'Refresh first page',
              onPressed: _resetToFirstPage,
              icon: const Icon(Icons.refresh, color: Colors.white),
            ),
          ],
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final activeList = _filteredAssignData.asMap().entries.toList();

    final hasPrevSafe = (_cleanLink(_prevUrl) != null) || (_currentPage > 1);
    final hasNextSafe =
        (_cleanLink(_nextUrl) != null) || (_currentPage < _totalPages);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0097DA),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Assigned', style: TextStyle(color: Colors.white)),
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
                      labelText: 'Search by name',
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
                        borderSide: BorderSide(color: Colors.black, width: 1.0),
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
                    1: FlexColumnWidth(2),
                    2: FlexColumnWidth(2),
                    3: FlexColumnWidth(3),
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
                              'Assigned To',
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
                    ...activeList.map((entry) {
                      final index = entry.key;
                      final item = entry.value;

                      final srNo = _hasAppended
                          ? (index + 1)
                          : (((_currentPage - 1) * _pageSize) + index + 1);

                      return TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Center(child: Text('$srNo')),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Center(child: Text(item['name'] ?? '')),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Center(
                              child: Text(item['assignedTo'] ?? ''),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: ElevatedButton(
                                  onPressed: () {},
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF0DCAF0),
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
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
                                    if (id == null || id.isEmpty) return;
                                    final url = ApiConstants.getEnquiryById(id);

                                    SharedPreferences prefs =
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
                                          content: Text('Access token missing'),
                                        ),
                                      );
                                      return;
                                    }

                                    try {
                                      final res = await client.get(
                                        Uri.parse(url),
                                        headers: {
                                          'Authorization': 'Bearer $token',
                                          'Content-Type': 'application/json',
                                        },
                                      );

                                      if (res.statusCode == 200) {
                                        final json = jsonDecode(res.body);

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
                                          'Failed to load details: ${res.statusCode}',
                                        );
                                      }
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(content: Text('Error: $e')),
                                      );
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue,
                                    padding: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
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
                                      borderRadius: BorderRadius.circular(6),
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
                                    final enquiryId =
                                        int.tryParse(item['id'] ?? '0') ?? 0;
                                    final enquiryName = item['name'] ?? '';

                                    showDialog(
                                      context: context,
                                      builder: (_) => AssignedEmployeeDialog(
                                        enquiryItem: {
                                          'id': enquiryId,
                                          'name': enquiryName,
                                        },
                                        employeeMap: employeeMap,
                                        rowIndex: index,
                                        onAssign: (enquiryId, employeeId, remark) {
                                          final newAssigneeName = employeeMap
                                              .keys
                                              .firstWhere(
                                                (k) =>
                                                    employeeMap[k] ==
                                                    employeeId,
                                                orElse: () => "<unknown>",
                                              );

                                          setState(() {
                                            _filteredAssignData[index]['assignedTo'] =
                                                newAssigneeName;

                                            final backingIdx = _assignData
                                                .indexWhere(
                                                  (r) => r['id'] == item['id'],
                                                );
                                            if (backingIdx != -1) {
                                              _assignData[backingIdx]['assignedTo'] =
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
                                      borderRadius: BorderRadius.circular(6),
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
        ),
      ),
    );
  }
}
