import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:is_dental/features/drive/presentation/drive_panel.dart';
import 'package:is_dental/features/phones/presentation/phones_panel.dart';
import 'package:is_dental/features/settings/presentaion/widgets/xray_transfer_panel.dart';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:sizer/sizer.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import '../../../core/constants/views.dart';
import '../../../licensing/presentation/license_providers.dart';
import 'widgets/staff_editor.dart';
import 'package:printing/printing.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _S();
}

class _S extends ConsumerState<SettingsScreen> {
  final _name = TextEditingController(),
      _branch = TextEditingController(),
      _currency = TextEditingController();
  bool _loaded = false;

  /// Space between panels in a column.
  static const _gap = 18.0;

  /// The open section — kept while the app is open, so coming back to
  /// Settings lands where you left it.
  static String _lastSection = 'clinic';
  String _section = _lastSection;

  void _open(String key) => setState(() {
    _section = key;
    _lastSection = key;
  });

  @override
  void dispose() {
    _name.dispose();
    _branch.dispose();
    _currency.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Never seed on a joined or restored install — the owner's real
      // matrix is in the cloud and defaults would overwrite it.
      if (!await ref.read(appDatabaseProvider).seedAllowed()) return;
      await ref.read(permissionRepositoryProvider).seedIfEmpty();
    });
  }

  /// Panels with the same gap between each — and no gap for a panel that
  /// isn't shown, because the conditions are decided here, not inside it.
  Widget _stack(List<Widget> panels) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < panels.length; i++) ...[
        if (i > 0) const SizedBox(height: _gap),
        panels[i],
      ],
    ],
  );

  Widget _myProfileCard(DentColors d, AuthSession? session) {
    final branches = ref.watch(branchesStreamProvider).value ?? [];
    final branchName = session?.branchId == null
        ? 'All branches'
        : (branches
                  .where((b) => b.uuid == session?.branchId)
                  .map((b) => b.name)
                  .firstOrNull ??
              '—');
    String roleLabel(AppRole r) => switch (r) {
      AppRole.owner => 'Owner',
      AppRole.admin => 'Admin',
      AppRole.clinician => 'Clinician',
      AppRole.receptionist => 'Receptionist',
    };
    final roleName = session == null ? '' : roleLabel(session.role);
    Widget infoRow(String label, String value) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: d.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: d.text3,
                fontSize: 10.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: d.text1,
              fontSize: 10.sp,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );

    return _Card(
      icon: Icons.person_rounded,
      title: 'My profile',
      subtitle: 'Your login on this clinic',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d.ice.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    session?.initials ?? '?',
                    style: TextStyle(
                      color: d.ice,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.sp,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session?.fullName ?? '—',
                      style: TextStyle(
                        color: d.text1,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '@${session?.username ?? ''}',
                      style: TextStyle(color: d.text3, fontSize: 9.sp),
                    ),
                  ],
                ),
              ],
            ),
          ),
          infoRow('Role', roleName),
          infoRow('Branch', branchName),
        ],
      ),
    );
  }

  Future<void> _confirmRestore(DentColors d) async {
    // First warning
    final ok1 = await showDentDialog(
      context,
      kind: DentDialogKind.error,
      title: 'Restore from Cloud?',
      message:
          'This will DELETE all data on this device and replace it with the '
          'last version saved to the cloud.\n\n'
          'Any changes made on this device that were NOT synced will be '
          'permanently lost. This cannot be undone.',
      confirmLabel: 'Continue',
      cancelLabel: 'Cancel',
    );
    if (ok1 != true || !mounted) return;

    // Second confirmation
    final ok2 = await showDentDialog(
      context,
      kind: DentDialogKind.error,
      title: 'Are you absolutely sure?',
      message:
          'Local data will be wiped and re-downloaded from the cloud. '
          'Make sure the cloud has the data you want before continuing.',
      confirmLabel: 'Yes, restore from cloud',
      cancelLabel: 'Cancel',
    );
    if (ok2 != true || !mounted) return;

    // Capture a stable reference to the root navigator BEFORE the async work,
    // and a dedicated dialog context we can pop safely.
    final rootNavigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);

    // Show a blocking progress dialog using the ROOT navigator.
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => Center(
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: d.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'Restoring from cloud…',
                style: TextStyle(color: d.text1, fontSize: 10.sp),
              ),
              const SizedBox(height: 4),
              Text(
                'Do not close the app',
                style: TextStyle(color: d.text4, fontSize: 9.sp),
              ),
            ],
          ),
        ),
      ),
    );

    String result;
    var dialogClosed = false;
    try {
      await ref.read(cloudServiceProvider).ensureSignedIn();
      final clinicId = await ref.read(appDatabaseProvider).currentClinicId();
      if (clinicId == null || clinicId.isEmpty) {
        result = 'No clinic linked — cannot restore.';
      } else {
        await ref.read(syncEngineProvider).restoreFromCloud(clinicId);
        await ref.read(appDatabaseProvider).recordSyncNow();
        result = 'Restore complete. Local data now matches the cloud.';
      }
    } catch (e) {
      result = 'Restore failed: $e';
    }

    // Close the progress dialog via the ROOT navigator we captured earlier.
    // canPop() guards against the "last page" crash.
    if (rootNavigator.canPop()) {
      rootNavigator.pop();
      dialogClosed = true;
    }

    // Refresh providers so the UI shows restored data.
    ref.invalidate(patientsStreamProvider);
    ref.invalidate(invoicesStreamProvider);
    ref.invalidate(inventoryStreamProvider);
    ref.invalidate(treatmentsStreamProvider);
    ref.invalidate(branchesStreamProvider);

    // Show the result. Use messenger (survives context changes) instead of a dialog.
    messenger.showSnackBar(
      SnackBar(content: Text(result), duration: const Duration(seconds: 4)),
    );
    // avoid "unused" lint
    if (!dialogClosed) debugPrint('Restore progress dialog was already gone.');
  }

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    ref.watch(clinicProfileProvider).whenData((p) {
      if (!_loaded && p != null) {
        _name.text = p.name;
        _branch.text = p.branch;
        _currency.text = p.currency;
        _loaded = true;
      }
    });

    // Everything that decides which panels show — watched here, never
    // inside the LayoutBuilder below.
    final session = ref.watch(authControllerProvider);
    final ent = ref.watch(entitlementsProvider);
    final role = session?.role;
    final isOwner = role == AppRole.owner;
    final canManageStaff = isOwner || role == AppRole.admin;
    final canBackup = ref.watch(canProvider(Perm.manageBackup));
    final canExportXrays = ref.watch(canProvider(Perm.exportXrays));

    // The sections, in order. A section the signed-in person has nothing
    // in is not shown at all. Panels are only BUILT for the open section.
    final sections = <_Section>[
      _Section(
        key: 'clinic',
        label: 'Clinic',
        icon: Icons.local_hospital_rounded,
        blurb:
            'Your clinic\'s details and the QR patients scan to link the app',
        show: true,
        left: () => [
          if (!isOwner) _myProfileCard(d, session),
          _profilePanel(d),
        ],
        right: () => [if (ent.clinicQr) _patientAppPanel(d)],
      ),
      _Section(
        key: 'licence',
        label: 'Licence & plan',
        icon: Icons.workspace_premium_rounded,
        blurb: 'Your DentOS plan, add-ons and renewal',
        show: isOwner,
        left: () => [const LicencePanel()],
      ),
      _Section(
        key: 'staff',
        label: 'Staff & roles',
        icon: Icons.groups_rounded,
        blurb: 'Who can sign in, and what each role is allowed to do',
        show: canManageStaff,
        left: () => [_staffPanel(d)],
        full: () => [if (isOwner) const PermissionsPanel()],
      ),
      _Section(
        key: 'branches',
        label: 'Branches & hours',
        icon: Icons.store_mall_directory_rounded,
        blurb: 'Your locations and when each one is open',
        show: true,
        left: () => [
          if (isOwner) _branchesPanel(d),
          if (!isOwner) _hoursPanel(d),
        ],
        right: () => [if (isOwner) _hoursPanel(d)],
      ),
      _Section(
        key: 'devices',
        label: 'Devices & phones',
        icon: Icons.devices_rounded,
        blurb: 'Computers using this clinic, and phones connected to it',
        show: isOwner,
        left: () => [const DevicesPanel()],
        right: () => [if (ent.pairPhone) const PhonesPanel()],
      ),
      _Section(
        key: 'data',
        label: 'Data & backup',
        icon: Icons.cloud_done_rounded,
        blurb: 'Cloud sync, export, restore, Google Drive and X-ray transfer',
        show: ent.cloud || (ent.sync && canBackup) || isOwner || canExportXrays,
        left: () => [if (ent.cloud) _dataPanel(d)],
        right: () => [
          if (ent.sync && canBackup) const DrivePanel(),
          if (isOwner || canExportXrays) const XrayTransferPanel(),
        ],
      ),
      _Section(
        key: 'look',
        label: 'Appearance',
        icon: Icons.palette_rounded,
        blurb: 'Theme and auto-logout on this computer',
        show: true,
        left: () => [_appearancePanel(d, isDark)],
      ),
    ].where((s) => s.show).toList();

    final current = sections.firstWhere(
      (s) => s.key == _section,
      orElse: () => sections.first,
    );
    // built here (not in the LayoutBuilder) — only the open section's panels
    final left = current.left();
    final right = current.right();
    final full = current.full();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // _header(d, session),
              // const SizedBox(height: 20),
              _SectionTabs(
                sections: sections,
                current: current.key,
                onSelect: _open,
              ),
              const SizedBox(height: 20),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, .015),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                layoutBuilder: (cur, prev) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...prev, if (cur != null) cur],
                ),
                child: KeyedSubtree(
                  key: ValueKey(current.key),
                  child: _columns(left, right, full),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Title, a one-line description, and who is signed in.
  Widget _header(DentColors d, AuthSession? session) {
    String roleLabel(AppRole r) => switch (r) {
      AppRole.owner => 'Owner',
      AppRole.admin => 'Admin',
      AppRole.clinician => 'Clinician',
      AppRole.receptionist => 'Receptionist',
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Expanded(
        //   child: Column(
        //     crossAxisAlignment: CrossAxisAlignment.start,
        //     children: [
        //       // Text('Settings', style: Theme.of(context).textTheme.displayLarge),
        //       // const SizedBox(height: 4),
        //       // Text(
        //       //   'Clinic profile, plan, staff, devices and data.',
        //       //   style: TextStyle(color: d.text3, fontSize: 10.sp),
        //       // ),
        //   ),
        // ),
        if (session != null)
          PopupMenuButton<String>(
            tooltip: 'Account',
            position: PopupMenuPosition.under,
            offset: const Offset(0, 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (v) {
              if (v == 'out') _signOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'out',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: d.alert),
                    const SizedBox(width: 10),
                    Text(
                      'Sign out',
                      style: TextStyle(color: d.alert, fontSize: 10.sp),
                    ),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              decoration: BoxDecoration(
                color: d.surface,
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: d.line),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: d.ice.withValues(alpha: .14),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      session.initials,
                      style: TextStyle(
                        color: d.ice,
                        fontWeight: FontWeight.w700,
                        fontSize: 9.5.sp,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.fullName,
                        style: TextStyle(
                          color: d.text1,
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${roleLabel(session.role)}  ▾',
                        style: TextStyle(color: d.text3, fontSize: 8.5.sp),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// One centred column: no short card beside a tall one, no gaps. The
  /// full-width items (the permissions grid) come last.
  Widget _columns(List<Widget> left, List<Widget> right, List<Widget> full) =>
      _stack([...left, ...right, ...full]);

  Widget _hoursPanel(DentColors d) {
    final session = ref.watch(authControllerProvider);
    final role = session?.role;
    final isOwner = role == AppRole.owner;
    final branches =
        ref.watch(branchesStreamProvider).value ?? const <Branch>[];

    // Which branches this user may SEE:
    //  owner → all; others → only their own branch.
    final visible = isOwner
        ? branches
        : branches.where((b) => b.uuid == session?.branchId).toList();

    if (visible.isEmpty) {
      return _Card(
        icon: Icons.schedule_rounded,
        title: 'Clinic hours',
        subtitle: 'Working hours & days per branch',
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            'No branch assigned.',
            style: TextStyle(color: d.text4, fontSize: 9.5.sp),
          ),
        ),
      );
    }

    String hhmm(int mins) =>
        '${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return _Card(
      icon: Icons.schedule_rounded,
      title: 'Clinic hours',
      subtitle: 'Working hours & days per branch',
      child: Column(
        children: [
          for (final b in visible)
            Builder(
              builder: (_) {
                // Editable if owner, or admin of THIS branch.
                final canEdit =
                    isOwner ||
                    (role == AppRole.admin && session?.branchId == b.uuid);
                final closed = b.closedDays
                    .split(',')
                    .where((s) => s.trim().isNotEmpty)
                    .map((s) => int.tryParse(s.trim()))
                    .whereType<int>()
                    .toSet();
                final openDaysLabel = [
                  for (var i = 1; i <= 7; i++)
                    if (!closed.contains(i)) dayNames[i - 1],
                ].join(' ');
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: d.line)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 18, color: d.ice),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              b.name,
                              style: TextStyle(
                                color: d.text1,
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${hhmm(b.openMinutes)}–${hhmm(b.closeMinutes)} · ${b.slotMinutes}min · ${openDaysLabel.isEmpty ? "no open days" : openDaysLabel}',
                              style: TextStyle(
                                color: d.text3,
                                fontSize: 9.5.sp,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canEdit)
                        IconButton(
                          tooltip: 'Edit hours',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: d.text3,
                          ),
                          onPressed: () => _showHoursEditor(d, b),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Future<void> _showHoursEditor(DentColors d, Branch b) async {
    int open = b.openMinutes, close = b.closeMinutes, slot = b.slotMinutes;
    final closed = b.closedDays
        .split(',')
        .where((s) => s.trim().isNotEmpty)
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .toSet();
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> pick(bool isOpen) async {
            final init = isOpen ? open : close;
            final t = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay(hour: init ~/ 60, minute: init % 60),
            );
            if (t != null) {
              setLocal(() {
                if (isOpen) {
                  open = t.hour * 60 + t.minute;
                } else {
                  close = t.hour * 60 + t.minute;
                }
              });
            }
          }

          Widget timeBtn(String label, int mins, bool isOpen) => Expanded(
            child: InkWell(
              onTap: () => pick(isOpen),
              borderRadius: BorderRadius.circular(11),
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: d.surface2,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: d.line),
                ),
                child: Row(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(color: d.text4, fontSize: 8.5.sp),
                        ),
                        Text(
                          '${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: d.text1,
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Icon(Icons.access_time_rounded, size: 16, color: d.text4),
                  ],
                ),
              ),
            ),
          );

          return Dialog(
            backgroundColor: d.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Hours · ${b.name}',
                      style: Theme.of(ctx).textTheme.headlineSmall,
                    ),
                    SizedBox(height: 2.h),
                    Row(
                      children: [
                        timeBtn('OPEN', open, true),
                        const SizedBox(width: 12),
                        timeBtn('CLOSE', close, false),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'SLOT LENGTH',
                      style: TextStyle(
                        color: d.text4,
                        fontSize: 8.5.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        color: d.surface2,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: d.line),
                      ),
                      child: DropdownButton<int>(
                        value: slot,
                        isExpanded: true,
                        underline: const SizedBox(),
                        items: [
                          for (final m in const [10, 15, 20, 30, 45, 60])
                            DropdownMenuItem(
                              value: m,
                              child: Text(
                                '$m min',
                                style: TextStyle(
                                  fontSize: 10.sp,
                                  color: d.text1,
                                ),
                              ),
                            ),
                        ],
                        onChanged: (v) => setLocal(() => slot = v ?? slot),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'CLOSED DAYS',
                      style: TextStyle(
                        color: d.text4,
                        fontSize: 8.5.sp,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 1; i <= 7; i++)
                          GestureDetector(
                            onTap: () => setLocal(() {
                              if (closed.contains(i)) {
                                closed.remove(i);
                              } else {
                                closed.add(i);
                              }
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: closed.contains(i)
                                    ? d.alert.withValues(alpha: .12)
                                    : d.surface2,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: closed.contains(i)
                                      ? d.alert.withValues(alpha: .4)
                                      : d.line,
                                ),
                              ),
                              child: Text(
                                dayNames[i - 1],
                                style: TextStyle(
                                  color: closed.contains(i) ? d.alert : d.text2,
                                  fontSize: 9.5.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 2.4.h),
                    Row(
                      children: [
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: d.ice,
                            foregroundColor: AppPalette.onAccent,
                          ),
                          onPressed: () async {
                            if (close <= open) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Close time must be after open time.',
                                  ),
                                ),
                              );
                              return;
                            }
                            final csv = (closed.toList()..sort()).join(',');
                            await ref
                                .read(appDatabaseProvider)
                                .updateBranchHours(
                                  id: b.id,
                                  openMinutes: open,
                                  closeMinutes: close,
                                  slotMinutes: slot,
                                  closedDays: csv,
                                );
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The clinic's details are fixed at setup — shown as text, not as
  /// greyed-out boxes that look editable.
  Widget _profilePanel(DentColors d) {
    final p = ref.watch(clinicProfileProvider).value;
    String v(String? x) => (x ?? '').trim();
    return _Card(
      icon: Icons.storefront_rounded,
      title: 'Clinic profile',
      subtitle: 'Set during clinic setup — contact Inover Studio to change',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded, size: 14, color: d.text4),
          const SizedBox(width: 5),
          Text(
            'Locked',
            style: TextStyle(color: d.text4, fontSize: 9.sp),
          ),
        ],
      ),
      child: Column(
        children: [
          _infoRow(d, 'Clinic name', v(p?.name)),
          _infoRow(d, 'Branch', v(p?.branch)),
          _infoRow(d, 'Currency', v(p?.currency)),
        ],
      ),
    );
  }

  Widget _infoRow(DentColors d, String label, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: d.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: d.text2, fontSize: 10.sp),
          ),
        ),
        Text(
          value.isEmpty ? 'Not set' : value,
          style: TextStyle(
            color: value.isEmpty ? d.text4 : d.text1,
            fontSize: 10.sp,
            fontWeight: value.isEmpty ? FontWeight.w400 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _patientAppPanel(DentColors d) {
    final profile = ref.watch(clinicProfileProvider).value;
    final clinicCode = profile?.clinicId ?? '';

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: clinicCode));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Clinic ID copied.')));
      }
    }

    Future<void> printPoster() async {
      try {
        await Printing.layoutPdf(
          onLayout: (_) => buildClinicQrPdf(
            clinicName: profile?.name ?? 'Clinic',
            clinicCode: clinicCode,
            payload: buildClinicQrPayload(clinicId: clinicCode),
          ),
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Print failed: $e')));
        }
      }
    }

    return _Card(
      icon: Icons.qr_code_2_rounded,
      title: 'Clinic QR & ID',
      subtitle: 'Patients scan this in the DentOS app to link to your clinic',
      child: clinicCode.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                'Clinic not set up yet.',
                style: TextStyle(color: d.text4, fontSize: 9.5.sp),
              ),
            )
          : Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: d.line)),
              ),
              child: Wrap(
                spacing: 22,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: d.line),
                    ),
                    child: QrImageView(
                      data: buildClinicQrPayload(clinicId: clinicCode),
                      size: 112,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CLINIC ID',
                        style: TextStyle(
                          color: d.text4,
                          fontSize: 8.sp,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .8,
                        ),
                      ),
                      const SizedBox(height: 3),
                      SelectableText(
                        clinicCode,
                        style: TextStyle(
                          color: d.text1,
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .6,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _btn(d, 'Copy ID', Icons.copy_rounded, copy),
                          _btn(
                            d,
                            'Print QR poster',
                            Icons.print_rounded,
                            printPoster,
                            kind: _BtnKind.primary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _appearancePanel(DentColors d, bool isDark) => _Card(
    icon: Icons.palette_rounded,
    title: 'Appearance',
    subtitle: 'Only on this computer',
    child: Column(
      children: [
        _toggleRow(
          d,
          'Dark Mode',
          'Switch the entire interface theme',
          isDark,
          (v) => ref
              .read(themeModeProvider.notifier)
              .set(v ? ThemeMode.dark : ThemeMode.light),
        ),
        const _IdleTimeoutRow(),
      ],
    ),
  );

  Widget _staffPanel(DentColors d) {
    final staff = ref.watch(staffProvider);
    final maxUsers = ref.watch(maxUsersProvider);
    final count = ref.watch(totalStaffCountProvider).value ?? 0;
    final atLimit = count >= maxUsers;
    return _Card(
      icon: Icons.groups_rounded,
      title: 'Staff & roles',
      subtitle: '$count / $maxUsers seats used',
      trailing: atLimit
          ? null
          : OutlinedButton.icon(
              onPressed: () => showStaffEditor(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: d.ice,
                side: BorderSide(color: d.line),
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text('Add user', style: TextStyle(fontSize: 9.5.sp)),
            ),
      child: staff.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(18),
          child: Text('$e', style: TextStyle(color: d.alert)),
        ),
        data: (allRows) {
          final active = ref.watch(activeBranchProvider);
          final rows = active == null
              ? allRows
              : allRows.where((u) => u.branchId == active).toList();
          return Column(
            children: [
              for (final u in rows) _staffRow(d, u),
              if (atLimit)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'All $maxUsers seats are in use. Remove a user or upgrade to add more.',
                    style: TextStyle(color: d.text4, fontSize: 9.sp),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _branchesPanel(DentColors d) {
    final branches = ref.watch(branchesStreamProvider);
    final maxBranches = ref.watch(maxBranchesProvider);
    final count = branches.value?.length ?? 0;
    final atLimit = count >= maxBranches;
    return _Card(
      icon: Icons.store_mall_directory_rounded,
      title: 'Branches',
      subtitle: '$count / $maxBranches locations',
      trailing: OutlinedButton.icon(
        onPressed: atLimit ? null : () => showBranchEditor(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: d.ice,
          side: BorderSide(color: d.line),
        ),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: Text('Add branch', style: TextStyle(fontSize: 9.5.sp)),
      ),
      child: branches.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(18),
          child: Text('$e', style: TextStyle(color: d.alert)),
        ),
        data: (rows) => Column(
          children: [
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'No branches yet. Add your first location.',
                  style: TextStyle(color: d.text4, fontSize: 9.5.sp),
                ),
              ),
            for (final b in rows) _branchRow(d, b),
            if (atLimit)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Your plan allows $maxBranches branches. Upgrade to add more.',
                  style: TextStyle(color: d.text4, fontSize: 9.sp),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toggleRow(
    DentColors d,
    String title,
    String sub,
    bool value,
    ValueChanged<bool> onChanged,
  ) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: d.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: d.text1,
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                sub,
                style: TextStyle(color: d.text3, fontSize: 9.sp),
              ),
            ],
          ),
        ),
        Switch(value: value, onChanged: onChanged, activeColor: d.ice),
      ],
    ),
  );

  /// One row of the Data & Backup panel.
  Widget _dataRow(
    DentColors d, {
    required String title,
    required String sub,
    required Widget action,
    Color? titleColor,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: d.line)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: titleColor ?? d.text1,
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: TextStyle(color: d.text3, fontSize: 9.sp),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        action,
      ],
    ),
  );

  /// Cloud: sync, export and restore. Only on cloud installs.
  Widget _dataPanel(DentColors d) {
    final canBackup = ref.watch(canProvider(Perm.manageBackup));
    return _Card(
      icon: Icons.cloud_rounded,
      title: 'Cloud',
      subtitle: 'Sync, export and restore this clinic\'s data',
      child: Column(
        children: [
          _dataRow(
            d,
            title: 'Sync now',
            sub: 'Send everything on this computer to the cloud',
            action: _btn(d, 'Sync now', Icons.cloud_sync_rounded, () async {
              final msg = await syncNow(ref);
              if (mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(msg)));
              }
            }, kind: _BtnKind.primary),
          ),
          if (canBackup)
            _dataRow(
              d,
              title: 'Export',
              sub: 'Reports PDF or the patient list (CSV)',
              action: _btn(
                d,
                'Export…',
                Icons.file_download_outlined,
                () => _showManageSheet(d),
              ),
            ),
          if (canBackup)
            _dataRow(
              d,
              title: 'Restore from cloud',
              sub: 'Replaces everything on this computer with the cloud copy',
              action: _btn(
                d,
                'Restore…',
                Icons.cloud_download_outlined,
                () => _confirmRestore(d),
                kind: _BtnKind.danger,
              ),
            ),
        ],
      ),
    );
  }

  /// Sign out — from the name chip at the top. Same question as before.
  Future<void> _signOut() async {
    final ok = await showDentDialog(
      context,
      kind: DentDialogKind.warning,
      title: 'Sign out?',
      message:
          'You will be returned to the login screen. Local data stays safe.',
      confirmLabel: 'Sign out',
      cancelLabel: 'Cancel',
    );
    if (ok == true && mounted) {
      ref.read(authControllerProvider.notifier).logout();
    }
  }

  /// One button style for the whole screen: same height, same corners.
  Widget _btn(
    DentColors d,
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    _BtnKind kind = _BtnKind.normal,
  }) {
    final style = switch (kind) {
      _BtnKind.primary => FilledButton.styleFrom(
        backgroundColor: d.ice,
        foregroundColor: AppPalette.onAccent,
      ),
      _ => OutlinedButton.styleFrom(
        foregroundColor: kind == _BtnKind.danger ? d.alert : d.text2,
        side: BorderSide(
          color: kind == _BtnKind.danger
              ? d.alert.withValues(alpha: .45)
              : d.line,
        ),
      ),
    };
    final shaped = style.copyWith(
      minimumSize: const WidgetStatePropertyAll(Size(132, 40)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 16),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
    final text = Text(
      label,
      style: TextStyle(fontSize: 9.5.sp, fontWeight: FontWeight.w600),
    );
    final ic = Icon(icon, size: 17);
    return kind == _BtnKind.primary
        ? FilledButton.icon(
            onPressed: onPressed,
            style: shaped,
            icon: ic,
            label: text,
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: shaped,
            icon: ic,
            label: text,
          );
  }

  Future<void> _showManageSheet(DentColors d) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: d.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ManageSheet(parentRef: ref),
    );
  }

  Widget _staffRow(DentColors d, User u) {
    final isOwnerViewing =
        ref.watch(authControllerProvider)?.role == AppRole.owner;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: d.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  u.fullName,
                  style: TextStyle(
                    color: d.text1,
                    fontSize: 10.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  u.role.isEmpty
                      ? ''
                      : u.role[0].toUpperCase() + u.role.substring(1),
                  style: TextStyle(color: d.text3, fontSize: 9.sp),
                ),
              ],
            ),
          ),
          StatusChip(
            u.role == 'owner' ? 'Owner' : 'Active',
            kind: u.role == 'owner' ? ChipKind.inProgress : ChipKind.done,
          ),
          // Owner can edit any non-owner user
          if (isOwnerViewing && u.role != 'owner')
            IconButton(
              tooltip: 'Edit',
              icon: Icon(Icons.edit_outlined, size: 18, color: d.text3),
              onPressed: () => showStaffEditor(context, existing: u),
            ),
          if (u.role != 'owner')
            IconButton(
              tooltip: 'Delete',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: d.text3,
              ),
              onPressed: () async {
                final ok = await showDentDialog(
                  context,
                  kind: DentDialogKind.warning,
                  title: 'Delete user?',
                  message:
                      'Remove ${u.fullName}\'s login. They will no longer be able to sign in. This cannot be undone.',
                  confirmLabel: 'Delete',
                  cancelLabel: 'Cancel',
                );
                if (ok == true) {
                  await ref.read(appDatabaseProvider).softDeleteUser(u.id);
                }
              },
            ),
        ],
      ),
    );
  }

  Widget _branchRow(DentColors d, Branch b) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: d.line)),
    ),
    child: Row(
      children: [
        Icon(Icons.store_mall_directory_rounded, size: 18, color: d.ice),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                b.name,
                style: TextStyle(
                  color: d.text1,
                  fontSize: 10.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (b.location.isNotEmpty)
                Text(
                  b.location,
                  style: TextStyle(color: d.text3, fontSize: 9.sp),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Edit',
          icon: Icon(Icons.edit_outlined, size: 18, color: d.text3),
          onPressed: () => showBranchEditor(context, existing: b),
        ),
        IconButton(
          tooltip: 'Delete',
          icon: Icon(Icons.delete_outline_rounded, size: 18, color: d.text3),
          onPressed: () async {
            final ok = await showDentDialog(
              context,
              kind: DentDialogKind.warning,
              title: 'Delete branch?',
              message:
                  'Remove ${b.name}. Staff assigned to this branch will lose their location. This cannot be undone.',
              confirmLabel: 'Delete',
              cancelLabel: 'Cancel',
            );
            if (ok == true) {
              await ref.read(branchRepositoryProvider).softDeleteBranch(b.id);
            }
          },
        ),
      ],
    ),
  );
}

