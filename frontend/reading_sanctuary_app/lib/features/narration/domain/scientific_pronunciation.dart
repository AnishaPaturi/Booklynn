import 'narration_models.dart';

/// Pronunciation normalization layer for academic and scientific narration.
/// It only changes the text sent to speech synthesis. The original document
/// text on screen is never modified.
class ScientificPronunciation {
  static const Map<String, String> _compounds = {
    'H2SO4': 'H two S O four',
    'H2O2': 'H two O two',
    'H2O': 'H two O',
    'CO2': 'C O two',
    'CO': 'C O',
    'NaCl': 'sodium chloride',
    'HCl': 'hydrochloric acid',
    'NaOH': 'sodium hydroxide',
    'CaCO3': 'calcium carbonate',
    'NaHCO3': 'sodium bicarbonate',
    'NH3': 'N H three',
    'CH4': 'C H four',
    'O2': 'O two',
    'N2': 'N two',
    'H2': 'H two',
    'C6H12O6': 'C six H twelve O six',
    'HCO3': 'H C O three',
  };

  static const Map<String, String> _greek = {
    'ΔH': 'delta H',
    'ΔG': 'delta G',
    'ΔS': 'delta S',
    'Δ': 'delta ',
    'α': 'alpha',
    'β': 'beta',
    'γ': 'gamma',
    'δ': 'delta',
    'θ': 'theta',
    'λ': 'lambda',
    'μ': 'mu',
    'π': 'pi',
    'σ': 'sigma',
    'ω': 'omega',
    'Ω': 'omega',
  };

  static const Map<String, String> _subscriptDigits = {
    '₀': ' zero',
    '₁': ' one',
    '₂': ' two',
    '₃': ' three',
    '₄': ' four',
    '₅': ' five',
    '₆': ' six',
    '₇': ' seven',
    '₈': ' eight',
    '₉': ' nine',
  };

  static const Map<String, String> _superscriptDigits = {
    '⁰': ' zero',
    '¹': ' one',
    '²': ' two',
    '³': ' three',
    '⁴': ' four',
    '⁵': ' five',
    '⁶': ' six',
    '⁷': ' seven',
    '⁸': ' eight',
    '⁹': ' nine',
  };

  static final RegExp _temperature = RegExp(r'(-?\d+(?:\.\d+)?)\s*°\s*([CF])');
  static final RegExp _powerOfTen = RegExp(r'10([⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]+)');
  static final RegExp _formula = RegExp(
      r'(?<![A-Za-z0-9])((?:[A-Z][a-z]?\d*|\([A-Z][a-z]?\d*\)\d*)+(?:[⁺⁻])?)(?![A-Za-z0-9])');

  static String normalize(
    String text, {
    List<PronunciationRule> custom = const [],
  }) {
    if (text.trim().isEmpty) return text;
    var result = text;
    for (final rule in custom) {
      if (rule.pattern.trim().isEmpty) continue;
      try {
        result = result.replaceAll(
          RegExp(RegExp.escape(rule.pattern),
              caseSensitive: rule.matchCase, unicode: true),
          rule.replacement,
        );
      } catch (_) {
        // A malformed custom rule must never break narration.
      }
    }
    result = result.replaceAllMapped(_temperature, (m) {
      final unit = m.group(2) == 'F' ? ' degrees Fahrenheit' : ' degrees Celsius';
      return '${numberToWords(m.group(1)!)} $unit'.replaceFirst('  ', ' ');
    });
    result = result.replaceAllMapped(_powerOfTen, (m) {
      return 'ten to the power of ${_superscriptWords(m.group(1)!)}';
    });
    result = _normalizeFormulas(result);
    result = _normalizeSymbols(result);
    for (final entry in _greek.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .replaceAllMapped(RegExp(r' +([.,;:!?])'), (m) => m.group(1)!);
  }

  static String _normalizeFormulas(String input) {
    final canonical = _canonicalFormula(input);
    return canonical.replaceAllMapped(_formula, (m) {
      final token = m.group(1)!;
      if (token.length < 2) return token;
      return _compounds[token] ?? _spellFormula(token);
    });
  }

  static String _canonicalFormula(String input) {
    const sub = {
      '₀': '0',
      '₁': '1',
      '₂': '2',
      '₃': '3',
      '₄': '4',
      '₅': '5',
      '₆': '6',
      '₇': '7',
      '₈': '8',
      '₉': '9',
    };
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(sub[ch] ?? ch);
    }
    return buffer.toString();
  }

