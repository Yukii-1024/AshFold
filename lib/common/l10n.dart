import 'package:material_ui/material_ui.dart';

extension L10n on BuildContext {
  String tr(String zh, String en) =>
      Localizations.localeOf(this).languageCode == 'zh' ? zh : en;

  void message(String text) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
