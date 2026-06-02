import 'package:berarlead/l10n/app_localizations.dart';
import 'package:berarlead/screens/dashboard.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';

class ChooseLanguageScreen extends StatefulWidget {
  final int enquiryId;
  const ChooseLanguageScreen({super.key, required this.enquiryId});

  @override
  State<ChooseLanguageScreen> createState() => _ChooseLanguageScreenState();
}

class _ChooseLanguageScreenState extends State<ChooseLanguageScreen> {
  String selectedLangCode = 'en';

  @override
  void initState() {
    super.initState();
    _loadSelectedLanguage();
  }

  Future<void> _loadSelectedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final langCode = prefs.getString('selected_language') ?? 'en';
    setState(() {
      selectedLangCode = langCode;
    });
  }

  Future<void> _changeLanguage(String langCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_language', langCode);
    setState(() {
      selectedLangCode = langCode;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;
    final defaultRadioColor = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          localizations.choose_language,
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF0097DA),
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Center(
              child: Text(
                localizations.select_language_prompt,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(height: 16),
            _languageTile('English', 'en', defaultRadioColor),
            _languageTile('हिंदी Hindi', 'hi', defaultRadioColor),
            _languageTile('मराठी Marathi', 'mr', defaultRadioColor),
            _languageTile('ગુજરાતી Gujarati', 'gu', defaultRadioColor),
            const SizedBox(height: 16),
            RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 13, color: Colors.black),
                children: [
                  const TextSpan(
                    text: 'Please Note: ',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(
                    text: localizations.select_language_note.replaceFirst(
                      'Please Note: ',
                      '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(localizations.we_will_add_more),
            const SizedBox(height: 20),
            Center(
              child: SizedBox(
                width: MediaQuery.of(context).size.width * 0.5,
                child: ElevatedButton(
                  onPressed: () {
                    MyApp.of(context)?.setLocale(Locale(selectedLangCode));
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            DashboardPage(enquiryId: widget.enquiryId),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0097DA),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    localizations.confirm,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _languageTile(String label, String code, Color defaultRadioColor) {
    bool isSelected = selectedLangCode == code;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      width: MediaQuery.of(context).size.width * 0.9,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade400),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ListTile(
        title: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? const Color(0xFF0097DA) : Colors.black,
          ),
        ),
        trailing: Radio<String>(
          value: code,
          groupValue: selectedLangCode,
          onChanged: (value) => _changeLanguage(value!),
          activeColor: isSelected ? const Color(0xFF0097DA) : defaultRadioColor,
        ),
        onTap: () => _changeLanguage(code),
      ),
    );
  }
}
