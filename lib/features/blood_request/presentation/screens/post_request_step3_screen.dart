import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/services/secure_upload_api.dart';
import '../../../../core/theme/app_theme.dart';
import './post_request_step4_screen.dart';
import '../widgets/step_indicator.dart';
import '../../../help/presentation/help_guides_screen.dart';
import '../../../../core/widgets/person_name_fields.dart';
import '../../../profile/domain/sorsogon_locations.dart';

class PostRequestStep3Screen extends StatefulWidget {
  final String patientName;

  /// The patient's name as entered: firstName, middleName (may be empty),
  /// lastName. [patientName] is the same name as "First Middle Last".
  final Map<String, String> patientNameParts;
  final int patientAge;
  final String patientBirthday;
  final String patientSex;
  final String contactNumber;
  final String relativeName;

  /// The contact person's name as entered: firstName, middleName (may be empty), lastName.
  final Map<String, String> relativeNameParts;
  final String relationship;

  /// Who picks up the blood: by ("representative" | "someone_else"),
  /// name, firstName, middleName, lastName, contactNumber.
  final Map<String, String> bloodPickup;
  final String bloodType;
  final int unitsRequired;
  final String component;
  final String urgency;
  final DateTime neededByDate;

  /// Required time (optional, "HH:mm", Philippine time), shown on the
  /// donor card when specified (Official Workflow §4.3 #8).
  final String neededByTime;
  final String notes;

  const PostRequestStep3Screen({
    super.key,
    required this.patientName,
    this.patientNameParts = const {},
    required this.patientAge,
    required this.patientBirthday,
    required this.patientSex,
    required this.contactNumber,
    required this.relativeName,
    this.relativeNameParts = const {},
    required this.relationship,
    this.bloodPickup = const {},
    required this.bloodType,
    required this.unitsRequired,
    required this.component,
    required this.urgency,
    required this.neededByDate,
    this.neededByTime = '',
    required this.notes,
  });

  @override
  State<PostRequestStep3Screen> createState() => _PostRequestStep3ScreenState();
}

class _PostRequestStep3ScreenState extends State<PostRequestStep3Screen> {
  final _formKey = GlobalKey<FormState>();

  final _hospitalController = TextEditingController();

  /// The hospital's municipality (Sorsogon only, the project's scope): the
  /// donor card's General Location (Official Workflow §4.3 #6, D5).
  String? _hospitalMunicipality;
  // Physicians' names: one "Full Name (First Middle Last)" box each.
  final _attendingPhysician = PersonNameControllers.single();
  final _diagnosisController = TextEditingController();
  final _requestingPhysician = PersonNameControllers.single();

  /// The requesting physician is the attending physician: their name is
  /// not typed twice.
  bool _sameAsAttending = false;
  final _licenseController = TextEditingController();
  final _otherInfoController = TextEditingController();

  String? _brfFileName;
  String? _brfFileUrl;

  final SecureUploadApi _uploads = SecureUploadApi();
  final ImagePicker _imagePicker = ImagePicker();

  bool _isUploadingBrf = false;

  /// The requesting physician's name: the attending physician's when
  /// "Same as the attending physician" is checked.
  PersonName get _requestingPhysicianName =>
      _sameAsAttending ? _attendingPhysician.value : _requestingPhysician.value;

  @override
  void dispose() {
    _hospitalController.dispose();
    _attendingPhysician.dispose();
    _diagnosisController.dispose();
    _requestingPhysician.dispose();
    _licenseController.dispose();
    _otherInfoController.dispose();

    super.dispose();
  }

