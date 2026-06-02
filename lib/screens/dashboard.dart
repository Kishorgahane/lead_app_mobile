import 'dart:async';
import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/pages/incomplete_all_page.dart';
import 'package:berarlead/pages/incomplete_today_page.dart';
import 'package:berarlead/pages/tickets.dart';
import 'package:berarlead/pages/today_enquries.dart';
import 'package:flutter/material.dart';
import 'package:berarlead/layout/header.dart';
import 'package:berarlead/pages/active_page.dart';
import 'package:berarlead/pages/all_enquires.dart';
import 'package:berarlead/pages/assigned_page.dart';
import 'package:berarlead/pages/closed_page.dart';
import 'package:berarlead/pages/follow_up_table_page.dart';
import 'package:berarlead/pages/personal_details_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:berarlead/utils/follow_up_bus.dart';

class DashboardPage extends StatefulWidget {
  final int enquiryId;
  const DashboardPage({super.key, required this.enquiryId});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int totalEnquiryCount = 0;
  int activeCount = 0;
  int closedCount = 0;
  int followUpCount = 0;
  int assignedCount = 0;
  int ticketsCount = 0;
  int allIncompleteCount = 0;
  int todayIncompleteCount = 0;
  int todayCount = 0;

  final client = HttpService().client;
  StreamSubscription? _fuSub;

  @override
  void initState() {
    super.initState();
    _refreshCounts();

    _fuSub = FollowUpBus.stream.listen((event) async {
      await _refreshCounts();
    });
  }

