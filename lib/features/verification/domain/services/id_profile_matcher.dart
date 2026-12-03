/// Outcome of comparing the text read from an ID with the user's profile.
///
/// Mirrors `Result` in blood_connect_backend/verification/identity.py, which
/// repeats this check on the uploaded ID before an account can be verified.
enum IdProfileCheckResult {
  match,
  nameMismatch,
  birthdayMismatch,
  idNumberMismatch,
  unreadable,
  profileIncomplete;

  bool get passed => this == IdProfileCheckResult.match;

  /// The ID was read but belongs to someone else (name, birthday or number
  /// differ), as opposed to an unreadable photo or an incomplete profile.
  bool get isMismatch =>
      this == IdProfileCheckResult.nameMismatch ||
      this == IdProfileCheckResult.birthdayMismatch ||
      this == IdProfileCheckResult.idNumberMismatch;
}

/// On-device check that an ID belongs to the profile's owner: the first and
/// last name (and, when given, the ID number) must appear in the ID's text.
/// Only the name is compared with the Complete Profile (Official Workflow
/// §1.2 #3; the date of birth is not, see [checkBirthday]). Tolerates case,
/// accents, suffixes, a middle initial and common OCR noise. Missing or
/// unreadable data is never a match.
class IdProfileMatcher {
  IdProfileMatcher._();

  // Same wording as the backend's error messages.
  static const String mismatchMessage =
      'The information on your government-issued ID does not match your '
      'profile information. Please submit a valid ID belonging to you.';
  static const String unreadableMessage =
      'The details on your ID could not be read. Please submit a clear, '
      'well-lit photo of the front of your ID.';
  static const String profileIncompleteMessage =
      'Complete your profile (full name) before verifying your identity.';

  /// Whether the date of birth is compared too. Off (2026-11-30, user
  /// decision): only the name is compared, the same as CHECK_ID_BIRTHDAY in
  /// blood_connect_backend/verification/service.py.
  static const bool checkBirthday = false;

  /// Fewer letters than this in the whole ID means nothing useful was read.
  static const int _minReadableLetters = 10;

  static const Set<String> _suffixes = {'jr', 'sr', 'ii', 'iii', 'iv', 'v'};

  static const List<List<String>> _months = [
    ['january', 'jan'],
    ['february', 'feb'],
    ['march', 'mar'],
    ['april', 'apr'],
    ['may'],
    ['june', 'jun'],
    ['july', 'jul'],
    ['august', 'aug'],
    ['september', 'sept', 'sep'],
    ['october', 'oct'],
    ['november', 'nov'],
    ['december', 'dec'],
  ];

  static const Map<String, String> _accents = {
    'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', //
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
    'ñ': 'n', 'ç': 'c', 'ý': 'y', 'ÿ': 'y',
  };

  /// Uppercase letters and digits only: " n01-12 345678 " -> "N0112345678".
  static String normalizeIdNumber(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static IdProfileCheckResult check({
    required String? fullName,
    DateTime? birthDate,
    required List<String> idTextLines,
    String? idNumber,
    bool compareBirthday = checkBirthday,
  }) {
    final nameTokens = _words(
      fullName ?? '',
    ).where((w) => !_suffixes.contains(w)).toList();
    if (nameTokens.length < 2 || (compareBirthday && birthDate == null)) {
      return IdProfileCheckResult.profileIncomplete;
    }

    // Lines stay separate so a date never runs into the next line's digits.
    final text = _fold(idTextLines.join('\n'));
    final letters = text.replaceAll(RegExp(r'[^a-z]'), '');
    if (letters.length < _minReadableLetters) {
      return IdProfileCheckResult.unreadable;
    }

    final words = _words(text).toSet();
    if (!_nameOnId(nameTokens.first, words, letters) ||
        !_nameOnId(nameTokens.last, words, letters)) {
      return IdProfileCheckResult.nameMismatch;
    }

    if (compareBirthday && !_birthDateOnId(birthDate!, text)) {
      return IdProfileCheckResult.birthdayMismatch;
    }

    final number = normalizeIdNumber(idNumber ?? '');
    if (number.isNotEmpty && !idNumberOnId(number, text)) {
      return IdProfileCheckResult.idNumberMismatch;
    }

    return IdProfileCheckResult.match;
  }

  /// Whether [idNumber] appears in [text], ignoring separators and allowing
  /// OCR look-alikes (O/0, I/L/1, S/5, B/8, Z/2) and a separator read as "s".
  static bool idNumberOnId(String idNumber, String text) {
    final number = normalizeIdNumber(idNumber).toLowerCase();
    if (number.length < 4) return false;
    final pattern = number.split('').map(_lookAlike).join(r'[\s\-./_:s]?');
    return RegExp(pattern).hasMatch(_fold(text));
  }

  // ---------------------------------------------------------------------

  static String _fold(String value) {
    final lower = value.toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      buffer.write(_accents[char] ?? char);
    }
    return buffer.toString();
  }

