import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/active_page.dart';
import 'package:berarlead/pages/application_details_page.dart';
import 'package:berarlead/widgets/pagination_page.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ClosedPage extends StatefulWidget {
  const ClosedPage({super.key});

  @override
  State<ClosedPage> createState() => _ClosedPageState();
}

class _ClosedPageState extends State<ClosedPage> {
  final client = HttpService().client;

  List<Map<String, dynamic>> _closedData = [];
  List<Map<String, dynamic>> _filtered = [];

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
    _loadClosed(reset: true);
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
        _filtered = List<Map<String, dynamic>>.from(_closedData);
      } else {
        _filtered = _closedData.where((row) {
          final name = (row['name'] ?? '').toString().toLowerCase();
          final phone = (row['phone'] ?? '').toString().toLowerCase();
          return name.contains(q) || phone.contains(q);
        }).toList();
      }
    });
  }

  String _firstPageUrl() {
    final base = ApiConstants.getClosedEnquiries();
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}page=$_page&page_size=$_pageSize';
  }

  Future<void> _loadClosed({
    String? url,
    bool append = false,
    bool reset = false,
  }) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;

        _closedData.clear();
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
          'Failed to fetch closed enquiries (${resp.statusCode})',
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
        final name = (enquiry['name'] ?? enquiry['customer_name'] ?? '')
            .toString();
        final phone = (enquiry['mobile_number'] ?? enquiry['phone'] ?? '')
            .toString();

        rows.add({
          'name': name,
          'status': 'Closed',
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
          _closedData.addAll(rows);
          _hasAppended = true;
        } else {
          _closedData = rows;
        }
        _filtered = List<Map<String, dynamic>>.from(_closedData);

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
      await _loadClosed(url: _nextUrl, append: append, reset: false);
    } else {
      _page++;
      final base = ApiConstants.getClosedEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadClosed(url: url, append: append, reset: false);
    }
  }

  Future<void> _goToPrevPage() async {
    if (_prevUrl != null) {
      await _loadClosed(url: _prevUrl, append: false, reset: false);
    } else {
      if (_page > 1) _page--;
      final base = ApiConstants.getClosedEnquiries();
      final sep = base.contains('?') ? '&' : '?';
      final url = '$base${sep}page=$_page&page_size=$_pageSize';
      await _loadClosed(url: url, append: false, reset: false);
    }
  }

  Future<void> _resetToFirstPage() async {
    await _loadClosed(url: _firstPageUrl(), append: false, reset: true);
  }

  Future<void> _reopenEnquiry({
    required int enquiryId,
    required String remark,
    required BuildContext dialogCtx,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Auth token missing')));
        }
        return;
      }

      final url = ApiConstants.reopenEnquiry(enquiryId);
      final body = {"reopen": true, "remark": remark.trim()};

      final resp = await client.post(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      final ok =
          resp.statusCode == 200 ||
          resp.statusCode == 201 ||
          resp.statusCode == 204;
      if (!ok) {
        String msg = 'Failed to reopen (${resp.statusCode})';
        try {
          final decoded = jsonDecode(resp.body);
          if (decoded is Map && decoded['message'] != null) {
            msg = decoded['message'].toString();
          }
        } catch (_) {}
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(msg)));
        }
        return;
      }

      if (!context.mounted) return;
      if (Navigator.of(dialogCtx).canPop()) {
        Navigator.of(dialogCtx).pop();
      }

      if (mounted) {
        setState(() {
          _closedData.removeWhere(
            (r) => (r['enquiry']?['id'] as int?) == enquiryId,
          );
          _filter();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Moved to Active'),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );

        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ActivePage()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {}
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
              child: Text('No closed enquiries.'),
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
                      1: FlexColumnWidth(4.5),
                      2: FlexColumnWidth(2),
                      3: FlexColumnWidth(3.5),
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
                        final index = entry.key;
                        final item = entry.value;

                        final appendView = _hasAppended;
                        final srNo = appendView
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
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: ElevatedButton(
                                    onPressed: () =>
                                        _showClosedDialog(context, index),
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
                                      final phone = (item['phone'] ?? '')
                                          .toString();
                                      final uri = Uri(
                                        scheme: 'tel',
                                        path: phone,
                                      );
                                      if (await canLaunchUrl(uri)) {
                                        await launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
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
        title: const Text('Closed', style: TextStyle(color: Colors.white)),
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

  void _showClosedDialog(BuildContext context, int index) {
    final TextEditingController remarkController = TextEditingController();
    String selectedStatus = 'Reopen';
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Column(
          children: [
            const Text(
              'Closed',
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
                  decoration: const InputDecoration(
                    labelText: 'Status',
                    labelStyle: TextStyle(color: Colors.black),
                    border: OutlineInputBorder(),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.black),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.black, width: 1),
                    ),
                  ),
                  items: const ['Reopen']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => selectedStatus = v!,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: remarkController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Remark',
                    labelStyle: TextStyle(color: Colors.black),
                    border: OutlineInputBorder(),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.black),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.black, width: 1),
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
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;

              final enquiryId =
                  (_filtered[index]['enquiry']?['id'] as int?) ?? 0;
              if (enquiryId == 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Missing enquiry id')),
                );
                return;
              }

              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) =>
                    const Center(child: CircularProgressIndicator()),
              );
              try {
                await _reopenEnquiry(
                  enquiryId: enquiryId,
                  remark: remarkController.text,
                  dialogCtx: ctx,
                );
              } finally {
                if (context.mounted) {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0097DA),
            ),
            child: const Text('Submit', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
