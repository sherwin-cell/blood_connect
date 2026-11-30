/// Health-screening questions on the Donor Registration Form (step 3).
///
/// Answers are stored on donors/{uid}.eligibilityAnswers keyed by the
/// question number as a string ("1" … "11"). Questions 1–10 are mandatory;
/// question 11 applies to female applicants only and may be left blank.
const List<MapEntry<int, String>> donorScreeningQuestions = [
  MapEntry(1, '1. Do you feel well and healthy today?'),
  MapEntry(
    2,
    '2. Have you ever been refused as a blood donor or told not to donate for any reasons?',
  ),
  MapEntry(
    3,
    '3. Have you within the last 12 hours taken liquor, beer, or any drinks with alcohol?',
  ),
  MapEntry(
    4,
    '4. In the past 4 weeks, have you taken any medications and/or vaccinations?',
  ),
  MapEntry(
    5,
    '5. In the past 3 months, have you donated whole blood, platelets, or plasma?',
  ),
  MapEntry(
    6,
    '6. In the past 12 months, had surgical operation, dental extraction, tattoo, or piercing?',
  ),
  MapEntry(
    7,
    '7. Had sexual contact with high risk individuals or engaged in unprotected/casual sex?',
  ),
  MapEntry(
    8,
    '8. Had jaundice, hepatitis, or personal contact with a person who had hepatitis?',
  ),
  MapEntry(
    9,
    '9. Taken prohibited drugs (orally, by nose, or by injection)?',
  ),
  MapEntry(
    10,
    '10. Had a positive test for the HIV virus, Hepatitis virus, Syphilis, or Malaria?',
  ),
  MapEntry(
    11,
    '11. [For Females] Are you currently pregnant, or have you ever been pregnant?',
  ),
];
