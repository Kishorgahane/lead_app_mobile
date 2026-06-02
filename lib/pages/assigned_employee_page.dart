import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:flutter/material.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Branch {
  final int id;
  final String name;

  Branch({required this.id, required this.name});

  factory Branch.fromJson(Map<String, dynamic> j) {
    final rawId = j['id'];
    final rawName = j['branch_name'] ?? j['name'] ?? j['title'] ?? '';

    return Branch(
      id: int.tryParse(rawId?.toString() ?? '') ?? 0,
      name: rawName.toString(),
    );
  }
}

class Employee {
  final int id;
  final String name;
  final int? branchId;

  Employee({required this.id, required this.name, this.branchId});

  factory Employee.fromJson(Map<String, dynamic> j) {
    return Employee(
      id: int.tryParse(j['id']?.toString() ?? '') ?? 0,
      name: j['name'] ?? j['full_name'] ?? j['employee_name'] ?? 'Unnamed',
      branchId: j['branch_id'] == null
          ? null
          : int.tryParse(j['branch_id'].toString()),
    );
  }
}

class AssignedEmployeeDialog extends StatefulWidget {
  final Map<String, dynamic> enquiryItem;
  final Map<String, int>? employeeMap;
  final int rowIndex;
  final Function(int enquiryId, int employeeId, String remark) onAssign;

  const AssignedEmployeeDialog({
    super.key,
    required this.enquiryItem,
    this.employeeMap,
    required this.onAssign,

    required this.rowIndex,
  });

  @override
  State<AssignedEmployeeDialog> createState() => _AssignedEmployeeDialogState();
}

class _AssignedEmployeeDialogState extends State<AssignedEmployeeDialog> {
  final TextEditingController remarkController = TextEditingController();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  Branch? selectedBranch;
  Employee? selectedEmployee;

  List<Branch> branches = [];
  List<Employee> employees = [];

