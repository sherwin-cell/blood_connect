import 'package:blood_connect/features/verification/domain/services/id_profile_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

// Same cases as blood_connect_backend/tests/test_face_verification.py
// (IdentityMatching), so the app and the backend agree.
const name = 'Juan Miguel Santos Dela Cruz';
final born = DateTime(1990, 1, 15);
const idText = [
  'REPUBLIC OF THE PHILIPPINES',
  'Last Name DELA CRUZ',
  'Given Names JUAN MIGUEL',
  'Middle Name SANTOS',
  'Date of Birth JANUARY 15, 1990',
  '1234-5678-9012-3456',
];

IdProfileCheckResult check(
  List<String> lines, {
  String? fullName,
  DateTime? birthDate,
  String? number,
  // The app does not compare the birthday (IdProfileMatcher.checkBirthday is
  // false: some accepted IDs have no date of birth). These cases still test
  // the birthday comparison, which stays available, so they turn it on.
  bool compareBirthday = true,
}) => IdProfileMatcher.check(
  fullName: fullName ?? name,
  birthDate: birthDate ?? born,
  idTextLines: lines,
  idNumber: number,
  compareBirthday: compareBirthday,
);

void main() {
  test('matching profile and ID', () {
    expect(
      check(idText, number: '1234567890123456'),
      IdProfileCheckResult.match,
    );
    expect(
      check(idText, fullName: '  juan  MIGUEL santos dela cruz jr. '),
      IdProfileCheckResult.match,
    );
    expect(
      check([
        for (final l in idText) l.toLowerCase(),
      ], fullName: 'Juán Miguel Santos Dela Cruz'),
      IdProfileCheckResult.match,
    );
  });

  test('layouts and date formats', () {
    for (final date in [
      '1990/01/15',
      '1990-01-15',
      '01/15/1990',
      '15 JAN 1990',
      'Jan. 15, 1990',
      'JANUARY 15 1990',
    ]) {
      final lines = [
        'DELA CRUZ, JUAN MIGUEL SANTOS',
        'Birth Date $date',
        'ADDRESS PUROK 1 SORSOGON CITY',
      ];
      expect(check(lines), IdProfileCheckResult.match, reason: date);
    }
  });

  test('OCR noise is tolerated', () {
    expect(
      check([
        'j u an mig uel',
        'santos',
        'delacruz',
        'jan ua ry 155 1990',
        'republic of the philippines',
      ]),
      IdProfileCheckResult.match,
    );
    expect(
      check([
        'JUAN MIGUEL SANTOS DELA CRUZ',
        'JANUARY 15, 1990',
        'REPUBLIC OF THE PHILIPPINES',
      ], fullName: 'Juan Migual Santos Dela Cruz'),
      IdProfileCheckResult.match,
    );
  });

  test('middle name may be an initial', () {
    expect(
      check([
        'DELA CRUZ, JUAN MIGUEL S.',
        '1990/01/15',
        'REPUBLIC OF THE PHILIPPINES',
      ]),
      IdProfileCheckResult.match,
    );
  });

  test('first and last name are required', () {
    expect(
      check([
        'DELA CRUZ, PEDRO MIGUEL SANTOS',
        '1990/01/15',
        'REPUBLIC OF THE PHILIPPINES',
      ]),
      IdProfileCheckResult.nameMismatch,
    );
    expect(
      check([
        'REYES, JUAN MIGUEL SANTOS',
        '1990/01/15',
        'REPUBLIC OF THE PHILIPPINES',
      ]),
      IdProfileCheckResult.nameMismatch,
    );
    expect(
      check([
        'DELA CRUZ, BANANA SANTOS',
        '1990/01/15',
        'REPUBLIC OF THE PHILIPPINES',
      ], fullName: 'Ana Santos Dela Cruz'),
      IdProfileCheckResult.nameMismatch,
    );
  });

  test("another person's ID", () {
    expect(
      check([
        'REPUBLIC OF THE PHILIPPINES',
        'REYES, MARIA CLARA',
        '1995/03/02',
        '9999-8888-7777-6666',
      ], number: '1234567890123456'),
      IdProfileCheckResult.nameMismatch,
    );
  });

  test('birthday mismatch', () {
    expect(
      check(idText, birthDate: DateTime(1990, 1, 16)),
      IdProfileCheckResult.birthdayMismatch,
    );
    expect(
      check(idText, birthDate: DateTime(1991, 1, 15)),
      IdProfileCheckResult.birthdayMismatch,
    );
  });

  test('ID number must be on the ID', () {
    expect(
      check(idText, number: '9999-8888-7777-6666'),
      IdProfileCheckResult.idNumberMismatch,
    );
    expect(
      IdProfileMatcher.idNumberOnId('N01-12-345678', 'licenseno n0ls12s345678'),
      isTrue,
    );
    expect(
      IdProfileMatcher.idNumberOnId('1234 5678', 'id 1234s5678 x'),
      isTrue,
    );
    expect(IdProfileMatcher.idNumberOnId('12', '12'), isFalse);
    expect(
      IdProfileMatcher.normalizeIdNumber(' n01-12 345678 '),
      'N0112345678',
    );
  });

  // Same as MoreMatching in blood_connect_backend/tests/test_identity.py.
  test('date with separators dropped by OCR', () {
    for (final digits in ['19900115', '01151990', '15011990']) {
      expect(
        check(['DELA CRUZ JUAN MIGUEL', 'dob $digits']),
        IdProfileCheckResult.match,
        reason: digits,
      );
    }
  });

  test('slash read as a digit', () {
    expect(check(['delacruzzjuan', '1990701115']), IdProfileCheckResult.match);
    expect(check(['DELA CRUZ JUAN', '1990101115']), IdProfileCheckResult.match);
    expect(
      check(['DELA CRUZ JUAN', '1990711115']),
      IdProfileCheckResult.birthdayMismatch,
    );
  });

  test('birthday digits inside a longer number do not count', () {
    expect(
      check(['DELA CRUZ JUAN MIGUEL', 'ID 7719900115', 'issued 2020-05-01']),
      IdProfileCheckResult.birthdayMismatch,
    );
  });

  test('single-digit day is not confused with two digits', () {
    expect(
      check([
        'DELA CRUZ JUAN MIGUEL',
        'JANUARY 15 1990',
      ], birthDate: DateTime(1990, 1, 1)),
      IdProfileCheckResult.birthdayMismatch,
    );
    expect(
      check([
        'DELA CRUZ JUAN MIGUEL',
        'JAN 1, 1990',
      ], birthDate: DateTime(1990, 1, 1)),
      IdProfileCheckResult.match,
    );
  });

  test('accents and enye', () {
    expect(
      check(
        ['PEÑA, JOSÉ MARÍA', '1985-07-04', 'REPUBLIC OF THE PHILIPPINES'],
        fullName: 'Jose Maria Pena',
        birthDate: DateTime(1985, 7, 4),
      ),
      IdProfileCheckResult.match,
    );
    expect(
      check(
        ['PENA, JOSE MARIA', '1985-07-04', 'REPUBLIC'],
        fullName: 'José María Peña',
        birthDate: DateTime(1985, 7, 4),
      ),
      IdProfileCheckResult.match,
    );
  });

  test('one-letter slip only for long names', () {
    const lines = [
      'SANTIAGO, MARGARITA',
      '1990-01-15',
      'REPUBLIC OF THE PHILIPPINES',
    ];
    expect(
      check([
        'DELA CRUZ, JUAM MIGUEL',
        '1990-01-15',
        'REPUBLIC OF THE PHILIPPINES',
      ]),
      IdProfileCheckResult.nameMismatch,
    );
    expect(
      check(lines, fullName: 'Margarita Santiagu'),
      IdProfileCheckResult.match,
    );
    expect(
      check(lines, fullName: 'Margarita Santuagu'),
      IdProfileCheckResult.nameMismatch,
    );
  });

  test('ID number look-alikes and spacing', () {
    expect(
      IdProfileMatcher.idNumberOnId('A01-23-456789', 'no a0l 23 456789'),
      isTrue,
    );
    expect(IdProfileMatcher.idNumberOnId('B12345', '8l2345'), isTrue);
    expect(IdProfileMatcher.idNumberOnId('1234-5678', '1234 5679'), isFalse);
    expect(IdProfileMatcher.idNumberOnId('123', '123'), isFalse);
  });

  test('missing or unreadable is never a match', () {
    expect(check([]), IdProfileCheckResult.unreadable);
    expect(check(['x7 qq', 'lorem']), IdProfileCheckResult.unreadable);
    expect(
      IdProfileMatcher.check(
        fullName: '',
        birthDate: born,
        idTextLines: idText,
      ),
      IdProfileCheckResult.profileIncomplete,
    );
    expect(
      IdProfileMatcher.check(
        fullName: 'Juan',
        birthDate: born,
        idTextLines: idText,
      ),
      IdProfileCheckResult.profileIncomplete,
    );
    expect(
      IdProfileMatcher.check(
        fullName: name,
        birthDate: null,
        idTextLines: idText,
        compareBirthday: true,
      ),
      IdProfileCheckResult.profileIncomplete,
    );
  });

  test('by default the birthday is not compared (IDs without one)', () {
    expect(IdProfileMatcher.checkBirthday, isFalse);
    // A different or missing birthday, or an ID with no date at all.
    expect(
      check(idText, birthDate: DateTime(1991, 1, 15), compareBirthday: false),
      IdProfileCheckResult.match,
    );
    expect(
      IdProfileMatcher.check(
        fullName: name,
        birthDate: null,
        idTextLines: idText,
      ),
      IdProfileCheckResult.match,
    );
    expect(
      check([
        'DELA CRUZ JUAN MIGUEL',
        'REPUBLIC OF THE PHILIPPINES',
      ], compareBirthday: false),
      IdProfileCheckResult.match,
    );
  });
}
