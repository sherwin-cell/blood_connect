import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../profile/data/profile_service.dart';
import '../../../profile/domain/birthday.dart';
import 'post_request_step2_screen.dart';
import '../widgets/step_indicator.dart';
import '../../../help/presentation/help_guides_screen.dart';
import '../../../../core/widgets/date_pickers.dart';
import '../../../../core/widgets/person_name_fields.dart';

class PostRequestStep1Screen extends StatefulWidget {
  const PostRequestStep1Screen({
    super.key,
    this.currentUid,
    this.fetchBirthday,
    this.saveBirthdayIfMissing,
  });

  /// Test hooks; default to FirebaseAuth and [ProfileService].
  final String? Function()? currentUid;
  final Future<DateTime?> Function(String uid)? fetchBirthday;
  final Future<void> Function(String uid, DateTime birthDate)?
  saveBirthdayIfMissing;

  @override
  State<PostRequestStep1Screen> createState() => _PostRequestStep1ScreenState();
}

class _PostRequestStep1ScreenState extends State<PostRequestStep1Screen> {
  final _formKey = GlobalKey<FormState>();

  // Every name on the request: First / Middle (optional) / Last.
  // One "Full Name (First Middle Last)" box each, like the donor application.
  final _patientName = PersonNameControllers.single();
  final _relativeName = PersonNameControllers.single();
  final _pickupName = PersonNameControllers.single();
  final _pickupContactController = TextEditingController();

  /// Who picks up the blood: the representative, or someone else.
  String _pickupBy = 'representative';
  final _ageController = TextEditingController();
  final _bdayController = TextEditingController();
  final _contactController = TextEditingController();

  String _selectedSex = 'Male';
  final List<String> _sexOptions = ['Male', 'Female', 'Other'];

  String _selectedRelationship = 'Family Member';
  final List<String> _relationships = [
    'Self',
    'Family Member',
    'Relative',
    'Friend',
    'Other',
  ];

  /// "Who is the patient?" in the requester's words; the stored value is
  /// the representative's relationship to the patient (Self = the patient
  /// is the requester, who is also the representative).
  static const _relationshipLabels = {
    'Self': 'Me (I am the patient)',
    'Family Member': 'My family member',
    'Relative': 'My relative',
    'Friend': 'My friend',
    'Other': 'Someone else',
  };

  /// Requester's own birthday from `users/{uid}` (entered at sign-up).
  DateTime? _profileBirthDate;
  DateTime? _pickedBirthDate;

  /// True while Next is saving the birthday: further taps are ignored so
  /// step 2 is opened only once.
  bool _saving = false;

  String? _uid() =>
      (widget.currentUid ?? () => FirebaseAuth.instance.currentUser?.uid)();

  bool get _isSelf => _selectedRelationship == 'Self';

  /// The patient is the requester and the profile has a birthday: the
  /// birthday and age are shown read-only.
  bool get _birthdayLocked => _isSelf && _profileBirthDate != null;

  @override
  void initState() {
    super.initState();
    _loadProfileBirthday();
  }

  Future<void> _loadProfileBirthday() async {
    final uid = _uid();
    if (uid == null) return;
    try {
      final birthDate =
          await (widget.fetchBirthday ?? ProfileService().fetchBirthday)(uid);
      if (!mounted) return;
      setState(() {
        _profileBirthDate = birthDate;
        if (_birthdayLocked) _applyBirthDate(birthDate!);
      });
    } catch (e) {
      debugPrint('Could not load profile birthday: $e');
    }
  }

  void _applyBirthDate(DateTime date) {
    _pickedBirthDate = date;
    _bdayController.text = Birthday.format(date);
    _ageController.text = Birthday.age(date).toString();
  }

  void _onRelationshipChanged(String? value) {
    final wasLocked = _birthdayLocked;
    setState(() {
      _selectedRelationship = value ?? 'Family Member';
      if (_birthdayLocked) {
        _applyBirthDate(_profileBirthDate!);
      } else if (wasLocked) {
        // Patient is someone else now: their birthday is entered here.
        _pickedBirthDate = null;
        _bdayController.clear();
        _ageController.clear();
      }
    });
  }

