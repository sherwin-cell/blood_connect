import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/services/member_id_service.dart';
import '../../profile/domain/birthday.dart';
import '../data/auth_service.dart';
import 'login_screen.dart';
import '../../../core/widgets/date_pickers.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _authService = AuthService();
  final _firestoreService = FirestoreService();

  final _formKeyStep1 = GlobalKey<FormState>();
  final _formKeyStep2 = GlobalKey<FormState>();

  int _currentStep = 0;

  // Controllers
  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _birthdayController = TextEditingController();

  // Date of Birth: entered once here, read-only everywhere else.
  DateTime? _birthDate;

  // Step 1 Options
  String? _selectedSuffix;
  bool _hasNoMiddleName = false;
  final List<String> _suffixOptions = ['JR.', 'SR.', 'III', 'IV', 'V'];

  // Loading States
  bool _isSubmitting = false;
  bool _isGoogleLoading = false;

  // Password visibility
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  // Gesture Recognizers for Legal Links
  late TapGestureRecognizer _termsRecognizer;
  late TapGestureRecognizer _privacyRecognizer;

  final RegExp _emailRegex = RegExp(
    r"^[a-zA-Z0-9.a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9]+\.[a-zA-Z]+",
  );

  @override
  void initState() {
    super.initState();

    // Launch Terms and Conditions live URL
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () async {
        final Uri url = Uri.parse(
          'https://sherwin-cell.github.io/blood-connect-legal/terms.html',
        );
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          if (mounted) {
            _showSnackBar('Could not launch Terms and Conditions.');
          }
        }
      };

    // Launch Privacy Notice live URL
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () async {
        final Uri url = Uri.parse(
          'https://sherwin-cell.github.io/blood-connect-legal/privacy.html',
        );
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
          if (mounted) {
            _showSnackBar('Could not launch Privacy Notice.');
          }
        }
      };
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _birthdayController.dispose();
    super.dispose();
  }

  Future<void> _selectBirthday() async {
    final now = DateTime.now();
    final picked = await showBirthdayPicker(
      context,
      initialDate: _birthDate ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: Birthday.firstDate,
      lastDate: now,
    );
    if (picked == null) return;
    setState(() {
      _birthDate = DateTime(picked.year, picked.month, picked.day);
      _birthdayController.text = Birthday.format(_birthDate!);
    });
  }

  void _nextStep() {
    if (_currentStep == 0) {
      if (!_formKeyStep1.currentState!.validate()) return;
      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (!_formKeyStep2.currentState!.validate()) return;
      setState(() => _currentStep = 2);
    }
  }

  void _prevStep() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _returnToAuthGate() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _onRegisterPressed() async {
    if (_isSubmitting || _isGoogleLoading) return;

    final birthDate = _birthDate;
    final birthdayError = Birthday.validate(birthDate);
    if (birthdayError != null) {
      _showSnackBar(birthdayError);
      setState(() => _currentStep = 0);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      final firstName = _firstNameController.text.trim().toUpperCase();
      final middleName = _hasNoMiddleName
          ? ''
          : _middleNameController.text.trim().toUpperCase();
      final lastName = _lastNameController.text.trim().toUpperCase();
      final suffix = _selectedSuffix ?? '';

      final List<String> nameParts = [firstName];

      if (middleName.isNotEmpty) {
        nameParts.add(middleName);
      }

      nameParts.add(lastName);

      if (suffix.isNotEmpty) {
        nameParts.add(suffix);
      }

      final fullName = nameParts.join(' ');

      final userCredential = await _authService.register(
        email: email,
        password: password,
      );

      final user = userCredential.user;

      if (user == null) {
        throw FirebaseAuthException(
          code: 'unknown',
          message: 'Unable to create your account.',
        );
      }

      await user.updateDisplayName(fullName);

      await _firestoreService.createUserProfile(
        uid: user.uid,
        fullname: fullName,
        email: email,
        birthday: Birthday.format(birthDate!),
      );

      // The account exists: ask the backend for its Member ID. Not awaited,
      // so sign-up never depends on it; ProfileGate retries if it fails.
      unawaited(MemberIdService.instance.ensureAssigned(user.uid));

      await _authService.sendEmailVerification();

      _returnToAuthGate();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showSnackBar(AuthService.getErrorMessage(e));
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('An unexpected error occurred. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _onGoogleSignInPressed() async {
    if (_isSubmitting || _isGoogleLoading) return;

    setState(() => _isGoogleLoading = true);

    try {
      final userCredential = await _authService.signInWithGoogle();

      if (userCredential == null || userCredential.user == null) {
        if (!mounted) return;
        _showSnackBar('Google Sign-In was cancelled.');
        return;
      }

      _returnToAuthGate();
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      _showSnackBar(AuthService.getErrorMessage(e));
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Google registration failed. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  void _showSnackBar(String message, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? null : Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: 40,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black, size: 18),
          onPressed: _prevStep,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildProgressIndicator(),
              const SizedBox(height: 24),

              Row(
                children: [
                  const SizedBox(width: 4),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                      children: [
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Image.asset(
                              'assets/images/blood_connect_logo.png',
                              width: 32,
                              height: 32,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const TextSpan(
                          text: 'Blood-',
                          style: TextStyle(color: AppColors.primaryRed),
                        ),
                        const TextSpan(
                          text: 'Connect',
                          style: TextStyle(color: Colors.black87),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              const Text(
                "Let's Get Started!",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 24),

              if (_currentStep == 0) _buildStep1(),
              if (_currentStep == 1) _buildStep2(),
              if (_currentStep == 2) _buildStep3(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressIndicator() {
    return Row(
      children: List.generate(3, (index) {
        final isActive = index <= _currentStep;

        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: index < 2 ? 6 : 0),
            height: 3,
            decoration: BoxDecoration(
              color: isActive ? AppColors.primaryRed : Colors.grey.shade200,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _formKeyStep1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _firstNameController,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                  ],
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                  decoration: _inputDecoration('FIRST NAME'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'First name is required';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 1,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedSuffix,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                  decoration: _inputDecoration('SUFFIX'),
                  items: _suffixOptions.map((suffix) {
                    return DropdownMenuItem(value: suffix, child: Text(suffix));
                  }).toList(),
                  onChanged: (value) {
                    setState(() => _selectedSuffix = value);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          TextFormField(
            controller: _middleNameController,
            enabled: !_hasNoMiddleName,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
            ],
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('MIDDLE NAME'),
            validator: (value) {
              if (!_hasNoMiddleName &&
                  (value == null || value.trim().isEmpty)) {
                return 'Enter full middle name or check box below';
              }
              return null;
            },
          ),

          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: _hasNoMiddleName,
                  activeColor: AppColors.primaryRed,
                  onChanged: (val) {
                    setState(() {
                      _hasNoMiddleName = val ?? false;

                      if (_hasNoMiddleName) {
                        _middleNameController.clear();
                      }
                    });
                  },
                ),
                Text(
                  'I have no middle name',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),

          TextFormField(
            controller: _lastNameController,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
            ],
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('LAST NAME'),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Last name is required';
              }
              return null;
            },
          ),

          const SizedBox(height: 10),

          TextFormField(
            key: const ValueKey('register-birthday'),
            controller: _birthdayController,
            readOnly: true,
            showCursor: false,
            onTap: _selectBirthday,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('DATE OF BIRTH').copyWith(
              hintText: 'YYYY-MM-DD',
              helperText: 'You enter this once. It cannot be changed later.',
              helperStyle: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                size: 18,
                color: AppColors.primaryRed,
              ),
            ),
            validator: (_) => Birthday.validate(_birthDate),
          ),

          const SizedBox(height: 10),

          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.none,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('EMAIL ADDRESS'),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Email address is required';
              }

              if (!_emailRegex.hasMatch(value.trim())) {
                return 'Enter a valid email address';
              }

              return null;
            },
          ),

          const SizedBox(height: 12),

          Center(
            child: RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade700,
                  height: 1.3,
                ),
                children: [
                  const TextSpan(text: 'By tapping '),
                  const TextSpan(
                    text: 'Continue',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const TextSpan(text: ', you agree with the '),
                  TextSpan(
                    text: 'Terms and Conditions',
                    style: const TextStyle(
                      color: AppColors.primaryRed,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: _termsRecognizer,
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Notice',
                    style: const TextStyle(
                      color: AppColors.primaryRed,
                      fontWeight: FontWeight.bold,
                      decoration: TextDecoration.underline,
                    ),
                    recognizer: _privacyRecognizer,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 40),

          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: _isGoogleLoading ? null : _nextStep,
              style: _primaryButtonStyle(),
              child: const Text(
                'CONTINUE',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),

          const SizedBox(height: 16),

          _buildGoogleSignInButton(),

          const SizedBox(height: 16),

          _buildLoginLink(),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    return Form(
      key: _formKeyStep2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Create Password',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Password must be at least 6 characters long.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 16),

          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('PASSWORD').copyWith(
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.grey.shade600,
                  size: 20,
                ),
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Password is required';
              }
              if (value.length < 6) {
                return 'Password must be at least 6 characters';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _nextStep(),
            style: const TextStyle(fontSize: 13, color: Colors.black87),
            decoration: _inputDecoration('CONFIRM PASSWORD').copyWith(
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.grey.shade600,
                  size: 20,
                ),
                onPressed: () {
                  setState(
                    () => _obscureConfirmPassword = !_obscureConfirmPassword,
                  );
                },
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Please confirm your password';
              }
              if (value != _passwordController.text) {
                return 'Passwords do not match';
              }
              return null;
            },
          ),

          const SizedBox(height: 40),

          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: _nextStep,
              style: _primaryButtonStyle(),
              child: const Text(
                'NEXT STEP',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    final firstName = _firstNameController.text.trim().toUpperCase();
    final middleName = _hasNoMiddleName
        ? ''
        : _middleNameController.text.trim().toUpperCase();
    final lastName = _lastNameController.text.trim().toUpperCase();
    final suffix = _selectedSuffix ?? '';

    final nameParts = [
      firstName,
      if (middleName.isNotEmpty) middleName,
      lastName,
      if (suffix.isNotEmpty) suffix,
    ];

    final fullName = nameParts.join(' ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Confirm Your Details',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 12),

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSummaryRow('FULL NAME', fullName),
              const Divider(height: 20),
              _buildSummaryRow(
                'DATE OF BIRTH',
                _birthDate == null
                    ? ''
                    : '${Birthday.format(_birthDate!)} '
                          '(${Birthday.age(_birthDate!)} years old)',
              ),
              const Divider(height: 20),
              _buildSummaryRow('EMAIL ADDRESS', _emailController.text.trim()),
            ],
          ),
        ),

        const SizedBox(height: 40),

        SizedBox(
          width: double.infinity,
          height: 44,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _onRegisterPressed,
            style: _primaryButtonStyle(),
            child: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Text(
                    'CREATE ACCOUNT',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 2),
        Text(
          value.isEmpty ? 'N/A' : value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildGoogleSignInButton() {
    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        onPressed: _isGoogleLoading ? null : _onGoogleSignInPressed,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: Colors.grey.shade300, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: _isGoogleLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.0,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    AppColors.primaryRed,
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    'assets/images/google_logo.png',
                    height: 18,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.g_mobiledata,
                      size: 24,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'CONTINUE WITH GOOGLE',
                    style: TextStyle(
                      color: Colors.black87,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildLoginLink() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Already have an account?',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: _isSubmitting || _isGoogleLoading
              ? null
              : () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                  );
                },
          child: const Text(
            'LOG IN',
            style: TextStyle(
              color: AppColors.primaryRed,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  ButtonStyle _primaryButtonStyle() {
    return ElevatedButton.styleFrom(
      backgroundColor: AppColors.primaryRed,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 0,
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: Colors.grey.shade600, fontSize: 12),
      floatingLabelStyle: const TextStyle(
        color: AppColors.primaryRed,
        fontWeight: FontWeight.w500,
        fontSize: 12,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.primaryRed, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Colors.red, width: 1.0),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Colors.red, width: 1.2),
      ),
    );
  }
}