  static List<String> _words(String value) => _fold(value)
      .replaceAll(RegExp(r'[^a-z]+'), ' ')
      .trim()
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList();

  /// Short names must be a whole word on the ID ("Ana" is not in "BANANA").
  /// Longer names may be split or merged by OCR, so they are searched in the
  /// letters-only text; names of 6+ letters may differ by one letter.
  static bool _nameOnId(String name, Set<String> words, String letters) {
    if (name.length <= 3) return words.contains(name);
    if (letters.contains(name)) return true;
    return name.length >= 6 && _withinOneEdit(name, letters);
  }

  /// Approximate substring search: does [pattern] occur in [text] with at
  /// most one inserted, deleted or substituted letter?
  static bool _withinOneEdit(String pattern, String text) {
    final m = pattern.length;
    var previous = List<int>.generate(m + 1, (i) => i);
    for (var j = 1; j <= text.length; j++) {
      final current = List<int>.filled(m + 1, 0); // free start in text
      for (var i = 1; i <= m; i++) {
        final cost = pattern[i - 1] == text[j - 1] ? 0 : 1;
        current[i] = [
          previous[i - 1] + cost,
          previous[i] + 1,
          current[i - 1] + 1,
        ].reduce((a, b) => a < b ? a : b);
      }
      if (current[m] <= 1) return true;
      previous = current;
    }
    return false;
  }

  static bool _birthDateOnId(DateTime born, String text) {
    final y = born.year.toString();
    final m = born.month;
    final d = born.day;

    // Numeric: YYYY-MM-DD, MM/DD/YYYY or DD/MM/YYYY with any separator.
    final sep = r'[ \t\-./,]+';
    final mm = '0?$m';
    final dd = '0?$d';
    final numeric = RegExp(
      '(?<!\\d)(?:$y$sep$mm$sep$dd'
      '|$mm$sep$dd$sep$y'
      '|$dd$sep$mm$sep$y)(?!\\d)',
    );
    if (numeric.hasMatch(text)) return true;

    // Month names, read on the text without spaces or punctuation so split
    // words ("jan ua ry") still match. A two-digit day may be followed by one
    // stray digit (a comma read as a number: "155 1990").
    final compact = text.replaceAll(RegExp(r'[^a-z0-9\n]'), '');

    // OCR may drop the separators (19900115, 01151990, 15011990) or read a
    // slash as a 1 or 7 (1990/01/15 -> 1990701115).
    final m2 = m.toString().padLeft(2, '0');
    final d2 = d.toString().padLeft(2, '0');
    const s = '[17]?';
    final digits = RegExp(
      '(?<!\\d)(?:$y$s$m2$s$d2|$m2$s$d2$s$y|$d2$s$m2$s$y)(?!\\d)',
    );
    if (digits.hasMatch(compact)) return true;

    final month = '(?:${_months[m - 1].join('|')})';
    final noise = d >= 10 ? r'\d?' : '';
    final named = RegExp('(?:$month$dd$noise$y|(?<!\\d)$dd$month$y)(?!\\d)');
    return named.hasMatch(compact);
  }

  static String _lookAlike(String c) => switch (c) {
    '0' || 'o' => '[0o]',
    '1' || 'i' || 'l' => '[1il|]',
    '5' || 's' => '[5s]',
    '8' || 'b' => '[8b]',
    '2' || 'z' => '[2z]',
    _ => RegExp.escape(c),
  };
}
