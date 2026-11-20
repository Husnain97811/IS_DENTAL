import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';
import 'package:is_dental/core/constants/views.dart';

import 'social_panel.dart';

/// Social media — its own screen in the side menu (moved out of Settings).
/// Connect the clinic's Facebook Page / Instagram, send a test post, and run
/// posting plans of Showcase cases. Shown only when the licence has the
/// "Social media posting" add-on; the router also guards the route.
class SocialScreen extends ConsumerWidget {
  const SocialScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = context.dent;
    final ent = ref.watch(entitlementsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Text('Social media', style: Theme.of(context).textTheme.displayLarge),
          // const SizedBox(height: 4),
          // Text(
          //   'Post Showcase results to your Facebook Page and Instagram — on a plan, even when this computer is off.',
          //   style: TextStyle(color: d.text3, fontSize: 10.sp),
          // ),
          // SizedBox(height: 2.2.h),
          if (!ent.socialPosting)
            DentPanel(
              title: 'Not on your plan',
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Social media posting is an add-on. Contact Inover Studio to add it to your licence.',
                  style: TextStyle(color: d.text3, fontSize: 10.sp),
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: const SocialPanel(),
              ),
            ),
        ],
      ),
    );
  }
}
