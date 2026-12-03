import 'dart:io';

import 'package:flutter/material.dart';

/// Guidance shown on the front-of-ID capture screen, before and while the
/// camera is open. The backend refuses an ID photo without a usable face
/// (`no_face_in_id`, an unsuccessful ID attempt), so tell the user up front.
const String kIdFaceGuidance =
    'Your face must be visible on the ID photo: uncovered, sharp and well '
    'lit. Keep the whole ID in the frame.';

/// Shown when the on-device check finds no face on the captured ID photo.
const String kIdNoFaceWarning =
    "We can't see a face on this photo. Please retake it so your face is "
    'visible.';

class IdFaceGuidance extends StatelessWidget {
  const IdFaceGuidance({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('id-face-guidance'),
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      child: const Row(
        children: [
          Icon(Icons.face_retouching_natural, color: Colors.white, size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              kIdFaceGuidance,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Result of the on-device face check on a captured ID photo.
enum IdPhotoFaceResult { faceFound, noFace, unknown }

/// On-device convenience check with the app's ML Kit face detector. A
/// detector error is [IdPhotoFaceResult.unknown], never a refusal. This never
/// replaces the backend check: every photo is still checked there.
Future<IdPhotoFaceResult> checkIdPhotoFace(
  Future<bool> Function(File) detectFace,
  File photo,
) async {
  try {
    return await detectFace(photo)
        ? IdPhotoFaceResult.faceFound
        : IdPhotoFaceResult.noFace;
  } catch (e) {
    debugPrint('On-device ID face check failed: $e');
    return IdPhotoFaceResult.unknown;
  }
}

/// Whether to go on with this photo. Only [IdPhotoFaceResult.noFace] asks:
/// a warning with "Retake Photo". The device detector can miss a small or
/// printed face, so when [allowUseAnyway] (the previous photo was flagged
/// too) the dialog also offers "Use This Photo" and the backend decides.
Future<bool> confirmIdPhotoFace(
  BuildContext context,
  IdPhotoFaceResult result, {
  bool allowUseAnyway = false,
}) async {
  if (result != IdPhotoFaceResult.noFace) return true;
  final useAnyway = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: const Text('No Face Found'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(kIdNoFaceWarning),
          if (allowUseAnyway) ...[
            const SizedBox(height: 12),
            const Text(
              'If your face is clearly visible on the ID, you can use this '
              'photo; it will still be checked.',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ],
      ),
      actions: [
        if (allowUseAnyway)
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Use This Photo'),
          ),
        ElevatedButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Retake Photo'),
        ),
      ],
    ),
  );
  return useAnyway ?? false;
}
