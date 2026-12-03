import 'package:blood_connect/features/blood_request/domain/request_summary.dart';
import 'package:blood_connect/features/donor/presentation/donor_offer_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Official Workflow §4.1-§4.5: a donor responds with an already-collected
/// donation PRC confirmed available, only for its confirmed blood type.
void main() {
  RequestSummary request(String type) => RequestSummary.fromFirestore('r1', {
    'status': 'approved',
    'bloodType': type,
    'unitsNeeded': 1,
    'outstandingUnits': 1,
    'acceptingOffers': true,
  });
  const active = {
    'donorStatus': 'approved',
    'isDonor': true,
    'donorActivationStatus': 'active',
    'bloodType': 'A+',
    'confirmedBloodType': 'O+',
    // Resting for months: does not stop choosing a request.
    'nextEligibleDonationDate': '2099-01-01',
  };

  test('no available donation: nothing to respond with yet', () {
    const state = DonorOfferState(donor: active);
    expect(state.reasonFor(request('O+')), contains('after you give blood'));
  });

  test('an available donation of the same confirmed type', () {
    const state = DonorOfferState(
      donor: active,
      availableDonations: [
        {'id': 'd1', 'confirmedBloodType': 'O+'},
      ],
    );
    expect(state.bloodType, 'O+');
    expect(state.reasonFor(request('O+')), isNull);
    expect(state.donationFor(request('O+'))!['id'], 'd1');
    expect(state.reasonFor(request('A+')), contains('this request needs A+'));
  });

  test('already chosen, or no longer a donor', () {
    const chosen = DonorOfferState(
      donor: active,
      activeOfferRequestIds: {'r1'},
      availableDonations: [
        {'id': 'd2', 'confirmedBloodType': 'O+'},
      ],
    );
    expect(chosen.reasonFor(request('O+')), contains('You chose this request'));
    final withdrawn = DonorOfferState(
      donor: {...active, 'donorActivationStatus': 'withdrawn'},
      availableDonations: [
        {'id': 'd1', 'confirmedBloodType': 'O+'},
      ],
    );
    expect(withdrawn.reasonFor(request('O+')), contains('no longer'));
  });
}
