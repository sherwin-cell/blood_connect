import 'package:blood_connect/core/widgets/person_name_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names read First Middle Last, without a missing middle name', () {
    expect(
      const PersonName(
        first: ' Juan ',
        middle: 'Santos',
        last: 'Dela  Cruz',
      ).full,
      'Juan Santos Dela Cruz',
    );
    expect(
      const PersonName(first: 'Juan', last: 'Dela Cruz').full,
      'Juan Dela Cruz',
    );
  });

  test('stored fields use the prefix and skip empty parts', () {
    final parts = const PersonName(first: 'Ana', last: 'Reyes').toParts();
    expect(PersonName.fields('attendingPhysician', parts), {
      'attendingPhysicianFirstName': 'Ana',
      'attendingPhysicianLastName': 'Reyes',
    });
  });

  test('one box: the typed full name, tidied and not split', () {
    const name = PersonName(text: '  Juan   Santos Dela Cruz ');
    expect(name.full, 'Juan Santos Dela Cruz');
    expect(name.toParts(), isEmpty);
    expect(PersonName.fields('patient', name.toParts()), isEmpty);
  });
}
