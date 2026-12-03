import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../provider/verification_provider.dart';
import '../screens/selfie_screen.dart';

/// One selfie tip on the guide shown before the camera opens.
typedef SelfieTip = ({IconData icon, String title, String subtitle});

/// Shown before the selfie camera opens (2026-11-29): real selfies taken too
/// close or in dim, backlit rooms were hard for the backend to detect.
const List<SelfieTip> selfieGuidance = [
  (
    icon: Icons.straighten_rounded,
    title: "Hold Your Phone at Arm's Length",
    subtitle: "Hold your phone about an arm's length away from your face.",
  ),
  (
    icon: Icons.crop_free_rounded,
    title: 'Keep Your Whole Head in the Frame',
    subtitle:
        'Your entire head, from the top of your hair to your chin, '
        'should be inside the camera frame.',
  ),
  (
    icon: Icons.lightbulb_outline_rounded,
    title: 'Face a Well-Lit Area',
    subtitle: 'Turn toward a window or a lamp so your face is evenly lit.',
  ),
  (
    icon: Icons.wb_sunny_outlined,
    title: 'Avoid Strong Light Behind You',
    subtitle: 'Do not stand with a bright window or lamp behind you.',
  ),
  (
    icon: Icons.visibility_rounded,
    title: 'Look Toward the Camera',
    subtitle: 'Keep your face visible and look toward the camera.',
  ),
  (
    icon: Icons.face_retouching_off_rounded,
    title: 'Remove Anything Covering Your Face',
    subtitle:
        'Take off sunglasses, masks, hats or anything else that '
        'covers your face.',
  ),
];

/// A natural expression is fine; no particular expression is needed for the
/// photo to match your ID.
const String naturalExpressionNote =
    'A natural facial expression is fine. Just follow the prompts on the '
    'camera screen.';

class FaceVerificationInstructionsScreen extends StatelessWidget {
  const FaceVerificationInstructionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Identity Verification Guide',
          style: TextStyle(
            color: Colors.black87,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: Colors.black87,
                  size: 20,
                ),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20.0,
                    vertical: 8.0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFEBEE),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.face_retouching_natural_rounded,
                              size: 40,
                              color: Color(0xFFC62828),
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Before You Take Your Selfie',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Your selfie is compared with the photo on your ID. '
                            'These tips help the camera see your face clearly.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),

                          for (final (index, tip)
                              in selfieGuidance.indexed) ...[
                            if (index > 0) const SizedBox(height: 8),
                            _InstructionTile(
                              icon: tip.icon,
                              title: tip.title,
                              subtitle: tip.subtitle,
                            ),
                          ],

                          const SizedBox(height: 10),
                          const Text(
                            naturalExpressionNote,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () {
                            final provider = context
                                .read<VerificationProvider>();

                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute(
                                builder: (_) => ChangeNotifierProvider.value(
                                  value: provider,
                                  child: const SelfieScreen(),
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFC62828),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'I Understand, Start Identity Verification',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InstructionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _InstructionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: const Color(0xFFC62828), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Colors.black54,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
