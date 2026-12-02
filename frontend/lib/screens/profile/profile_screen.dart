import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/project_provider.dart';
import '../../widgets/confirm_dialog.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(authProvider).userEmail ?? 'Signed in';
    final usage = ref.watch(usageProvider);
    final compact = MediaQuery.sizeOf(context).width < 650;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7FB),
      appBar: AppBar(
        title: const Text('Your profile'),
        backgroundColor: const Color(0xFFF8F7FB),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                compact ? 18 : 32, 16, compact ? 18 : 32, 40),
            children: [
              Container(
                padding: EdgeInsets.all(compact ? 22 : 30),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFFE8E5F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4EDFF),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(Icons.person_rounded,
                          color: AppColors.accent, size: 34),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Account details',
                              style: TextStyle(
                                  color: Color(0xFF17172D),
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 5),
                          Text(email,
                              style: const TextStyle(
                                  color: Color(0xFF686982), fontSize: 14)),
                          const SizedBox(height: 11),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4EDFF),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: const Text('FREE PLAN',
                                style: TextStyle(
                                    color: AppColors.accent,
                                    fontSize: 10,
                                    letterSpacing: .8,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text('Usage overview',
                  style: TextStyle(
                      color: Color(0xFF17172D),
                      fontSize: 19,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              usage.when(
                data: (u) => LayoutBuilder(
                  builder: (context, constraints) {
                    final width = compact
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 24) / 3;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _UsageCard(
                            width: width,
                            label: 'This month',
                            value:
                                '${(u.monthSeconds / 60).toStringAsFixed(1)} min',
                            icon: Icons.calendar_month_rounded),
                        _UsageCard(
                            width: width,
                            label: 'All time',
                            value:
                                '${(u.totalSeconds / 60).toStringAsFixed(1)} min',
                            icon: Icons.timelapse_rounded),
                        _UsageCard(
                            width: width,
                            label: 'Videos processed',
                            value: '${u.videos}',
                            icon: Icons.movie_creation_outlined),
                      ],
                    );
                  },
                ),
                loading: () => const LinearProgressIndicator(),
                error: (_, __) => Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE8E5F0)),
                  ),
                  child: const Text(
                      'Usage information is unavailable right now.',
                      style: TextStyle(color: Color(0xFF686982))),
                ),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4EDFF),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, color: AppColors.accent),
                    SizedBox(width: 13),
                    Expanded(
                      child: Text(
                        'Your videos and projects are private to your account.',
                        style:
                            TextStyle(color: Color(0xFF33264A), height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Log out?',
                    message:
                        'You will need to sign in again to see your projects.',
                    confirmLabel: 'Log out',
                  );
                  if (ok) await ref.read(authProvider.notifier).logout();
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Log out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF5C3342),
                  side: const BorderSide(color: Color(0xFFE5D8DF)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  alignment: Alignment.center,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
  });

  final double width;
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0xFFE8E5F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.accent, size: 21),
            const SizedBox(height: 15),
            Text(value,
                style: const TextStyle(
                    color: Color(0xFF17172D),
                    fontSize: 21,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(color: Color(0xFF686982), fontSize: 12)),
          ],
        ),
      );
}
