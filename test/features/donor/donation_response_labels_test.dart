import 'package:blood_connect/core/constants/statuses.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §4.4-§4.5: a donor responds with blood already
/// collected; the response assigns that donation to the chosen request.
void main() {
  test('a response with donated blood reads as assigned, not donated', () {
    expect(
      OfferStatus.label('donated', source: 'donation'),
      'Assigned to this request',
    );
  });

  test('older offers PRC marked donated keep their label', () {
    expect(OfferStatus.label('donated'), 'Donated');
  });

  test('a donation PRC did not use for the request has a readable label', () {
    expect(OfferStatus.label('not_used'), 'Not used – available again');
    expect(
      OfferStatus.label('not_used', source: 'donation'),
      'Not used – available again',
    );
  });
}