class _ManageSheet extends ConsumerStatefulWidget {
  const _ManageSheet({required this.parentRef});
  final WidgetRef parentRef;

  @override
  ConsumerState<_ManageSheet> createState() => _ManageSheetState();
}

class _ManageSheetState extends ConsumerState<_ManageSheet> {
  bool _exportingCsv = false;
  bool _exportingPdf = false;

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: d.line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Text(
            'Data & Export',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: d.text1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Export your clinic data or run a manual backup.',
            style: TextStyle(color: d.text3, fontSize: 10.sp),
          ),
          const SizedBox(height: 24),

          // Export reports PDF
          _SheetTile(
            d: d,
            icon: Icons.picture_as_pdf_rounded,
            iconColor: d.ice,
            title: 'Export Reports PDF',
            subtitle:
                'Revenue, procedures, dentist performance · last 12 months',
            loading: _exportingPdf,
            onTap: () async {
              setState(() => _exportingPdf = true);
              try {
                final s = await ref.read(reportsSummaryProvider.future);
                final name =
                    await ref.read(appDatabaseProvider).clinicName() ??
                    'Clinic';
                if (!context.mounted) return;
                await showPdfOutput(
                  context,
                  build: () => buildReportsPdf(s, clinicName: name),
                  filename: 'dentos-report.pdf',
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
                }
              } finally {
                if (mounted) setState(() => _exportingPdf = false);
              }
            },
          ),
          const SizedBox(height: 12),

