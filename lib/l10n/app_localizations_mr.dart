// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Marathi (`mr`).
class AppLocalizationsMr extends AppLocalizations {
  AppLocalizationsMr([String locale = 'mr']) : super(locale);

  @override
  String get choose_language => 'भाषा निवडा';

  @override
  String get select_language_prompt => 'आपली पसंतीची भाषा निवडा';

  @override
  String get select_language_note =>
      'भाषा बदलणे केवळ काही स्क्रीनवर लागू होईल. अलर्ट इंग्रजीमध्ये राहतील.';

  @override
  String get we_will_add_more => 'आम्ही लवकरच आणखी भाषा जोडू!';

  @override
  String get confirm => 'पुष्टी करा';

  @override
  String get title => 'सर्व';

  @override
  String get setProfilePicture => 'प्रोफाइल चित्र सेट करा';

  @override
  String get berar => 'बेरार फायनान्स लिमिटेड';

  @override
  String get takePhoto => 'फोटो काढा';

  @override
  String get chooseGallery => 'गॅलरीमधून निवडा';

  @override
  String get name => 'नाव';

  @override
  String get mobileNumber => 'मोबाइल नंबर';

  @override
  String get update => 'अपडेट करा';

  @override
  String get drawerProfile => 'प्रोफाइल';

  @override
  String get drawerChooseLanguage => 'भाषा निवडा';

  @override
  String get drawerSetting => 'सेटिंग्ज';

  @override
  String get drawerContactUs => 'आमच्याशी संपर्क करा';

  @override
  String get drawerNeedHelp => 'मदत हवी आहे';

  @override
  String get drawerTerms => 'नियम व अटी';

  @override
  String get drawerPrivacy => 'गोपनीयता धोरण';

  String get drawerAboutUs => 'आमच्याबद्दल';

  @override
  String get drawerLogout => 'लॉगआउट';

  @override
  String drawerLastLogin(Object dateTime) {
    return 'शेवटी लॉगिन: $dateTime (IST)';
  }

  @override
  String get appTitle => 'डॅशबोर्ड';

  @override
  String get appTitle1 => 'बेरार फायनान्स लिमिटेड';

  @override
  String get snackLogoutSuccess => 'यशस्वीरित्या लॉगआउट';
}