  @override
  void dispose() {
    _fuSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshCounts() async {
    await Future.wait([
      fetchAllEnquiriesCount(),
      fetchActiveEnquiryCount(),
      fetchClosedEnquiryCount(),
      fetchFollowupEnquiryCount(),
      fetchAssignedLeadCount(),
      fetchTicketsCount(),
      fetchAllIncompleteCount(),
      fetchTodayIncompleteCount(),
      fetchTodayCount(),
    ]);
  }

  Future<int> _getCount({required String url, required String jsonKey}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        return 0;
      }

      final response = await client.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (response.statusCode != 200) return 0;

      final decoded = json.decode(response.body);

      if (decoded is List) {
        final len = decoded.length;

        return len;
      }

      if (decoded is! Map) return 0;

      final success = decoded['success'];
      if (success is bool && !success) {
        return 0;
      }

      int? extractIntByPath(Map root, String path) {
        dynamic node = root;
        for (final part in path.split('.')) {
          if (node is Map && node.containsKey(part)) {
            node = node[part];
          } else {
            node = null;
            break;
          }
        }
        if (node == null) return null;

        if (node is int) return node;
        if (node is double) return node.toInt();
        if (node is String) {
          final trimmed = node.trim();
          final asInt = int.tryParse(trimmed);
          if (asInt != null) return asInt;
          final asDouble = double.tryParse(trimmed);
          if (asDouble != null) return asDouble.toInt();
        }
        if (node is List) {
          return node.length;
        }
        return null;
      }

      int? value = extractIntByPath(decoded, jsonKey);

      value ??= extractIntByPath(decoded, 'data.$jsonKey');
      value ??= extractIntByPath(decoded, 'data.count');
      value ??= extractIntByPath(decoded, 'total_count');
      value ??= extractIntByPath(decoded, 'count');

      if (value == null) {
        final dataNode = decoded['data'];
        if (dataNode is List) {
          value = dataNode.length;
        }
      }

      if (value == null) {
        return 0;
      }

      return value;
    } catch (e) {
      return 0;
    }
  }

  Future<void> fetchAllEnquiriesCount() async {
    final url = ApiConstants.countAllEnquiries();
    final count = await _getCount(url: url, jsonKey: 'total_counts');
    if (mounted) setState(() => totalEnquiryCount = count);
  }

  Future<void> fetchActiveEnquiryCount() async {
    final url = ApiConstants.countAllActive();
    final count = await _getCount(url: url, jsonKey: 'total_count');
    if (mounted) setState(() => activeCount = count);
  }

  Future<void> fetchClosedEnquiryCount() async {
    final url = ApiConstants.countAllClosed();
    final count = await _getCount(url: url, jsonKey: 'total_count');
    if (mounted) setState(() => closedCount = count);
  }

  Future<void> fetchFollowupEnquiryCount() async {
    final url = ApiConstants.countAllFollowUp();
    final count = await _getCount(url: url, jsonKey: 'total_count');
    if (mounted) setState(() => followUpCount = count);
  }

  Future<void> fetchAllIncompleteCount() async {
    final count = await _getCount(
      url: ApiConstants.allCounts(),
      jsonKey: 'total_draft_count',
    );
    if (mounted) setState(() => allIncompleteCount = count);
  }

  Future<void> fetchTodayIncompleteCount() async {
    final count = await _getCount(
      url: ApiConstants.allCounts(),
      jsonKey: 'today_draft_count',
    );
    if (mounted) setState(() => todayIncompleteCount = count);
  }

  Future<void> fetchTodayCount() async {
    final count = await _getCount(
      url: ApiConstants.allCounts(),
      jsonKey: 'today_created_count',
    );
    if (mounted) setState(() => todayCount = count);
  }

  Future<void> fetchAssignedLeadCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');

      int? employeeId =
          prefs.getInt('employee_id') ??
          int.tryParse(prefs.getString('employee_id') ?? '');
      int? branchId =
          prefs.getInt('branch_id') ??
          int.tryParse(prefs.getString('branch_id') ?? '');

      if (token == null) {
        if (mounted) setState(() => assignedCount = 0);
        return;
      }

      final query = <String, String>{'count_only': 'true'};
      query['employee_id'] = '$employeeId';
      query['branch_id'] = '$branchId';

      final url = ApiConstants.countAssignedLeads(
        employeeId: employeeId,
        branchId: branchId,
        countOnly: true,
      );

      final resp = await client.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Cache-Control': 'no-cache, no-store, must-revalidate',
          'Pragma': 'no-cache',
          'Expires': '0',
        },
      );

      int count = 0;
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);

        if (decoded is List) {
          count = decoded.length;
        }

        if (decoded is Map) {
          dynamic v;

          v = decoded['total_count'] ?? decoded['count'];
          if (v == null && decoded['data'] is Map) {
            final data = decoded['data'] as Map;
            v = data['total_count'] ?? data['count'];
            if (v == null && data['results'] is List) {
              v = (data['results'] as List).length;
            }
            if (v == null && data['items'] is List) {
              v = (data['items'] as List).length;
            }
          }
          if (v == null && decoded['results'] is List) {
            v = (decoded['results'] as List).length;
          }
          if (v == null && decoded['items'] is List) {
            v = (decoded['items'] as List).length;
          }

          if (v is int) {
            count = v;
          } else if (v is num) {
            count = v.toInt();
          } else if (v is String) {
            count = int.tryParse(v) ?? 0;
          }
        }
      }

      if (mounted) setState(() => assignedCount = count);
    } catch (e) {
      if (mounted) setState(() => assignedCount = 0);
    }
  }

  Future<void> fetchTicketsCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('access_token');
      if (token == null) {
        if (mounted) setState(() => ticketsCount = 0);
        return;
      }

      final int? employeeId =
          prefs.getInt('employee_id') ??
          int.tryParse(prefs.getString('employee_id') ?? '');

      final url = ApiConstants.countTickets(
        countOnly: true,
        employeeId: employeeId,
      );

      final resp = await client.get(
        Uri.parse(url),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      );

      int count = 0;
      if (resp.statusCode == 200) {
        final decoded = json.decode(resp.body);

        if (decoded is Map<String, dynamic>) {
          dynamic v =
              decoded['total_counts'] ??
              decoded['total_count'] ??
              decoded['count'];

          if (v == null && decoded['data'] is Map) {
            final data = decoded['data'] as Map;
            v = data['total_counts'] ?? data['total_count'] ?? data['count'];
            if (v == null && data['results'] is List) {
              v = (data['results'] as List).length;
            }
            if (v == null && data['items'] is List) {
              v = (data['items'] as List).length;
            }
          }
          if (v == null && decoded['results'] is List) {
            v = (decoded['results'] as List).length;
          }
          if (v == null && decoded['items'] is List) {
            v = (decoded['items'] as List).length;
          }

          if (v is int) {
            count = v;
          } else if (v is num) {
            count = v.toInt();
          } else if (v is String) {
            count = int.tryParse(v) ?? 0;
          }
        } else if (decoded is List) {
          count = decoded.length;
        }
      }
      if (mounted) setState(() => ticketsCount = count);
    } catch (e) {
      if (mounted) setState(() => ticketsCount = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> dashboardItems = [
      {'label': 'New\nEnquiry', 'icon': Icons.note_add},
      {
        'label': 'All Enquires',
        'icon': Icons.assignment,
        'badge': totalEnquiryCount,
      },
      {'label': 'Active', 'icon': Icons.play_arrow, 'badge': activeCount},
      {'label': 'Closed', 'icon': Icons.close, 'badge': closedCount},
      {
        'label': "Today's\nFollow-up",
        'icon': Icons.event_available,
        'badge': followUpCount,
      },
      {
        'label': 'Refer/\nAssigned',
        'icon': Icons.forward,
        'badge': assignedCount,
      },
      {'label': 'Today\nEnquires', 'icon': Icons.today, 'badge': todayCount},

      {
        'label': 'All\nIncomplete',
        'icon': Icons.pending_actions,
        'badge': allIncompleteCount,
      },
      {
        'label': 'Today\nIncomplete',
        'icon': Icons.incomplete_circle,
        'badge': todayIncompleteCount,
      },
      {
        'label': 'Tickets',
        'icon': Icons.confirmation_number,
        'badge': ticketsCount,
      },
    ];

    return PopScope(
      canPop: false,
      child: Scaffold(
        drawer: buildCustomDrawer(context),
        appBar: buildAppBar(context),
        body: Padding(
          padding: const EdgeInsets.all(8.0),
          child: GridView.builder(
            itemCount: dashboardItems.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final item = dashboardItems[index];
              return DashboardCard(
                icon: item['icon'],
                label: item['label'],
                badgeCount: item['badge'],
                onTap: () async {
                  if (item['label'].contains('Enquiry')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            PersonalDetailsPage(enquiryId: widget.enquiryId),
                      ),
                    );
                  } else if (item['label'].contains('All Enquires')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const AllEnquiresPage(),
                      ),
                    );
                  } else if (item['label'].contains('Follow-up')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const FollowUpTablePage(),
                      ),
                    );
                  } else if (item['label'].contains('Active')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ActivePage(),
                      ),
                    );
                  } else if (item['label'].contains('Closed')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ClosedPage(),
                      ),
                    );
                  } else if (item['label'].contains('Tickets')) {
                    final created = await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => TicketsPage()),
                    );
                    if (created == true) {
                      await fetchTicketsCount();
                    }
                    await _refreshCounts();
                  } else if (item['label'].contains('Assigned')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => AssignedPage()),
                    );
                  } else if (item['label'].contains('All\nIncomplete')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => IncompletePage()),
                    );
                  } else if (item['label'].contains('Today\nIncomplete')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => IncompleteTodayPage(),
                      ),
                    );
                  } else if (item['label'].contains('Today\nEnquires')) {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => TodayEnquires()),
                    );
                  }

                  await _refreshCounts();
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

class DashboardCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final int? badgeCount;
  final VoidCallback onTap;

  const DashboardCard({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeCount,
    super.key,
  });

  @override
  State<DashboardCard> createState() => _DashboardCardState();
}

class _DashboardCardState extends State<DashboardCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);

    _pulse = Tween<double>(
      begin: 1.0,
      end: 1.2,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFEBF8FF), Color(0xFFD0F0FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.shade300,
                blurRadius: 4,
                offset: const Offset(2, 3),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ScaleTransition(
                      scale: widget.badgeCount != null
                          ? _pulse
                          : const AlwaysStoppedAnimation(1.0),
                      child: Icon(
                        widget.icon,
                        size: 32,
                        color: const Color(0xFF0097DA),
                      ),
                    ),
                    if (widget.badgeCount != null && widget.badgeCount! > 0)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            widget.badgeCount! > 99
                                ? '99+'
                                : '${widget.badgeCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0097DA),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
