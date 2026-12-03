/// Blood components and units the requester enters on the Blood Request Form
/// (Official Workflow §2.1). PRC confirms both against the hospital-issued
/// BRF before approving the request (admin portal: saveRequestedUnits sets
/// unitsConfirmedAt).
///
/// Keep in sync with BLOOD_COMPONENTS and MAX_REQUEST_UNITS in the admin
/// portal (src/services/firestore/requestService.js) and with
/// validRequestUnits() / bloodComponents() in firestore.rules.
abstract final class BloodComponents {
  static const all = [
    'Whole Blood',
    'Red Blood Cells',
    'Platelets',
    'Plasma',
    'Cryoprecipitate',
  ];

  /// Largest number of units one request may ask for.
  static const maxUnits = 20;
}
