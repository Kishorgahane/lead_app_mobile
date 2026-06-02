// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get choose_language => 'Choose Language';

  @override
  String get select_language_prompt => 'Select your preferred language';

  @override
  String get select_language_note =>
      'Change of language will be applicable for a limited number of screens inside the app.';

  @override
  String get we_will_add_more => 'We will be adding more languages soon!';

  @override
  String get confirm => 'Confirm';

  @override
  String get title => 'All';

  @override
  String get setProfilePicture => 'Set Profile Picture';

  @override
  String get berar => 'Berar Finance Limited';

  @override
  String get takePhoto => 'Take Photo';

  @override
  String get chooseGallery => 'Choose from Gallery';

  @override
  String get name => 'Name';

  @override
  String get mobileNumber => 'Mobile Number';

  @override
  String get update => 'Update';

  @override
  String get drawerProfile => 'Profile';

  @override
  String get drawerChooseLanguage => 'Choose Language';

  @override
  String get drawerSetting => 'Settings';

  @override
  String get drawerContactUs => 'Contact Us';

  @override
  String get drawerNeedHelp => 'Need Help';

  @override
  String get drawerTerms => 'Terms and Conditions';

  @override
  String get drawerPrivacy => 'Privacy and Policy';

  @override
  String get drawerAboutUs => 'About Us';

  @override
  String get drawerLogout => 'Logout';

  @override
  String drawerLastLogin(Object dateTime) {
    return 'Last Login: $dateTime (IST)';
  }

  @override
  String get appTitle => 'Dashboard';

  @override
  String get appTitle1 => 'Berar Finance Limited';

  @override
  String get snackLogoutSuccess => 'Logout Successfully';
}
