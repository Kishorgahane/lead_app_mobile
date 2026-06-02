// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Gujarati (`gu`).
class AppLocalizationsGu extends AppLocalizations {
  AppLocalizationsGu([String locale = 'gu']) : super(locale);

  @override
  String get choose_language => 'ભાષા પસંદ કરો';

  @override
  String get select_language_prompt => 'તમારી પસંદગીની ભાષા પસંદ કરો';

  @override
  String get select_language_note =>
      'ભાષાની બદલાવ એપ્લિકેશનની સીમિત સ્ક્રીન પર લાગુ થશે.';

  @override
  String get we_will_add_more => 'અમે વધુ ભાષાઓ જલ્દી ઉમેરશું!';

  @override
  String get confirm => 'ખાતરી કરો';

  @override
  String get title => 'બધું';

  @override
  String get setProfilePicture => 'પ્રોફાઇલ પિક્ચર સેટ કરો';

  @override
  String get berar => 'બેરાર ફાઇનાન્સ લિમિટેડ';

  @override
  String get takePhoto => 'ફોટો લો';

  @override
  String get chooseGallery => 'ગેલેરીમાંથી પસંદ કરો';

  @override
  String get name => 'નામ';

  @override
  String get mobileNumber => 'મોબાઇલ નંબર';

  @override
  String get update => 'અપડેટ કરો';

  @override
  String get drawerProfile => 'પ્રોફાઇલ';

  @override
  String get drawerChooseLanguage => 'ભાષા પસંદ કરો';

  @override
  String get drawerSetting => 'સેટિંગ્સ';

  @override
  String get drawerContactUs => 'અમારો સંપર્ક કરો';

  @override
  String get drawerNeedHelp => 'મદદ જોઈએ';

  @override
  String get drawerTerms => 'નિયમો અને શરતો';

  @override
  String get drawerPrivacy => 'પ્રાઇવસી અને નીતિ';

  @override
  String get drawerAboutUs => 'અમારા વિશે';

  @override
  String get drawerLogout => 'લૉગઆઉટ';

  @override
  String drawerLastLogin(Object dateTime) {
    return 'છેલ્લો લૉગિન: $dateTime (IST)';
  }

  @override
  String get appTitle => 'ડેશબોર્ડ';

  @override
  String get appTitle1 => 'બેરાર ફાઇનાન્સ લિમિટેડ';

  @override
  String get snackLogoutSuccess => 'સફળતાપૂર્વક લૉગઆઉટ થયું';
}
