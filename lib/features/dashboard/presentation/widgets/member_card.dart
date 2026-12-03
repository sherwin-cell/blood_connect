import 'package:flutter/material.dart';
import '../../../profile/domain/user_profile_model.dart';
import '../../../verification/domain/entities/account_verification_stage.dart';
import '../../../verification/presentation/widgets/verification_stage_builder.dart';

class MemberCard extends StatelessWidget {
  final UserProfile? profile;

  const MemberCard({super.key, required this.profile});

  @override
  Widget build(BuildContext context) {
    final name = profile?.fullName ?? 'Ana Santos';
    // Assigned by the backend after registration (BC-YYYY-000001).
    final String memberId = (profile?.hasMemberId ?? false)
        ? profile!.memberId!
        : 'Pending';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFE53935),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hello,',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    // Not Verified / Face Not Verified / Verified.
                    VerificationStageBuilder(
                      profile: profile,
                      builder: (context, stage) {
                        final verified =
                            stage == AccountVerificationStage.verified;
                        return Row(
                          children: [
                            Icon(
                              verified
                                  ? Icons.check_circle
                                  : Icons.error_outline,
                              color: verified
                                  ? Colors.lightGreenAccent
                                  : Colors.orangeAccent,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              stage.label,
                              style: TextStyle(
                                color: verified ? Colors.white : Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              Container(
                height: 50,
                width: 1,
                color: Colors.white24,
                margin: const EdgeInsets.symmetric(horizontal: 12),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MEMBER ID',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    memberId,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.greenAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Available',
                    style: TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