  // ============================================================
  // BRF IMAGE UPLOAD
  // ============================================================

  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: AppColors.primaryRed,
              ),
              title: const Text('Take a photo of the BRF'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: AppColors.primaryRed,
              ),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickBrfImage() async {
    if (_isUploadingBrf) return;

    try {
      final source = await _chooseImageSource();
      if (source == null) return; // sheet dismissed

      // Compressed to JPEG, kept large enough for PRC to read the form.
      final XFile? picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 2400,
        maxHeight: 2400,
      );

      if (picked == null) return; // picker cancelled

      final File file = File(picked.path);

      if (!await file.exists()) {
        throw Exception('The selected image could not be found.');
      }

      final String fileName = picked.name;

      if (mounted) {
        setState(() {
          _isUploadingBrf = true;
          _brfFileName = null;
          _brfFileUrl = null;
        });
      }

      // Private upload through the backend: the result is a secure://
      // reference (only the requester and PRC can view the form), not a
      // public link. It is saved in brfFileUrl.
      final ref = await _uploads.upload(
        file,
        SecureUploadKind.bloodRequestForm,
      );

      if (!mounted) return;

      setState(() {
        _brfFileName = fileName;
        _brfFileUrl = ref;
        _isUploadingBrf = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('BRF image uploaded securely.'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      // Never log the form's name, path or secure:// reference.
      debugPrint('BRF image upload error: $e');

      if (!mounted) return;

      setState(() {
        _isUploadingBrf = false;
        _brfFileName = null;
        _brfFileUrl = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not upload the BRF image: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ============================================================
  // NEXT STEP
  // ============================================================

  void _nextStep() {
    if (_isUploadingBrf) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please wait for the BRF image upload to finish.'),
          backgroundColor: Colors.orange,
        ),
      );

      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_brfFileName == null ||
        _brfFileName!.isEmpty ||
        _brfFileUrl == null ||
        _brfFileUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload a photo of the BRF before continuing.'),
          backgroundColor: Colors.red,
        ),
      );

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PostRequestStep4Screen(
          patientName: widget.patientName,
          patientNameParts: widget.patientNameParts,
          patientAge: widget.patientAge,
          patientBirthday: widget.patientBirthday,
          patientSex: widget.patientSex,
          contactNumber: widget.contactNumber,
          relativeName: widget.relativeName,
          relativeNameParts: widget.relativeNameParts,
          relationship: widget.relationship,
          bloodPickup: widget.bloodPickup,
          bloodType: widget.bloodType,
          unitsRequired: widget.unitsRequired,
          component: widget.component,
          urgency: widget.urgency,
          neededByDate: widget.neededByDate,
          neededByTime: widget.neededByTime,
          hospitalMunicipality: _hospitalMunicipality ?? '',
          notes: widget.notes,
          hospitalName: _hospitalController.text.trim(),
          attendingPhysician: _attendingPhysician.value.full,
          attendingPhysicianParts: _attendingPhysician.value.toParts(),
          clinicalDiagnosis: _diagnosisController.text.trim(),
          requestingPhysician: _requestingPhysicianName.full,
          requestingPhysicianParts: _requestingPhysicianName.toParts(),
          requestingPhysicianLicense: _licenseController.text.trim(),
          brfFileName: _brfFileName!,
          brfFileUrl: _brfFileUrl!,
          otherInfo: _otherInfoController.text.trim(),
        ),
      ),
    );
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      appBar: AppBar(
        title: const Text(
          'Apply for Blood Request',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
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
              // ==================================================
              // STEP INDICATOR
              // ==================================================
              const StepIndicator(currentStep: 3),

              const SizedBox(height: 18),

              // ==================================================
              // HEADER
              // ==================================================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),

                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.red.shade100),
                ),

                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,

                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.red.shade100),
                      ),

                      child: const Icon(
                        Icons.local_hospital_rounded,
                        color: AppColors.primaryRed,
                        size: 26,
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: const [
                          Text(
                            'Hospital & Medical Details',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryRed,
                              fontSize: 15,
                            ),
                          ),

                          SizedBox(height: 4),

                          Text(
                            'Provide the hospital information and '
                            'upload the Blood Request Form (BRF).',
                            style: TextStyle(
                              color: Colors.black54,
                              fontSize: 11,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // ==================================================
              // FACILITY & PHYSICIAN INFORMATION
              // ==================================================
              const Text(
                'Facility & Physician Information',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.black87,
                ),
              ),

              const SizedBox(height: 8),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                ),

                child: Column(
                  children: [
                    TextFormField(
                      controller: _hospitalController,
                      textCapitalization: TextCapitalization.words,
                      decoration: _inputDecoration(
                        'Hospital Name',
                        Icons.local_hospital_outlined,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter hospital name';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 14),

                    DropdownButtonFormField<String>(
                      key: const ValueKey('hospitalMunicipalityField'),
                      initialValue: _hospitalMunicipality,
                      isExpanded: true,
                      decoration: _inputDecoration(
                        'Hospital Municipality (Sorsogon)',
                        Icons.location_city_outlined,
                      ),
                      items: [
                        for (final m in sorsogonMunicipalities)
                          DropdownMenuItem(value: m, child: Text(m)),
                      ],
                      onChanged: (value) =>
                          setState(() => _hospitalMunicipality = value),
                      validator: (value) => value == null
                          ? "Please select the hospital's municipality"
                          : null,
                    ),

                    const SizedBox(height: 14),

                    PersonNameFields(
                      controllers: _attendingPhysician,
                      whose: "the attending physician's",
                      title: 'Attending physician',
                      keyPrefix: 'attendingPhysician',
                      icon: Icons.medical_services_outlined,
                      spacing: 14,
                      decoration: _inputDecoration,
                    ),

                    const SizedBox(height: 14),

                    TextFormField(
                      controller: _diagnosisController,
                      decoration: _inputDecoration(
                        'Clinical Diagnosis',
                        Icons.sick_outlined,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter clinical diagnosis';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 14),

                    const Text(
                      'Requesting physician',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    // Own Material so the tile's ink shows on the white card.
                    Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        key: const ValueKey('sameAsAttendingCheckbox'),
                        value: _sameAsAttending,
                        onChanged: (checked) =>
                            setState(() => _sameAsAttending = checked ?? false),
                        title: const Text(
                          'Same as the attending physician',
                          style: TextStyle(fontSize: 13),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeColor: AppColors.primaryRed,
                      ),
                    ),
                    if (_sameAsAttending)
                      ListenableBuilder(
                        listenable: _attendingPhysician.fullName,
                        builder: (context, _) {
                          final name = _attendingPhysician.value.full;
                          return Text(
                            name.isEmpty
                                ? 'Enter the attending physician'
                                      's name above.'
                                : name,
                            key: const ValueKey('requestingSameAsName'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: name.isEmpty
                                  ? FontWeight.normal
                                  : FontWeight.w600,
                              color: name.isEmpty
                                  ? Colors.black45
                                  : Colors.black87,
                            ),
                          );
                        },
                      )
                    else
                      PersonNameFields(
                        controllers: _requestingPhysician,
                        whose: "the requesting physician's",
                        keyPrefix: 'requestingPhysician',
                        icon: Icons.badge_outlined,
                        spacing: 14,
                        decoration: _inputDecoration,
                      ),

                    const SizedBox(height: 14),

                    TextFormField(
                      key: const ValueKey('requestingPhysicianLicenseField'),
                      controller: _licenseController,
                      textInputAction: TextInputAction.next,
                      decoration: _inputDecoration(
                        'PRC License Number',
                        Icons.verified_outlined,
                      ),
                      validator: (val) => val == null || val.trim().isEmpty
                          ? "Please enter the requesting physician's license number"
                          : null,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // ==================================================
              // BRF DOCUMENT
              // ==================================================
              const Text(
                'Blood Request Form (BRF)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.black87,
                ),
              ),

              const SizedBox(height: 8),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),

                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.grey.shade200),
                ),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    const Text(
                      'Upload Medical Certificate / Request Slip',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),

                    const SizedBox(height: 10),

                    // ==================================================
                    // UPLOAD AREA
                    // ==================================================
                    GestureDetector(
                      onTap: _isUploadingBrf ? null : _pickBrfImage,

                      child: CustomPaint(
                        painter: _DashedBorderPainter(
                          color: _brfFileName != null
                              ? Colors.green
                              : Colors.grey.shade400,
                          radius: 10,
                        ),

                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 22,
                          ),

                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,

                            children: [
                              if (_isUploadingBrf)
                                const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.primaryRed,
                                  ),
                                )
                              else
                                Icon(
                                  _brfFileName != null
                                      ? Icons.check_circle_outline
                                      : Icons.add_a_photo_outlined,
                                  size: 34,
                                  color: _brfFileName != null
                                      ? Colors.green
                                      : Colors.grey.shade600,
                                ),

                              const SizedBox(height: 8),

                              Text(
                                _isUploadingBrf
                                    ? 'Uploading BRF...'
                                    : _brfFileName == null
                                    ? 'Tap to upload a photo of the BRF'
                                    : 'BRF uploaded successfully',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _brfFileName != null
                                      ? Colors.green
                                      : Colors.black87,
                                ),
                              ),

                              const SizedBox(height: 4),

                              Text(
                                _brfFileName == null
                                    ? 'JPEG or PNG image'
                                    : _brfFileName!,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // ==================================================
                    // OTHER INFORMATION
                    // ==================================================
                    TextFormField(
                      controller: _otherInfoController,
                      maxLines: 3,
                      decoration: _inputDecoration(
                        'Other Info (Optional)',
                        Icons.info_outline,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ==================================================
              // INFORMATION BOX
              // ==================================================
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),

                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.shade200),
                ),

                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Colors.blue,
                      size: 20,
                    ),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        'Please upload a valid Blood Request Form '
                        '(BRF) image. Make sure the whole form is clear '
                        'and readable. The date and other information '
                        'contained in the uploaded form will be '
                        'used for PRC admin verification.',
                        style: TextStyle(
                          color: Colors.blue.shade900,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // ==================================================
              // NAVIGATION
              // ==================================================
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isUploadingBrf
                          ? null
                          : () => Navigator.pop(context),

                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.primaryRed),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),

                      child: const Text(
                        'Back',
                        style: TextStyle(
                          color: AppColors.primaryRed,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    flex: 2,

                    child: ElevatedButton(
                      onPressed: _isUploadingBrf ? null : _nextStep,

                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),

                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,

                        children: [
                          Text(
                            'Next: Review & Submit',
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

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // INPUT DECORATION
  // ============================================================

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,

      labelStyle: const TextStyle(fontSize: 12, color: Colors.grey),

      prefixIcon: Icon(icon, color: AppColors.primaryRed, size: 20),

      filled: true,
      fillColor: Colors.white,

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(9),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),

      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(9)),
        borderSide: BorderSide(color: AppColors.primaryRed, width: 1.5),
      ),

      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(9)),
        borderSide: BorderSide(color: Colors.red),
      ),

      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }
}

// ============================================================
// DASHED BORDER
// ============================================================

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    final RRect rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
      Radius.circular(radius),
    );

    const double dashWidth = 6;
    const double dashSpace = 4;

    final Path path = Path();

    path.addRRect(rrect);
    final ui.PathMetric metric = path.computeMetrics().first;

    double distance = 0;

    while (distance < metric.length) {
      final double end = distance + dashWidth;

      final Path extract = metric.extractPath(
        distance,
        end > metric.length ? metric.length : end,
      );

      canvas.drawPath(extract, paint);

      distance += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}