          // Export patient CSV
          _SheetTile(
            d: d,
            icon: Icons.table_chart_rounded,
            iconColor: d.teal,
            title: 'Export Patient List (CSV)',
            subtitle: 'All active patients · name, phone, status, balance',
            loading: _exportingCsv,
            onTap: () async {
              setState(() => _exportingCsv = true);
              try {
                final db = ref.read(appDatabaseProvider);
                final rows = await (db.select(
                  db.patients,
                )..where((t) => t.isDeleted.equals(false))).get();
                final csv = StringBuffer();
                csv.writeln('Code,Name,Phone,Status,Balance');
                for (final p in rows) {
                  csv.writeln(
                    '${p.code},"${p.fullName}",${p.phone},${p.status},${p.balance}',
                  );
                }
                final bytes = csv.toString().codeUnits;
                await Printing.sharePdf(
                  bytes: Uint8List.fromList(bytes),
                  filename: 'dentos-patients.csv',
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('CSV export failed: $e')),
                  );
                }
              } finally {
                if (mounted) setState(() => _exportingCsv = false);
              }
            },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              final msg = await syncNow(ref);
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(msg)));
              }
            },
            icon: const Icon(Icons.cloud_sync_rounded),
            label: Text('Sync now', style: TextStyle(fontSize: 10.sp)),
          ),
          const SizedBox(height: 20),

          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: d.text2,
              side: BorderSide(color: d.line),
              minimumSize: const Size.fromHeight(44),
            ),
            child: Text('Close', style: TextStyle(fontSize: 10.sp)),
          ),
        ],
      ),
    );
  }
}

