import 'package:flutter/services.dart';

import '../utils/pwa_formatters.dart';

/// Reescribe el texto con puntos de miles mientras se escribe (`1500` -> `1.500`).
class ThousandsDotsInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = formatThousandsDots(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
