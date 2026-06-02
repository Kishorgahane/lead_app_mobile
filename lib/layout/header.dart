import 'dart:convert';
import 'package:berarlead/constants/api_constants.dart';
import 'package:berarlead/http_service.dart';
import 'package:berarlead/l10n/app_localizations.dart';
import 'package:berarlead/pages/choose_language_screen.dart';
import 'package:berarlead/pages/profile_page.dart';
import 'package:flutter/material.dart';
// import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:logger/logger.dart';

AppBar buildAppBar(BuildContext context) {
  final t = AppLocalizations.of(context)!; // Localized strings
  return AppBar(
    backgroundColor: const Color(0xFF0097DA),
    elevation: 0,
    titleSpacing: 0,
    leading: Builder(
      builder: (context) => IconButton(
        icon: const Icon(Icons.menu, color: Colors.white),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        onPressed: () => Scaffold.of(context).openDrawer(),
      ),
    ),
    title: Row(
      children: [
        // Image.asset('assets/images/berar-circle-logo.png', height: 30),
        const SizedBox(width: 8),
        Text(
          t.appTitle, // Use localized app title
          style: const TextStyle(
            // fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 22,
          ),
        ),
      ],
    ),
  );
}

Widget buildCustomDrawer(BuildContext context) {
  final t = AppLocalizations.of(context)!; // Localized strings
  final String formattedDateTime = DateFormat(
    'dd MMM yyyy, hh:mm a',
  ).format(DateTime.now());

  return Drawer(
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.only(
        topRight: Radius.circular(3),
        bottomRight: Radius.circular(3),
      ),
    ),
    child: Column(
      children: [
        // Drawer header
        DrawerHeader(
          decoration: const BoxDecoration(color: Color(0xFF0097DA)),
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundImage: AssetImage(
                    'assets/images/berar-circle-logo.png',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t.appTitle, // Use localized app title
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  t.drawerLastLogin(formattedDateTime),
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),

        // Scrollable area between Profile and Privacy and Policy
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                buildDrawerItem(
                  context,
                  Icons.person,
                  t.drawerProfile, // Localized profile text
                  onTap: () {
                    Navigator.pop(context); // Close the drawer first
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ProfilePage(),
                      ),
                    );
                  },
                ),
                buildDrawerItem(
                  context,
                  Icons.language,
                  t.drawerChooseLanguage, // Localized choose language text
                  onTap: () {
                    Navigator.pop(context); // Close the drawer first
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            const ChooseLanguageScreen(enquiryId: 0),
                      ),
                    );
                  },
                ),
                buildDrawerItem(
                  context,
                  Icons.settings,
                  t.drawerSetting,
                ), // Localized settings text
                buildDrawerItem(
                  context,
                  Icons.contact_phone,
                  t.drawerContactUs,
                ), // Localized contact us text
                buildDrawerItem(
                  context,
                  Icons.help_outline,
                  t.drawerNeedHelp,
                ), // Localized need help text
                buildDrawerItem(
                  context,
                  Icons.article_outlined,
                  t.drawerTerms,
                ), // Localized terms text
                buildDrawerItem(
                  context,
                  Icons.privacy_tip_outlined,
                  t.drawerPrivacy,
                ),
                buildDrawerItem(
                  context,
                  Icons.privacy_tip_outlined,
                  t.drawerAboutUs,
                ), // Localized about us text
              ],
            ),
          ),
        ),

        const Divider(),
        buildDrawerItem(
          context,
          Icons.logout,
          t.drawerLogout, // Localized logout text
          onTap: () {
            Navigator.pop(context); // Close drawer

            // Cache navigator before await
            final navigator = Navigator.of(context);

            logoutUser(context).then((_) {
              if (context.mounted) {
                navigator.pushNamedAndRemoveUntil(
                  '/LoginScreen',
                  (route) => false,
                );
              }
            });
          },
        ),
      ],
    ),
  );
}

Widget buildDrawerItem(
  BuildContext context,
  IconData icon,
  String title, {
  VoidCallback? onTap,
}) {
  return ListTile(
    leading: Icon(icon, color: const Color(0xFF0097DA)),
    title: Text(title),
    onTap: onTap ?? () => Navigator.pop(context),
  );
}

Future<void> logoutUser(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final refreshToken = prefs.getString('refresh_token');
  final Logger logger = Logger();
  final client = HttpService().client;

  String ipAddress = "Unknown";
  if (!kIsWeb) {
    try {
      for (var interface in await NetworkInterface.list()) {
        for (var addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 &&
              !addr.isLoopback &&
              !addr.address.startsWith("127")) {
            ipAddress = addr.address;
            break;
          }
        }
      }
    } catch (e) {
      logger.w("Failed to get IP address: $e");
    }
  }

  String agentbrowser = "Unknown";
  DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
  if (!kIsWeb) {
    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      agentbrowser =
          "Android ${androidInfo.version.release} (${androidInfo.model})";
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      agentbrowser =
          "iOS ${iosInfo.systemVersion} (${iosInfo.utsname.machine})";
    }
  } else {
    agentbrowser = "Web Browser";
  }

  final url = Uri.parse(ApiConstants.logoutUrl());

  final headers = {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${prefs.getString('access_token')}',
    "ip_address": ipAddress,
    "agent_browser": agentbrowser,
  };

  final body = jsonEncode({"refresh": refreshToken});

  logger.d("🐛 Logout request body: $body");

  try {
    final response = await client.post(url, headers: headers, body: body);

    logger.i("🔁 Logout response: ${response.statusCode} ${response.body}");

    if (response.statusCode == 200 || response.statusCode == 204) {
      await prefs.remove('access_token');
      await prefs.remove('refresh_token');
      logger.i("✅ Logout successful");

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.snackLogoutSuccess),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );

        await Future.delayed(const Duration(seconds: 2));
        if (context.mounted) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            '/LoginScreen',
            (route) => false,
          );
        }
      }
    } else {
      logger.e("⛔ Logout failed: ${response.statusCode} → ${response.body}");
    }
  } catch (e, stackTrace) {
    logger.e("❌ Logout error", error: e, stackTrace: stackTrace);
  }
}
