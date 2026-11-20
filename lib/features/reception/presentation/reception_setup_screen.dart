import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:is_dental/core/constants/views.dart';

import 'reception_panel.dart';

/// Side menu → Reception (moved out of Settings). Owner only, on plans with
/// patient call — the router and the menu both check that.
///
/// The waiting-room TV itself (ReceptionScreen) runs with no login on its
/// own computer, so its setup lives here, on a normal signed-in screen.
class ReceptionSetupScreen extends ConsumerWidget {
  const ReceptionSetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = context.dent;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reception screen',
            style: Theme.of(context).textTheme.displayLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'The waiting-room TV: patients called by name, and your best results in between.',
            style: TextStyle(color: d.text3, fontSize: 10.sp),
          ),
          SizedBox(height: 2.2.h),
          LayoutBuilder(
            builder: (context, c) {
              final steps = [
                _Step(
                  d,
                  Icons.tune_rounded,
                  '1 · Choose',
                  'Doctors, room numbers and Showcase results to show.',
                ),
                _Step(
                  d,
                  Icons.tv_rounded,
                  '2 · Start it',
                  'On the TV computer: "Make this computer the reception screen".',
                ),
                _Step(
                  d,
                  Icons.campaign_rounded,
                  '3 · Call',
                  'Call patients with Next / Previous — or let it call automatically.',
                ),
              ];
              if (c.maxWidth < 760) {
                return Column(
                  children: [
                    for (final s in steps) ...[s, const SizedBox(height: 10)],
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < steps.length; i++) ...[
                    if (i > 0) const SizedBox(width: 14),
                    Expanded(child: steps[i]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: const ReceptionPanel(),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.d, this.icon, this.title, this.body);
  final DentColors d;
  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: d.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: d.line),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: d.ice.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 20, color: d.ice),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: d.text1,
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                body,
                style: TextStyle(color: d.text3, fontSize: 9.sp),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