class _SheetTile extends StatelessWidget {
  const _SheetTile({
    required this.d,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.loading,
    required this.onTap,
  });
  final DentColors d;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: d.surface2,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: loading ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: .13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: loading
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: iconColor,
                        ),
                      )
                    : Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: d.text1,
                        fontSize: 10.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: d.text3, fontSize: 9.sp),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: d.text4, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// Push only the reminder language of one branch to the cloud.
/// Fire-and-forget. If it fails (offline), the scheduled sync
/// catches up later because the local row's updatedAt was bumped.
void pushBranchLanguage(String branchUuid, String lang) {
  Future(() async {
    try {
      debugPrint('SYNC: reminder language updating…');

      await Supabase.instance.client
          .from('branches')
          .update({
            'wa_language': lang,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('uuid', branchUuid);
    } catch (_) {}
  });
}

/// The one Sync now — used by this screen, the Manage sheet and
/// quick_sync.dart (`syncInBackground`).
Future<String> syncNow(WidgetRef ref) async {
  try {
    debugPrint('SYNC: signing in…');
    await ref.read(cloudServiceProvider).ensureSignedIn();
    final clinicId = await ref.read(appDatabaseProvider).currentClinicId();
    debugPrint('SYNC: start for $clinicId');
    await ref.read(syncEngineProvider).syncAll(clinicId!);
    await ref.read(appDatabaseProvider).recordSyncNow();
    debugPrint('SYNC: done');
    return 'Synced';
  } catch (e) {
    debugPrint('SYNC: FAILED $e');
    return 'Sync failed: $e';
  }
}

class _IdleTimeoutRow extends ConsumerStatefulWidget {
  const _IdleTimeoutRow();
  @override
  ConsumerState<_IdleTimeoutRow> createState() => _IdleTimeoutRowState();
}

class _IdleTimeoutRowState extends ConsumerState<_IdleTimeoutRow> {
  static const _options = [0, 2, 5, 10, 15, 30, 60];

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    final mins = ref.watch(idleTimeoutProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Auto-logout after inactivity',
                  style: TextStyle(
                    fontSize: 10.5.sp,
                    color: d.text1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  mins == 0
                      ? 'Disabled — the app stays signed in'
                      : 'Signs out automatically after $mins minutes of no activity',
                  style: TextStyle(fontSize: 10.5.sp, color: d.text3),
                ),
              ],
            ),
          ),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(
              color: d.surface2,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: d.line),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: _options.contains(mins) ? mins : 10,
                dropdownColor: d.surface,
                borderRadius: BorderRadius.circular(12),
                icon: Icon(Icons.expand_more_rounded, size: 19, color: d.text3),
                items: [
                  for (final m in _options)
                    DropdownMenuItem(
                      value: m,
                      child: Text(
                        m == 0 ? 'Never' : '$m minutes',
                        style: TextStyle(fontSize: 10.5.sp, color: d.text1),
                      ),
                    ),
                ],
                onChanged: (v) async {
                  if (v == null) return;
                  await ref.read(appDatabaseProvider).setIdleTimeoutMinutes(v);
                  ref.read(idleTimeoutProvider.notifier).state =
                      v; // IdleLock reacts
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═════════════════════════ sections & tabs ═════════════════════════

class _Section {
  const _Section({
    required this.key,
    required this.label,
    required this.icon,
    required this.blurb,
    required this.show,
    required this.left,
    this.right = _none,
    this.full = _none,
  });
  final String key, label, blurb;
  final IconData icon;

  /// False when the signed-in person has nothing in this section.
  final bool show;

  /// Builders, so only the open section's panels are made.
  final List<Widget> Function() left, right, full;

  static List<Widget> _none() => const [];
}

/// The row of section tabs: icon + name, the open one tinted. Scrolls
/// sideways on narrow windows instead of wrapping.
class _SectionTabs extends StatelessWidget {
  const _SectionTabs({
    required this.sections,
    required this.current,
    required this.onSelect,
  });
  final List<_Section> sections;
  final String current;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: d.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final s in sections)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _tab(d, s, s.key == current),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tab(DentColors d, _Section s, bool on) => Tooltip(
    message: s.blurb,
    waitDuration: const Duration(milliseconds: 700),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onSelect(s.key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: on ? d.ice.withValues(alpha: .12) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: on ? d.ice.withValues(alpha: .35) : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(s.icon, size: 18, color: on ? d.ice : d.text3),
            const SizedBox(width: 9),
            Text(
              s.label,
              style: TextStyle(
                color: on ? d.text1 : d.text2,
                fontSize: 10.sp,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

enum _BtnKind { normal, primary, danger }

/// The Settings card: small icon tile, title, one grey line, optional
/// action on the right, then its rows. Same look on every tab.
class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final d = context.dent;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: d.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: d.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d.ice.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: d.ice),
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
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            subtitle!,
                            style: TextStyle(color: d.text3, fontSize: 9.sp),
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 12), trailing!],
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}
