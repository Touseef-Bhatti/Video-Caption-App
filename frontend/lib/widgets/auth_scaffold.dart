import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/public/public_site_widgets.dart';

/// Shared responsive shell for sign in, registration, and password recovery.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7FB),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
              child: Row(
                children: [
                  const SiteBrand(compact: true),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => context.go('/'),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Back to site'),
                    style:
                        TextButton.styleFrom(foregroundColor: SiteColors.ink),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1040 : 480),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Expanded(child: _AuthWelcomePanel()),
                              const SizedBox(width: 24),
                              Expanded(
                                child: _AuthFormPanel(
                                  title: title,
                                  subtitle: subtitle,
                                  child: child,
                                ),
                              ),
                            ],
                          )
                        : _AuthFormPanel(
                            title: title,
                            subtitle: subtitle,
                            child: child,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthWelcomePanel extends StatelessWidget {
  const _AuthWelcomePanel();

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 560),
        padding: const EdgeInsets.all(42),
        decoration: BoxDecoration(
          color: const Color(0xFF241443),
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF321867), Color(0xFF1C1233)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.closed_caption_rounded,
                  color: Colors.white, size: 28),
            ),
            const Spacer(),
            const Text(
              'Make every\nword count.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 46,
                height: 1.08,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.8,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Create clear, polished captions and get back to making videos people love.',
              style: TextStyle(
                color: Colors.white.withOpacity(.76),
                fontSize: 16,
                height: 1.65,
              ),
            ),
            const SizedBox(height: 30),
            const _WelcomeBenefit('Edit every line and timing'),
            const SizedBox(height: 14),
            const _WelcomeBenefit('Style captions to fit your content'),
            const SizedBox(height: 14),
            const _WelcomeBenefit('Export a video ready to share'),
            const Spacer(),
            Text(
              'Your projects are private to your account.',
              style:
                  TextStyle(color: Colors.white.withOpacity(.62), fontSize: 12),
            ),
          ],
        ),
      );
}

class _WelcomeBenefit extends StatelessWidget {
  const _WelcomeBenefit(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          const Icon(Icons.check_circle_rounded,
              color: Color(0xFFC7A8FF), size: 19),
          const SizedBox(width: 11),
          Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 14)),
        ],
      );
}

class _AuthFormPanel extends StatelessWidget {
  const _AuthFormPanel({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0xFFE8E5F0)),
          boxShadow: [
            BoxShadow(
              color: SiteColors.ink.withOpacity(.055),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title,
                style: const TextStyle(
                    color: SiteColors.ink,
                    fontSize: 30,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8)),
            const SizedBox(height: 9),
            Text(subtitle,
                style: const TextStyle(
                    color: SiteColors.muted, fontSize: 14, height: 1.55)),
            const SizedBox(height: 28),
            child,
          ],
        ),
      );
}
