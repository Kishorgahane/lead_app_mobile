/// GENERATED CODE - DO NOT MODIFY BY HAND
/// *****************************************************
///  FlutterGen
/// *****************************************************

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: directives_ordering,unnecessary_import,implicit_dynamic_list_literal,deprecated_member_use

import 'package:flutter/widgets.dart';

class $LibGen {
  const $LibGen();

  /// Directory path: lib/l10n
  $LibL10nGen get l10n => const $LibL10nGen();
}

class $AssetsFontsGen {
  const $AssetsFontsGen();

  /// File path: assets/fonts/NotoSans-Bold.ttf
  String get notoSansBold => 'assets/fonts/NotoSans-Bold.ttf';

  /// File path: assets/fonts/NotoSans-Regular.ttf
  String get notoSansRegular => 'assets/fonts/NotoSans-Regular.ttf';

  /// List of all assets
  List<String> get values => [notoSansBold, notoSansRegular];
}

class $AssetsImagesGen {
  const $AssetsImagesGen();

  /// File path: assets/images/berar-circle-logo.png
  AssetGenImage get berarCircleLogo =>
      const AssetGenImage('assets/images/berar-circle-logo.png');

  /// File path: assets/images/berar-logo.png
  AssetGenImage get berarLogo =>
      const AssetGenImage('assets/images/berar-logo.png');

  /// File path: assets/images/icon_home.png
  AssetGenImage get iconHome =>
      const AssetGenImage('assets/images/icon_home.png');

  /// File path: assets/images/slider1.jpg
  AssetGenImage get slider1 => const AssetGenImage('assets/images/slider1.jpg');

  /// File path: assets/images/slider2.jpg
  AssetGenImage get slider2 => const AssetGenImage('assets/images/slider2.jpg');

  /// File path: assets/images/slider3.jpg
  AssetGenImage get slider3 => const AssetGenImage('assets/images/slider3.jpg');

  /// File path: assets/images/slider4.jpg
  AssetGenImage get slider4 => const AssetGenImage('assets/images/slider4.jpg');

  /// List of all assets
  List<AssetGenImage> get values => [
    berarCircleLogo,
    berarLogo,
    iconHome,
    slider1,
    slider2,
    slider3,
    slider4,
  ];
}

class $LibL10nGen {
  const $LibL10nGen();

  /// File path: lib/l10n/app_en.arb
  String get appEn => 'lib/l10n/app_en.arb';

  /// File path: lib/l10n/app_gu.arb
  String get appGu => 'lib/l10n/app_gu.arb';

  /// File path: lib/l10n/app_hi.arb
  String get appHi => 'lib/l10n/app_hi.arb';

  /// File path: lib/l10n/app_localizations.dart
  String get appLocalizations => 'lib/l10n/app_localizations.dart';

  /// File path: lib/l10n/app_localizations_en.dart
  String get appLocalizationsEn => 'lib/l10n/app_localizations_en.dart';

  /// File path: lib/l10n/app_localizations_gu.dart
  String get appLocalizationsGu => 'lib/l10n/app_localizations_gu.dart';

  /// File path: lib/l10n/app_localizations_hi.dart
  String get appLocalizationsHi => 'lib/l10n/app_localizations_hi.dart';

  /// File path: lib/l10n/app_localizations_mr.dart
  String get appLocalizationsMr => 'lib/l10n/app_localizations_mr.dart';

  /// File path: lib/l10n/app_mr.arb
  String get appMr => 'lib/l10n/app_mr.arb';

  /// List of all assets
  List<String> get values => [
    appEn,
    appGu,
    appHi,
    appLocalizations,
    appLocalizationsEn,
    appLocalizationsGu,
    appLocalizationsHi,
    appLocalizationsMr,
    appMr,
  ];
}

class Assets {
  const Assets._();

  static const $AssetsFontsGen fonts = $AssetsFontsGen();
  static const $AssetsImagesGen images = $AssetsImagesGen();
  static const $LibGen lib = $LibGen();
}

class AssetGenImage {
  const AssetGenImage(this._assetName, {this.size, this.flavors = const {}});

  final String _assetName;

  final Size? size;
  final Set<String> flavors;

  Image image({
    Key? key,
    AssetBundle? bundle,
    ImageFrameBuilder? frameBuilder,
    ImageErrorWidgetBuilder? errorBuilder,
    String? semanticLabel,
    bool excludeFromSemantics = false,
    double? scale,
    double? width,
    double? height,
    Color? color,
    Animation<double>? opacity,
    BlendMode? colorBlendMode,
    BoxFit? fit,
    AlignmentGeometry alignment = Alignment.center,
    ImageRepeat repeat = ImageRepeat.noRepeat,
    Rect? centerSlice,
    bool matchTextDirection = false,
    bool gaplessPlayback = true,
    bool isAntiAlias = false,
    String? package,
    FilterQuality filterQuality = FilterQuality.medium,
    int? cacheWidth,
    int? cacheHeight,
  }) {
    return Image.asset(
      _assetName,
      key: key,
      bundle: bundle,
      frameBuilder: frameBuilder,
      errorBuilder: errorBuilder,
      semanticLabel: semanticLabel,
      excludeFromSemantics: excludeFromSemantics,
      scale: scale,
      width: width,
      height: height,
      color: color,
      opacity: opacity,
      colorBlendMode: colorBlendMode,
      fit: fit,
      alignment: alignment,
      repeat: repeat,
      centerSlice: centerSlice,
      matchTextDirection: matchTextDirection,
      gaplessPlayback: gaplessPlayback,
      isAntiAlias: isAntiAlias,
      package: package,
      filterQuality: filterQuality,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
    );
  }

  ImageProvider provider({AssetBundle? bundle, String? package}) {
    return AssetImage(_assetName, bundle: bundle, package: package);
  }

  String get path => _assetName;

  String get keyName => _assetName;
}