  static String _spellFormula(String token) {
    final buffer = StringBuffer();
    var i = 0;
    while (i < token.length) {
      final c = token[i];
      if (c == '(' || c == ')') {
        i++;
        continue;
      }
      if (RegExp(r'[A-Za-z]').hasMatch(c)) {
        var symbol = c;
        if (i + 1 < token.length &&
            RegExp(r'[a-z]').hasMatch(token[i + 1])) {
          symbol += token[i + 1];
          i++;
        }
        i++;
        if (buffer.isNotEmpty) buffer.write(' ');
        buffer.write(symbol);
      } else if (RegExp(r'\d').hasMatch(c)) {
        final start = i;
        while (i < token.length && RegExp(r'\d').hasMatch(token[i])) {
          i++;
        }
        buffer.write(' ${numberToWords(token.substring(start, i))}');
      } else {
        i++;
      }
    }
    return buffer.toString().trim();
  }

  static String _normalizeSymbols(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      if (_subscriptDigits.containsKey(ch)) {
        buffer.write(_subscriptDigits[ch]);
      } else if (_superscriptDigits.containsKey(ch)) {
        buffer.write(_superscriptDigits[ch]);
      } else if (ch == '⁻') {
        buffer.write(' minus');
      } else if (ch == '⁺') {
        buffer.write(' plus');
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  static String _superscriptWords(String symbols) {
    final buffer = StringBuffer();
    for (final rune in symbols.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == '⁻') {
        buffer.write(' minus');
      } else if (ch == '⁺') {
        buffer.write(' plus');
      } else if (_superscriptDigits.containsKey(ch)) {
        buffer.write(_superscriptDigits[ch]);
      }
    }
    return buffer.toString().trim();
  }

  static const List<String> _ones = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
    'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
    'sixteen', 'seventeen', 'eighteen', 'nineteen'
  ];
  static const List<String> _tens = [
    '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty',
    'ninety'
  ];

  static String numberToWords(String raw) {
    if (raw.trim().isEmpty) return '';
    final negative = raw.startsWith('-');
    final value = negative ? raw.substring(1) : raw;
    final parts = value.split('.');
    final String whole;
    final n = int.tryParse(parts.first);
    whole = n == null ? parts.first : _integerToWords(n);
    final buffer = StringBuffer();
    if (negative) buffer.write('minus ');
    buffer.write(whole);
    if (parts.length == 2 && parts[1].isNotEmpty) {
      buffer.write(' point');
      for (final ch in parts[1].split('')) {
        final d = int.tryParse(ch);
        buffer.write(' ${d == null ? ch : _ones[d]}');
      }
    }
    return buffer.toString();
  }

  static String _integerToWords(int n) {
    if (n < 0) return 'minus ${_integerToWords(-n)}';
    if (n < 20) return _ones[n];
    if (n < 100) {
      final tens = n ~/ 10;
      final rest = n % 10;
      return '${_tens[tens]}${rest > 0 ? '-${_ones[rest]}' : ''}';
    }
    if (n < 1000) {
      final hundreds = n ~/ 100;
      final rest = n % 100;
      return '${_ones[hundreds]} hundred${rest > 0 ? ' ${_integerToWords(rest)}' : ''}';
    }
    const scales = [1000000000000, 1000000000, 1000000, 1000];
    const names = ['trillion', 'billion', 'million', 'thousand'];
    for (var i = 0; i < scales.length; i++) {
      if (n >= scales[i]) {
        final lead = n ~/ scales[i];
        final rest = n % scales[i];
        return '${_integerToWords(lead)} ${names[i]}${rest > 0 ? ' ${_integerToWords(rest)}' : ''}';
      }
    }
    return n.toString();
  }
}