  @override
  void dispose() {
    _patientName.dispose();
    _relativeName.dispose();
    _pickupName.dispose();
    _pickupContactController.dispose();
    _ageController.dispose();
    _bdayController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  // Helper method to show Date Picker for Birthday without the pencil icon
  Future<void> _selectBirthday(BuildContext context) async {
    if (_birthdayLocked) return; // Read-only from the profile.
    final DateTime? picked = await showBirthdayPicker(
      context,
      title: "Patient's date of birth",
      initialDate: _pickedBirthDate,
      firstDate: Birthday.firstDate,
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      // YYYY-MM-DD, with age calculated from the full date.
      setState(() => _applyBirthDate(picked));
    }
  }

  Future<void> _nextStep() async {
    if (_saving) return; // a second tap while the birthday is saving
    if (!_formKey.currentState!.validate()) return;

    // Self patient on a legacy account: store the birthday once.
    final uid = _uid();
    final picked = _pickedBirthDate;
    if (_isSelf && _profileBirthDate == null && uid != null && picked != null) {
      setState(() => _saving = true);
      try {
        await (widget.saveBirthdayIfMissing ??
            ProfileService().saveBirthdayIfMissing)(uid, picked);
        _profileBirthDate = picked;
      } catch (e) {
        debugPrint('Could not save birthday to profile: $e');
      }
      if (!mounted) return;
      setState(() => _saving = false);
    }

    // Self: the patient is the requester, who is also the representative.
    final representative = _isSelf ? _patientName.value : _relativeName.value;
    final contactNumber = _contactController.text.trim();
    final pickup = _pickupBy == 'someone_else'
        ? {
            'by': 'someone_else',
            'name': _pickupName.value.full,
            ..._pickupName.value.toParts(),
            'contactNumber': _pickupContactController.text.trim(),
          }
        : {
            'by': 'representative',
            'name': representative.full,
            ...representative.toParts(),
            'contactNumber': contactNumber,
          };

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PostRequestStep2Screen(
          patientName: _patientName.value.full,
          patientNameParts: _patientName.value.toParts(),
          patientAge: int.parse(_ageController.text.trim()),
          patientBirthday: _bdayController.text.trim(),
          patientSex: _selectedSex,
          contactNumber: contactNumber,
          relativeName: representative.full,
          relativeNameParts: representative.toParts(),
          relationship: _selectedRelationship,
          bloodPickup: pickup,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Apply for Blood Request',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primaryRed,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [const HelpButton(section: HelpSectionTitles.requestingBlood)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Clean Shared Circular Step Indicator for Step 1
              const StepIndicator(currentStep: 1),
              const SizedBox(height: 16),

              // Top Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade100),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.person,
                      color: AppColors.primaryRed,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Patient Information',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryRed,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Provide complete patient and contact credentials.',
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 11,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Personal & Contact Details',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),

              // Form Card Container
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Who is the patient? (the representative's relationship)
                    DropdownButtonFormField<String>(
                      key: const ValueKey('relationshipField'),
                      initialValue: _selectedRelationship,
                      decoration: _inputDecoration(
                        'Who is the patient?',
                        Icons.group_outlined,
                      ),
                      items: _relationships
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(_relationshipLabels[r] ?? r),
                            ),
                          )
                          .toList(),
                      onChanged: _onRelationshipChanged,
                    ),
                    const SizedBox(height: 16),

                    // 1. Patient's full name (First Middle Last)
                    PersonNameFields(
                      controllers: _patientName,
                      whose: "the patient's",
                      title: "Patient's name",
                      keyPrefix: 'patient',
                      decoration: _inputDecoration,
                    ),
                    const SizedBox(height: 16),

                    // Row for Age & Sex
                    Row(
                      children: [
                        // 2. Age
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _ageController,
                            readOnly: _birthdayLocked,
                            keyboardType: TextInputType.number,
                            decoration: _inputDecoration(
                              'Age',
                              Icons.cake_outlined,
                            ),
                            validator: (val) =>
                                val == null || int.tryParse(val) == null
                                ? 'Valid age required'
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        // 4. Sex
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedSex,
                            decoration: _inputDecoration(
                              'Sex',
                              Icons.wc_outlined,
                            ),
                            items: _sexOptions
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(s),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _selectedSex = val ?? 'Male'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // 3. Birthday
                    TextFormField(
                      controller: _bdayController,
                      readOnly: true,
                      onTap: _birthdayLocked
                          ? null
                          : () => _selectBirthday(context),
                      decoration:
                          _inputDecoration(
                            'Birthday (YYYY-MM-DD)',
                            Icons.calendar_today_rounded,
                          ).copyWith(
                            suffixIcon: _birthdayLocked
                                ? const Icon(
                                    Icons.lock_outline,
                                    size: 18,
                                    color: Colors.black38,
                                  )
                                : null,
                            helperText: _birthdayLocked
                                ? 'From your profile'
                                : (_isSelf
                                      ? 'Saved to your profile once'
                                      : null),
                            helperStyle: const TextStyle(
                              fontSize: 10,
                              color: Colors.black45,
                            ),
                          ),
                      validator: (val) => val == null || val.isEmpty
                          ? 'Please select birthday'
                          : null,
                    ),
                    const SizedBox(height: 16),

                    // Representative: the patient themselves for Self.
                    const Divider(height: 24),
                    if (_isSelf)
                      Container(
                        key: const ValueKey('selfRepresentativeNote'),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.badge_outlined,
                              color: AppColors.primaryRed,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'You are the patient, so you are also the '
                                'representative PRC contacts.',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      PersonNameFields(
                        controllers: _relativeName,
                        whose: "the representative's",
                        title: "Representative's name",
                        keyPrefix: 'relative',
                        icon: Icons.badge_outlined,
                        decoration: _inputDecoration,
                      ),
                    const SizedBox(height: 16),

                    // Contact number of the representative
                    TextFormField(
                      key: const ValueKey('representativeContactField'),
                      controller: _contactController,
                      keyboardType: TextInputType.phone,
                      decoration: _inputDecoration(
                        _isSelf
                            ? 'Your Contact Number'
                            : 'Representative Contact Number',
                        Icons.phone_outlined,
                      ),
                      validator: (val) => val == null || val.trim().length < 7
                          ? 'Enter a valid contact number'
                          : null,
                    ),

                    // Who picks up the blood from PRC.
                    const Divider(height: 32),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('pickupByField'),
                      initialValue: _pickupBy,
                      decoration: _inputDecoration(
                        'Who will pick up the blood?',
                        Icons.local_shipping_outlined,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'representative',
                          child: Text(_isSelf ? 'Me' : 'The representative'),
                        ),
                        const DropdownMenuItem(
                          value: 'someone_else',
                          child: Text('Someone else'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _pickupBy = value ?? 'representative'),
                    ),
                    if (_pickupBy == 'someone_else') ...[
                      const SizedBox(height: 16),
                      PersonNameFields(
                        controllers: _pickupName,
                        whose: "the pick-up person's",
                        title: 'Person picking up the blood',
                        keyPrefix: 'pickup',
                        icon: Icons.person_pin_outlined,
                        decoration: _inputDecoration,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('pickupContactField'),
                        controller: _pickupContactController,
                        keyboardType: TextInputType.phone,
                        decoration: _inputDecoration(
                          'Pick-up Person Contact Number',
                          Icons.phone_outlined,
                        ),
                        validator: (val) => val == null || val.trim().length < 7
                            ? 'Enter a valid contact number'
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Bottom Info Box
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Colors.orange,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Ensure patient details match official medical records for smooth coordination.',
                        style: TextStyle(
                          color: Colors.amber.shade900,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Next Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const ValueKey('requestStep1Next'),
                  onPressed: _saving ? null : _nextStep,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    disabledBackgroundColor: AppColors.primaryRed.withValues(
                      alpha: 0.6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Text(
                              'Next: Blood Details',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(fontSize: 12, color: Colors.grey),
      prefixIcon: Icon(icon, color: AppColors.primaryRed, size: 20),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }
}
