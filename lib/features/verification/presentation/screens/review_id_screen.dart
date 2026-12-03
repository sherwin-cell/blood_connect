import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/id_submission_failure.dart';
import '../../domain/entities/request_id_verification_data.dart';
import '../../domain/services/id_profile_matcher.dart';
import '../provider/request_id_verification_provider.dart';

class ReviewIdScreen extends StatefulWidget {
  const ReviewIdScreen({super.key});

  @override
  State<ReviewIdScreen> createState() => _ReviewIdScreenState();
}

class _ReviewIdScreenState extends State<ReviewIdScreen> {
  final _formKey = GlobalKey<FormState>();

  Future<void> _confirm(BuildContext context) async {
    final provider = context.read<RequestIdVerificationProvider>();

    // Prevent submission if the captured ID is incomplete.
    if (!provider.data.isComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'ID capture is incomplete. Please recapture a valid ID.',
          ),
        ),
      );
      return;
    }

    // Submit the ID first.
    final bool success = await provider.confirmAndSubmit();

    debugPrint('========== CONFIRM RESULT ==========');
    debugPrint('success = $success');
    debugPrint('mounted = ${context.mounted}');
    debugPrint('====================================');

    if (!context.mounted) return;

    // If submission failed, stay on the review screen. The reason and the
    // next step are shown on the screen (see build).
    if (!success) {
      debugPrint('SUBMISSION FAILED: ${provider.submissionFailure?.name}');
      return;
    }

    debugPrint('SUBMISSION SUCCESSFUL');
    debugPrint('RETURNING RESULT TO CaptureBackIdScreen');

    // Return the completed verification data to the previous screen.
    Navigator.of(context).pop<RequestIdVerificationData>(provider.data);

    debugPrint('REVIEW SCREEN POPPED WITH RESULT');
  }

  /// The next step offered with a failed submission.
  void _onFailureAction(BuildContext context, IdSubmissionAction action) {
    switch (action) {
      case IdSubmissionAction.tryAgain:
        _confirm(context);
      case IdSubmissionAction.retakePhotos:
        // Back to the camera to take the ID photos again.
        Navigator.of(context).pop();
      case IdSubmissionAction.goBack:
        // Out of the ID flow (e.g. to fix the profile or sign in again).
        Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<RequestIdVerificationProvider>();
    final data = provider.data;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Review ID',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primaryRed,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (provider.idCheck?.isMismatch == true) ...[
                const _MismatchNotice(),
                const SizedBox(height: 16),
              ] else if (provider.submissionFailure != null) ...[
                _FailureNotice(
                  failure: provider.submissionFailure!,
                  busy: provider.isLoading,
                  onAction: () => _onFailureAction(
                    context,
                    provider.submissionFailure!.action,
                  ),
                ),
                const SizedBox(height: 16),
              ],

              Text(
                data.idType ?? 'Government ID',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              if (data.frontIdImage != null)
                _imagePreview('Front of ID', data.frontIdImage!),

              if (data.backIdImage != null) ...[
                const SizedBox(height: 12),
                _imagePreview('Back of ID', data.backIdImage!),
              ],

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: provider.isLoading
                      ? null
                      : () => _confirm(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                  ),
                  child: provider.isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Confirm ID',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imagePreview(String label, String path) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),

        const SizedBox(height: 6),

        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            File(path),
            height: 140,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: 140,
                width: double.infinity,
                alignment: Alignment.center,
                color: Colors.grey.shade200,
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.broken_image_outlined,
                      size: 32,
                      color: Colors.grey,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Unable to display image',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Why the submission did not go through, and what to do next. Replaces the
/// old generic "Failed to submit ID" message.
class _FailureNotice extends StatelessWidget {
  const _FailureNotice({
    required this.failure,
    required this.busy,
    required this.onAction,
  });

  final IdSubmissionFailure failure;
  final bool busy;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final icon = switch (failure.action) {
      IdSubmissionAction.tryAgain =>
        failure == IdSubmissionFailure.noConnection
            ? Icons.wifi_off_rounded
            : Icons.refresh_rounded,
      IdSubmissionAction.retakePhotos => Icons.photo_camera_outlined,
      IdSubmissionAction.goBack => Icons.info_outline,
    };
    return Container(
      key: const ValueKey('review-id-failure'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: AppColors.primaryRed),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      failure.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryRed,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      failure.message,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              key: const ValueKey('review-id-failure-action'),
              onPressed: busy ? null : onAction,
              child: Text(failure.actionLabel),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the ID's name or number does not match the
/// user's profile. The ID was not uploaded or submitted.
class _MismatchNotice extends StatelessWidget {
  const _MismatchNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('review-id-mismatch'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: AppColors.primaryRed),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  IdProfileMatcher.mismatchMessage,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryRed,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Go back and capture your own ID. '
                  'If your profile name is wrong, correct it in Edit Profile.',
                  style: TextStyle(fontSize: 12, color: Colors.black87),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
