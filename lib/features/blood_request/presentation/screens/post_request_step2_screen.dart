import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_theme.dart';
import './post_request_step3_screen.dart';
import '../widgets/step_indicator.dart';
import '../../../../core/constants/statuses.dart';
import '../../../help/presentation/help_guides_screen.dart';
import '../../domain/blood_components.dart';
import '../../../../core/widgets/date_pickers.dart';

class PostRequestStep2Screen extends StatefulWidget {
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

  const PostRequestStep2Screen({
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
  });

  @override
  State<PostRequestStep2Screen> createState() => _PostRequestStep2ScreenState();
}

class _PostRequestStep2ScreenState extends State<PostRequestStep2Screen> {
  final _formKey = GlobalKey<FormState>();
  String? _selectedBloodType;
  String? _selectedComponent;
  String _urgency = RequestUrgency.normal;
  DateTime? _neededByDate;
  // Optional (Official Workflow §4.3: "Required Time, when specified").
  TimeOfDay? _neededByTime;

  String get _neededByTimeText => _neededByTime == null
      ? ''
      : '${_neededByTime!.hour.toString().padLeft(2, '0')}:'
            '${_neededByTime!.minute.toString().padLeft(2, '0')}';

  Future<void> _pickNeededByTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _neededByTime ?? const TimeOfDay(hour: 8, minute: 0),
      helpText: 'Blood needed by (time)',
    );
    if (picked != null) setState(() => _neededByTime = picked);
  }

  final _notesController = TextEditingController();
  // Typed by the requester (whole number, 1 to BloodComponents.maxUnits;
  // the Firestore rules allow the same range).
  final _unitsController = TextEditingController();

  final List<String> _bloodTypes = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  @override
  void dispose() {
    _notesController.dispose();
    _unitsController.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_selectedBloodType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a blood type'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    final units = int.tryParse(_unitsController.text.trim());
    if (units == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the number of units needed'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (units < 1 || units > BloodComponents.maxUnits) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Units needed must be from 1 to ${BloodComponents.maxUnits}',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_selectedComponent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the blood component'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    if (_neededByDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select the date the blood is needed by'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PostRequestStep3Screen(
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
          bloodType: _selectedBloodType!,
          unitsRequired: units,
          component: _selectedComponent!,
          urgency: _urgency,
          neededByDate: _neededByDate!,
          neededByTime: _neededByTimeText,
          notes: _notesController.text.trim(),
        ),
      ),
    );
  }

  Future<void> _pickNeededByDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showNeededByPicker(
      context,
      initialDate: _neededByDate,
      maxDays: 90,
      today: today,
    );
    if (picked != null) {
      setState(() => _neededByDate = picked);
    }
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
              // Clean Shared Circular Step Indicator for Step 2
              const StepIndicator(currentStep: 2),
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
                      Icons.water_drop,
                      color: AppColors.primaryRed,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Blood Requirements',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryRed,
                              fontSize: 14,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Enter the blood type, units and blood '
                            'component written on your Blood Request Form, '
                            'and when the blood is needed.',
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
                'Blood Details',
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
                    // 1. Blood Type Needed
                    DropdownButtonFormField<String>(
                      key: const ValueKey('bloodTypeField'),
                      initialValue: _selectedBloodType,
                      decoration: _inputDecoration(
                        'Blood Type Needed',
                        Icons.water_drop_outlined,
                      ),
                      hint: const Text('Select blood type'),
                      items: _bloodTypes
                          .map(
                            (t) => DropdownMenuItem(value: t, child: Text(t)),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _selectedBloodType = val),
                    ),
                    const SizedBox(height: 16),

                    // 2. Units Needed
                    TextFormField(
                      key: const ValueKey('unitsField'),
                      controller: _unitsController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration:
                          _inputDecoration(
                            'Units Needed',
                            Icons.list_alt_outlined,
                          ).copyWith(
                            hintText:
                                'Enter number of units (1-${BloodComponents.maxUnits})',
                          ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Blood Component
                    DropdownButtonFormField<String>(
                      key: const ValueKey('componentField'),
                      initialValue: _selectedComponent,
                      decoration: _inputDecoration(
                        'Blood Component',
                        Icons.science_outlined,
                      ),
                      hint: const Text('Select blood component'),
                      items: BloodComponents.all
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _selectedComponent = val),
                    ),
                    const SizedBox(height: 16),

                    // 4. Urgency
                    const Text(
                      'Urgency',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: RequestUrgency.normal,
                            label: Text('Normal'),
                            icon: Icon(Icons.schedule),
                          ),
                          ButtonSegment(
                            value: RequestUrgency.urgent,
                            label: Text('Urgent'),
                            icon: Icon(Icons.priority_high),
                          ),
                        ],
                        selected: {_urgency},
                        onSelectionChanged: (selection) =>
                            setState(() => _urgency = selection.first),
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: Colors.red.shade50,
                          selectedForegroundColor: AppColors.primaryRed,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 5. Needed by date
                    InkWell(
                      key: const ValueKey('neededByField'),
                      onTap: _pickNeededByDate,
                      borderRadius: BorderRadius.circular(8),
                      child: InputDecorator(
                        decoration: _inputDecoration(
                          'Needed By',
                          Icons.event_outlined,
                        ),
                        child: Text(
                          _neededByDate == null
                              ? 'Select date'
                              : DateFormat(
                                  'MMM d, yyyy',
                                ).format(_neededByDate!),
                          style: TextStyle(
                            color: _neededByDate == null
                                ? Colors.grey.shade600
                                : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 6. Required time (optional)
                    InkWell(
                      key: const ValueKey('neededByTimeField'),
                      onTap: _pickNeededByTime,
                      borderRadius: BorderRadius.circular(8),
                      child: InputDecorator(
                        decoration:
                            _inputDecoration(
                              'Time Needed (optional)',
                              Icons.schedule_outlined,
                            ).copyWith(
                              suffixIcon: _neededByTime == null
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear time',
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () =>
                                          setState(() => _neededByTime = null),
                                    ),
                            ),
                        child: Text(
                          _neededByTime == null
                              ? 'Any time that day'
                              : _neededByTime!.format(context),
                          style: TextStyle(
                            color: _neededByTime == null
                                ? Colors.grey.shade600
                                : Colors.black87,
                          ),
                        ),
                      ),
                    ),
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
                        'Enter the units and blood component exactly as '
                        'written on your BRF. PRC checks them against the BRF '
                        'when they review your request.',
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

              // Footer Action Buttons
              Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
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
                      onPressed: _nextStep,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text(
                            'Next: Hospital Info',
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
