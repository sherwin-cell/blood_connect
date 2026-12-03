import 'package:flutter/material.dart';

/// A person's name entered as First / Middle (optional) / Last: the one
/// order used for every name on a blood request (patient, contact person,
/// physicians).
class PersonName {
  const PersonName({
    this.first = '',
    this.middle = '',
    this.last = '',
    this.text = '',
  });

  final String first;
  final String middle;
  final String last;

  /// The whole name typed in one box ("First Middle Last"), as on the
  /// donor application. When set, it is the name; it is not split, since
  /// a surname such as "Dela Cruz" cannot be told apart reliably.
  final String text;

  static String _clean(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// "First Middle Last" (no middle name: "First Last").
  String get full => text.trim().isNotEmpty
      ? _clean(text)
      : [first, middle, last].map(_clean).where((p) => p.isNotEmpty).join(' ');

  /// {firstName, middleName, lastName}, as passed between the form steps.
  /// Empty for a name typed in one box (nothing split is saved).
  Map<String, String> toParts() => text.trim().isNotEmpty
      ? const {}
      : {
          'firstName': _clean(first),
          'middleName': _clean(middle),
          'lastName': _clean(last),
        };

  /// Firestore fields `<prefix>FirstName`, `<prefix>MiddleName`,
  /// `<prefix>LastName` for the non-empty parts of [parts].
  static Map<String, String> fields(String prefix, Map<String, String> parts) {
    final out = <String, String>{};
    for (final (key, suffix) in const [
      ('firstName', 'FirstName'),
      ('middleName', 'MiddleName'),
      ('lastName', 'LastName'),
    ]) {
      final value = parts[key] ?? '';
      if (value.isNotEmpty) out['$prefix$suffix'] = value;
    }
    return out;
  }
}

/// The text controllers behind [PersonNameFields]: three boxes (First /
/// Middle / Last), or [PersonNameControllers.single] for one "Full Name
/// (First Middle Last)" box like the donor application.
class PersonNameControllers {
  PersonNameControllers() : isSingle = false;
  PersonNameControllers.single() : isSingle = true;

  final bool isSingle;
  final first = TextEditingController();
  final middle = TextEditingController();
  final last = TextEditingController();
  final fullName = TextEditingController();

  PersonName get value => isSingle
      ? PersonName(text: fullName.text)
      : PersonName(first: first.text, middle: middle.text, last: last.text);

  void dispose() {
    first.dispose();
    middle.dispose();
    last.dispose();
    fullName.dispose();
  }
}

/// First Name, Middle Name (optional) and Last Name fields for one person.
///
/// [whose] names the person in error messages ("the patient's"), [title]
/// is an optional heading above the fields, and [keyPrefix] gives each
/// field a key such as `patientFirstNameField` for tests.
class PersonNameFields extends StatelessWidget {
  const PersonNameFields({
    super.key,
    required this.controllers,
    required this.whose,
    required this.decoration,
    this.title,
    this.keyPrefix,
    this.icon = Icons.person_outline,
    this.spacing = 16,
  });

  final PersonNameControllers controllers;
  final String whose;
  final InputDecoration Function(String label, IconData icon) decoration;
  final String? title;
  final String? keyPrefix;
  final IconData icon;
  final double spacing;

  Key? _key(String part) =>
      keyPrefix == null ? null : ValueKey('$keyPrefix${part}NameField');

  Widget _field(
    String part,
    TextEditingController controller,
    String label, {
    String? requiredMessage,
  }) {
    return TextFormField(
      key: _key(part),
      controller: controller,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      decoration: decoration(label, icon),
      validator: requiredMessage == null
          ? null
          : (val) => val == null || val.trim().isEmpty ? requiredMessage : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (controllers.isSingle)
          TextFormField(
            key: _key('Full'),
            controller: controllers.fullName,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: decoration('Full Name (First Middle Last)', icon),
            validator: (val) {
              final words = (val ?? '').trim().split(RegExp(r'\s+'));
              if ((val ?? '').trim().isEmpty) {
                return 'Please enter $whose full name';
              }
              return words.length < 2
                  ? 'Enter $whose first and last name (middle name optional)'
                  : null;
            },
          )
        else ...[
          _field(
            'First',
            controllers.first,
            'First Name',
            requiredMessage: 'Please enter $whose first name',
          ),
          SizedBox(height: spacing),
          _field('Middle', controllers.middle, 'Middle Name (optional)'),
          SizedBox(height: spacing),
          _field(
            'Last',
            controllers.last,
            'Last Name',
            requiredMessage: 'Please enter $whose last name',
          ),
        ],
      ],
    );
  }
}
