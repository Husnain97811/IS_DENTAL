import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../constants/views.dart';

/// Who is signed in — right end of the top bar. Click → Sign out.
/// Fixed pixel sizes like everything else in the bar.
class AccountChip extends ConsumerWidget {
  const AccountChip({super.key, this.compact = false});
  final bool compact; // narrow bar → initials only

  static String _role(AppRole r) => switch (r) {
    AppRole.owner => 'Owner',
    AppRole.admin => 'Admin',
    AppRole.clinician => 'Clinician',
    AppRole.receptionist => 'Receptionist',
  };

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authControllerProvider.notifier);
    final ok = await showDentDialog(
      context,
      kind: DentDialogKind.warning,
      title: 'Sign out?',
      message:
          'You will be returned to the login screen. Local data stays safe.',
      confirmLabel: 'Sign out',
      cancelLabel: 'Cancel',
    );
    if (ok == true) auth.logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(authControllerProvider);
    if (s == null) return const SizedBox.shrink();
    final d = context.dent;
    return PopupMenuButton<String>(
      tooltip: compact ? '${s.fullName} · ${_role(s.role)}' : 'Account',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (v) {
        if (v == 'out') _signOut(context, ref);
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'out',
          child: Row(
            children: [
              Icon(Icons.logout_rounded, size: 18, color: d.alert),
              const SizedBox(width: 10),
              Text('Sign out', style: TextStyle(color: d.alert, fontSize: 14)),
            ],
          ),
        ),
      ],
      child: Container(
        height: 44,
        padding: EdgeInsets.fromLTRB(6, 6, compact ? 6 : 14, 6),
        decoration: BoxDecoration(
          color: d.surface,
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: d.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: d.ice.withValues(alpha: .14),
                shape: BoxShape.circle,
              ),
              child: Text(
                s.initials,
                style: TextStyle(
                  color: d.ice,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 9),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      s.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: d.text1,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                  Text(
                    '${_role(s.role)}  ▾',
                    style: TextStyle(
                      color: d.text3,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
