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
import 'dart:async';

class AllEnquiresPage extends StatefulWidget {
  const AllEnquiresPage({super.key});

  @override
  State<AllEnquiresPage> createState() => AllEnquiresPageState();
}

class AllEnquiresPageState extends State<AllEnquiresPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _isLoading = true;
  bool _isLoadingNext = false;

  StreamSubscription<FollowUpEvent>? _sub;
  final client = HttpService().client;

  List<Map<String, String>> allenquiresData = [];
  List<Map<String, String>> get filteredData {
    if (_searchQuery.isEmpty) return allenquiresData;
    return allenquiresData
        .where(
          (item) => (item['name'] ?? '').toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ),
        )
        .toList();
  }

  Map<String, int> employeeMap = {};
  List<Map<String, String>> assignData = [];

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
    _loadPage(reset: true);

    _sub = FollowUpBus.stream.listen((e) {
      final idx = allenquiresData.indexWhere(
        (it) => it['id'] == e.enquiryId.toString(),
      );
      if (idx != -1) {
        setState(() {
          allenquiresData[idx]['status'] = e.uiStatus;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String _firstPageUrl() {
    final base = ApiConstants.getAllEnquiries();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$_page&page_size=$_pageSize';
  }

  Future<void> _loadPage({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    try {
      if (reset) {
        setState(() {
          _isLoading = true;
          allenquiresData.clear();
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
          if (append) {
            _isLoadingNext = true;
          } else {
            _isLoading = true;
            _hasAppended = false;
          }
        });
      }

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Access token not found')));
        setState(() {
          _isLoading = false;
          _isLoadingNext = false;
        });
        return;
      }

      final requestUrl = url ?? _firstPageUrl();

      final res = await client.get(
        Uri.parse(requestUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );
      if (res.statusCode != 200) {
        throw Exception('Failed to load enquiries: ${res.statusCode}');
      }

      dynamic root;
      try {
        root = jsonDecode(res.body);
      } catch (_) {
        throw Exception('Invalid server JSON');
      }

      List all;
      if (root is Map && root['results'] is List) {
        all = root['results'] as List;
      } else if (root is Map && root['data'] is List) {
        all = root['data'] as List;
      } else if (root is List) {
        all = root;
      } else if (root is Map) {
        final firstList = root.values.firstWhere(
          (v) => v is List,
          orElse: () => const [],
        );
        all = (firstList is List) ? firstList : const [];
      } else {
        all = const [];
      }

      final mapped = <Map<String, String>>[];
      for (final entry in all) {
        if (entry is! Map) continue;
        final m = Map<String, dynamic>.from(entry);

        final id = (m['id'] ?? m['enquiry_id'] ?? m['pk'] ?? '').toString();
        final name =
            (m['name'] ?? m['customer_name'] ?? m['full_name'] ?? 'Unknown')
                .toString();

        final rawStatus =
            (m['status'] ??
                    m['is_status'] ??
                    m['status_display'] ??
                    m['is_status_display'])
                ?.toString()
                .trim()
                .toLowerCase();

        final isActive =
            rawStatus == null ||
            rawStatus == '1' ||
            rawStatus == 'active' ||
            rawStatus == 'open' ||
            rawStatus.contains('submit');

        final phone =
            (m['mobile_number'] ??
                    m['phone'] ??
                    m['contact'] ??
                    m['phone_number'] ??
                    '')
                .toString();

        mapped.add({
          'id': id,
          'name': name,
          'status': isActive ? 'Active' : 'Closed',
          'phone': phone,
        });
      }

      String? nextUrl = (root is Map && root['next'] is String)
          ? (root['next'] as String).trim()
          : null;
      String? prevUrl = (root is Map && root['previous'] is String)
          ? (root['previous'] as String).trim()
          : null;

      int currentPage = _currentPage;
      int totalPages = _totalPages;
      int totalCount = _totalCount;
      int pageSize = _pageSize;

      if (root is Map) {
        currentPage = (root['current_page'] is num)
            ? (root['current_page'] as num).toInt()
            : (root['page'] is num)
            ? (root['page'] as num).toInt()
            : int.tryParse(
                    '${root['current_page'] ?? root['page'] ?? _currentPage}',
                  ) ??
                  _currentPage;

        totalPages = (root['total_pages'] is num)
            ? (root['total_pages'] as num).toInt()
            : _totalPages;

        totalCount = (root['total_count'] is num)
            ? (root['total_count'] as num).toInt()
            : (root['count'] is num)
            ? (root['count'] as num).toInt()
            : (root['total'] is num)
            ? (root['total'] as num).toInt()
            : _totalCount;

        pageSize = (root['page_size'] is num)
            ? (root['page_size'] as num).toInt()
            : (root['per_page'] is num)
            ? (root['per_page'] as num).toInt()
            : (root['limit'] is num)
            ? (root['limit'] as num).toInt()
            : _pageSize;

        if ((totalPages == _totalPages || totalPages <= 1) &&
            totalCount > 0 &&
            pageSize > 0) {
          totalPages = ((totalCount + pageSize - 1) ~/ pageSize);
          if (totalPages == 0) totalPages = 1;
        }
      }

      if (!append && currentPage == 1 && pageSize == _pageSize) {
        pageSize = mapped.length;
      }

      setState(() {
        if (append) {
          allenquiresData.addAll(mapped);
          _hasAppended = true;
        } else {
          allenquiresData = mapped;
        }

        _nextUrl = nextUrl;
        _prevUrl = prevUrl;
        _currentPage = currentPage;
        _totalPages = totalPages;
        _totalCount = totalCount;
        _pageSize = pageSize;

        _isLoading = false;
        _isLoadingNext = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
      setState(() {
        _isLoading = false;
        _isLoadingNext = false;
      });
    }
  }

  Future<void> _goToNextPage({bool append = false}) async {
    if (_nextUrl != null) {
      await _loadPage(url: _nextUrl, append: append, reset: false);
    } else {
      _page++;
      final base = ApiConstants.getAllEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadPage(url: url, append: append, reset: false);
    }
  }

  Future<void> _goToPrevPage() async {
    if (_prevUrl != null) {
      await _loadPage(url: _prevUrl, append: false, reset: false);
    } else {
      if (_page > 1) _page--;
      final base = ApiConstants.getAllEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadPage(url: url, append: false, reset: false);
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadPage(url: _firstPageUrl(), append: false, reset: true);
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0097DA),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          "All Enquires",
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
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchController,
                          style: const TextStyle(fontSize: 14),
                          decoration: const InputDecoration(
                            labelText: 'Search by name',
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
                            border: OutlineInputBorder(),
                            enabledBorder: OutlineInputBorder(),
                            focusedBorder: OutlineInputBorder(
                              borderSide: BorderSide(color: Colors.black),
                            ),
                          ),
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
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

                                                    setState(() {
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
                      hasPrev: _prevUrl != null,
                      hasNext: _nextUrl != null,
                      isLoadingNext: _isLoadingNext,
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
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invalid date format')),
                  );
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
