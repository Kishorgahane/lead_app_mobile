// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hindi (`hi`).
class AppLocalizationsHi extends AppLocalizations {
  AppLocalizationsHi([String locale = 'hi']) : super(locale);

  @override
  String get choose_language => 'भाषा चुनें';

  @override
  String get select_language_prompt => 'अपनी पसंदीदा भाषा चुनें';

  @override
  String get select_language_note =>
      'भाषा परिवर्तन केवल कुछ स्क्रीन पर लागू होगा। अलर्ट अंग्रेजी में रहेंगे।';

  @override
  String get we_will_add_more => 'हम जल्द ही और भाषाएँ जोड़ेंगे!';

  @override
  String get confirm => 'पुष्टि करें';

  @override
  String get title => 'सभी';

  @override
  String get setProfilePicture => 'प्रोफ़ाइल चित्र सेट करें';

  @override
  String get berar => 'बेरार फाइनेंस लिमिटेड';

  @override
  String get takePhoto => 'फोटो लें';

  @override
  String get chooseGallery => 'गैलरी से चुनें';

  @override
  String get name => 'नाम';

  @override
  String get mobileNumber => 'मोबाइल नंबर';

  @override
  String get update => 'अपडेट करें';

  @override
  String get drawerProfile => 'प्रोफ़ाइल';

  @override
  String get drawerChooseLanguage => 'भाषा चुनें';

  @override
  String get drawerSetting => 'सेटिंग्स';

  @override
  String get drawerContactUs => 'संपर्क करें';

  @override
  String get drawerNeedHelp => 'मदद चाहिए';

  @override
  String get drawerTerms => 'नियम एवं शर्तें';

  @override
  String get drawerPrivacy => 'गोपनीयता नीति';

  @override
  String get drawerAboutUs => 'हमारे बारे में';

  @override
  String get drawerLogout => 'लॉगआउट';

  @override
  String drawerLastLogin(Object dateTime) {
    return 'अंतिम लॉगिन: $dateTime (IST)';
  }

  @override
  String get appTitle => 'डैशबोर्ड';

  @override
  String get appTitle1 => 'बरार फाइनेंस लिमिटेड';

  @override
  String get snackLogoutSuccess => 'सफलतापूर्वक लॉगआउट';
}