  bool loadingBranches = false;
  bool loadingEmployees = false;
  String? branchesError;
  String? employeesError;
  bool assigning = false;
  final client = HttpService().client;

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.black),
      border: const OutlineInputBorder(),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.black, width: 1.5),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    setState(() {
      loadingBranches = true;
      branchesError = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("access_token");

      final int enquiryId =
          int.tryParse(widget.enquiryItem['id']?.toString() ?? '') ?? 0;
      if (enquiryId == 0) {
        throw StateError("Invalid enquiry id: ${widget.enquiryItem['id']}");
      }

      final uri = Uri.parse(
        ApiConstants.getBranchEmployees(enquiryId), 
      );

      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      final res = await client.get(uri, headers: headers);

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = json.decode(res.body);

        final raw = data['branches'];
        final List<Branch> fetched = [];

        if (raw is List) {
          for (var e in raw) {
            if (e is Map<String, dynamic>) {
              fetched.add(Branch.fromJson(e));
            } else if (e is String) {
              fetched.add(Branch(id: 0, name: e));
            } else {}
          }
        } else if (raw is Map) {
          raw.forEach((k, v) {
            fetched.add(
              Branch(id: int.tryParse(k.toString()) ?? 0, name: v.toString()),
            );
          });
        } else {
          branchesError = "Unexpected branches format: ${raw.runtimeType}";
        }

        setState(() => branches = fetched);
      } else {
        branchesError = 'Failed to load branches (${res.statusCode})';
      }
    } catch (e) {
      branchesError = 'Failed to load branches: $e';
    } finally {
      setState(() => loadingBranches = false);
    }
  }

  Future<void> _loadEmployeesForBranch(Branch b) async {
    setState(() {
      loadingEmployees = true;
      employeesError = null;
      employees = [];
      selectedEmployee = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString("access_token");
      final uri = Uri.parse(ApiConstants.getEmployees(b.id));

      final headers = {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

      final res = await client.get(uri, headers: headers);

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = json.decode(res.body);
        final List list = (data['employees'] ?? []) as List;
        final fetched = list
            .map((e) => Employee.fromJson(e as Map<String, dynamic>))
            .toList();

        setState(() => employees = fetched);
      } else {
        employeesError = 'Failed to load employees (${res.statusCode})';
      }
    } catch (e) {
      employeesError = 'Failed to load employees: $e';
    } finally {
      setState(() => loadingEmployees = false);
    }
  }

  Future<void> _assignEmployee(int enquiryId) async {
    if (selectedBranch == null || selectedEmployee == null) return;

    final remark = remarkController.text.trim();
    final payload = {
      "enquiry_id": widget.enquiryItem['id'],
      "employee_id": selectedEmployee!.id,
      "branch_id": selectedBranch!.id,
      "remark": remark,
    };

    setState(() => assigning = true);
    try {
      final uri = Uri.parse(ApiConstants.assignLead(enquiryId));
      final headers = await _authHeaders();
      final res = await client
          .post(uri, headers: headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 20));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        String serverMsg = "Assigned successfully.";
        try {
          final data = json.decode(res.body);
          serverMsg = (data["message"] ?? serverMsg).toString();
        } catch (_) {}

       
        widget.onAssign(enquiryId, selectedEmployee!.id, remark);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverMsg),
            backgroundColor: Color(0xFF0097DA),
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.pop(context);
      } else if (res.statusCode == 401) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Session expired. Please log in again.'),
            backgroundColor: Colors.red,
          ),
        );
      } else {
        String err = 'Failed to assign (${res.statusCode})';
        try {
          final data = json.decode(res.body);
          if (data is Map && data["message"] != null) {
            err = data["message"].toString();
          }
        } catch (_) {}
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Assign failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => assigning = false);
    }
  }

  Future<Map<String, String>> _authHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString("access_token");
    return {
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Widget build(BuildContext context) {
    final enquiryName = (widget.enquiryItem['name'] ?? '').toString();
    final enquiryId =
        int.tryParse(widget.enquiryItem['id']?.toString() ?? '') ?? 0;

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Text(
                  "Assign Employee",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  enquiryName,
                  style: const TextStyle(fontSize: 16, color: Colors.black87),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownSearch<Branch>(
                items: branches,
                selectedItem: selectedBranch,
                itemAsString: (b) => b.name,
                popupProps: PopupProps.menu(
                  showSearchBox: true,
                  searchFieldProps: TextFieldProps(
                    decoration: _inputDecoration('Search Branch'),
                  ),
                  emptyBuilder: (ctx, s) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      branchesError ??
                          (loadingBranches
                              ? 'Loading branches...'
                              : 'No branches found'),
                    ),
                  ),
                ),
                dropdownDecoratorProps: DropDownDecoratorProps(
                  dropdownSearchDecoration: _inputDecoration('Branch'),
                ),
                onChanged: (b) {
                  if (b == null) return;
                  setState(() => selectedBranch = b);
                  _loadEmployeesForBranch(b);
                },
                validator: (b) => (b == null) ? 'Select branch' : null,
                autoValidateMode: AutovalidateMode.onUserInteraction,
              ),

              const SizedBox(height: 12),
              DropdownSearch<Employee>(
                items: employees,
                selectedItem: selectedEmployee,
                itemAsString: (e) => e.name,
                popupProps: PopupProps.menu(
                  showSearchBox: true,
                  searchFieldProps: TextFieldProps(
                    decoration: _inputDecoration('Search Employee'),
                  ),
                  emptyBuilder: (ctx, s) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      employeesError ??
                          (selectedBranch == null
                              ? 'Select a branch first'
                              : (loadingEmployees
                                    ? 'Loading employees...'
                                    : 'No employees found')),
                    ),
                  ),
                ),
                dropdownDecoratorProps: DropDownDecoratorProps(
                  dropdownSearchDecoration: _inputDecoration('Employee'),
                ),
                onChanged: (e) => setState(() => selectedEmployee = e),
                validator: (e) => (e == null) ? 'Select employee' : null,
                autoValidateMode: AutovalidateMode.onUserInteraction,
              ),

              const SizedBox(height: 16),

              TextFormField(
                controller: remarkController,
                maxLines: 2,
                decoration: _inputDecoration('Remark'),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Enter remark'
                    : null,
                autovalidateMode: AutovalidateMode.onUserInteraction,
              ),
            ],
          ),
        ),
      ),
      actions: [
        SizedBox(
          width: 90,
          child: TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFF0097DA),
              foregroundColor: Colors.white,
            ),
            child: const Text("Cancel"),
          ),
        ),
        ElevatedButton(
          onPressed: assigning
              ? null
              : () {
                  if (!formKey.currentState!.validate()) return;
                  _assignEmployee(enquiryId); 
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0097DA),
            foregroundColor: Colors.white,
          ),
          child: Text(assigning ? "Assigning..." : "Assign"),
        ),
      ],
    );
  }
}
