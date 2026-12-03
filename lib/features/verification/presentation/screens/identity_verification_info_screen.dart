import 'package:flutter/material.dart';

import '../identity_verification_flow.dart';

const _red = Color(0xFFC62828);
const _redSoft = Color(0xFFFDECEC);
const _redLine = Color(0xFFF3C4C4);
const _ink = Color(0xFF1A1A1A);
const _muted = Color(0xFF6B6B6B);

class IdentityVerificationInfoScreen extends StatelessWidget {
  const IdentityVerificationInfoScreen({super.key});

  static const _steps = [
    _Step(
      Icons.badge_outlined,
      'Select a Valid ID',
      'Choose a government-issued ID from the list '
          "(e.g., National ID, Driver's License, UMID, PRC ID).",
    ),
    _Step(
      Icons.file_upload_outlined,
      'Upload Your ID',
      'Upload a clear photo of the front and back of your ID. '
          'Skipped if your ID is already on file.',
    ),
    _Step(
      Icons.center_focus_strong_outlined,
      'Complete Face Verification',
      'Take a real-time selfie and follow the on-screen instructions '
          '(e.g., look left, right, and smile).',
    ),
    _Step(
      Icons.verified_outlined,
      'Get Verified',
      'We will match your selfie with your ID. You have 3 attempts; '
          'after 3 failed attempts, verification is locked for 24 hours.',
    ),
  ];

  static const _tips = [
    (Icons.wb_sunny_outlined, 'Be in a well-lit environment.'),
    (Icons.badge_outlined, 'Use your own and valid government-issued ID.'),
    (Icons.wifi_rounded, 'Ensure a stable internet connection.'),
  ];

  Future<void> _continue(BuildContext context) async {
    final navigator = Navigator.of(context);
    final thisRoute = ModalRoute.of(context);
    // ID first, then selfie.
    await IdentityVerificationFlow.start(context);
    // Remove only this intro screen, wherever it now sits.
    // start() can return while the selfie camera is open
    // (the guide replaces itself with it), so popping the
    // top route here would close the camera.
    if (navigator.mounted && thisRoute != null && thisRoute.isActive) {
      navigator.removeRoute(thisRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Identity Verification',
          style: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        leading: Navigator.of(context).canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: _ink, size: 24),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                children: [
                  const _Hero(),
                  const SizedBox(height: 26),
                  const _SectionHeader('VERIFICATION STEPS'),
                  const SizedBox(height: 18),
                  for (var i = 0; i < _steps.length; i++)
                    _StepTile(
                      number: i + 1,
                      step: _steps[i],
                      isLast: i == _steps.length - 1,
                    ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6F6F7),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'BEFORE YOU START',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final (icon, text) in _tips)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Icon(icon, size: 22, color: _red),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    text,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      color: _ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: () => _continue(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _red,
                        foregroundColor: Colors.white,
                        elevation: 3,
                        shadowColor: _red.withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Continue',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 10),
                          Icon(Icons.arrow_forward_rounded, size: 22),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.info_outline, size: 15, color: _muted),
                      SizedBox(width: 6),
                      // Flexible so large system text wraps instead of overflowing.
                      Flexible(
                        child: Text(
                          'This process takes about 1 minute to complete.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: _muted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFCE4E4), Color(0xFFFFF5F5)],
          ),
        ),
        child: Stack(
          children: [
            // Soft blood-drop watermark in the top-right corner.
            Positioned(
              right: -6,
              top: 10,
              child: Icon(
                Icons.water_drop,
                size: 110,
                color: _red.withValues(alpha: 0.06),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
              child: Column(
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: _red,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: _red.withValues(alpha: 0.3),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.verified_user_outlined,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Verify Your Identity',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'For security and safety, please verify your identity by '
                    'uploading a valid ID and completing a face verification.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: _muted, height: 1.45),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.label, {this.wrapText = false});

  final IconData icon;
  final String label;

  /// Only for a chip given a bounded width (e.g. inside Expanded):
  /// a Flexible label under unbounded width throws at layout time.
  final bool wrapText;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _ink,
        height: 1.25,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: _red.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: _red),
          const SizedBox(width: 8),
          if (wrapText) Flexible(child: text) else text,
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: _ink,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(child: Container(height: 1.5, color: _red)),
      ],
    );
  }
}

class _Step {
  const _Step(this.icon, this.title, this.subtitle);

  final IconData icon;
  final String title;
  final String subtitle;
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.step,
    required this.isLast,
  });

  final int number;
  final _Step step;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 60,
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: _redSoft,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(step.icon, color: _red, size: 26),
                    ),
                    Positioned(
                      right: -6,
                      top: -6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: _red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$number',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: _redLine,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    step.subtitle,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _muted,
                      height: 1.4,
                    ),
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
