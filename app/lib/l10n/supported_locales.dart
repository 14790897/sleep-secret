import 'dart:ui' show Locale;

import 'app_localizations.dart';

/// 界面支持的语言。**顺序有意义**：系统语言不在列表里时，Flutter 会落到
/// 第一个。生成出来的顺序是按 arb 文件名排的（de, en, es, …），照搬的话
/// 一个土耳其用户会看到德语；这里把英文钉在第一，保证不支持的语言落到英文。
final List<Locale> kSupportedLocales = <Locale>[
  const Locale('en'),
  for (final locale in AppLocalizations.supportedLocales)
    if (locale.languageCode != 'en') locale,
];
