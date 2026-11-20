import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:is_dental/core/constants/views.dart';
import 'package:is_dental/features/settings/data/permission_repository.dart';

/// Everything an owner can grant or withhold.
class Perm {
  static const viewFinancials = 'viewFinancials';
  static const accessBilling = 'accessBilling';
  static const billAppointments = 'billAppointments';
  static const prescribe = 'prescribe';
  static const manageWhatsapp = 'manageWhatsapp';
  static const viewPatientStats = 'viewPatientStats';
  static const exportXrays = 'exportXrays';
  static const manageBackup = 'manageBackup';
  static const manageStaff = 'manageStaff';
  static const cancelInvoices = 'cancelInvoices';
  static const takePayments = 'takePayments';
  static const manageExpenses = 'manageExpenses'; // add + see all entries
  static const editExpenses = 'editExpenses'; // edit + delete + lists
  static const viewExpenses = 'viewExpenses'; // totals + profit

  /// Call patients dialog: Next / Previous / Repeat, shown on the reception
  /// screen. Also needs the plan (Premium, or Standard with the add-on).
  static const callPatients = 'callPatients';

  /// Settings → Social media: connect Facebook / Instagram, send a test post,
  /// make and cancel posting plans. Also needs the licence add-on.
  static const scheduleSocial = 'scheduleSocial';

  /// Detailed Reporting Hub. Admins only, and only when the owner allows it
  /// (Settings → Detailed Reporting Hub). Deliberately NOT in [all]: the
  /// roles grid would offer it to clinicians and receptionists, who may
  /// never have it.
  static const viewReportingHub = 'viewReportingHub';

  /// Reception screen setup (side menu → Reception). Owner only — never in
  /// [all], so the roles grid never offers it.
  static const setupReception = 'setupReception';

  /// Permissions only an admin can be given.
  static const adminOnly = {viewReportingHub};

  /// Permissions only the owner has, whatever is stored.
  static const ownerOnly = {setupReception};

  static const all = [
    viewFinancials,
    accessBilling,
    billAppointments,
    prescribe,
    manageWhatsapp,
    viewPatientStats,
    exportXrays,
    manageBackup,
    manageStaff,
    cancelInvoices,
    takePayments,
    manageExpenses,
    editExpenses,
    viewExpenses,
    callPatients,
    scheduleSocial,
  ];

  static String label(String key) => switch (key) {
    viewFinancials => 'View financials',
    accessBilling => 'Billing & Invoices',
    billAppointments => 'Bill appointments',
    prescribe => 'Prescribe from appointments',
    manageWhatsapp => 'WhatsApp & Reminders',
    viewPatientStats => 'View patient statistics',
    exportXrays => 'Export X-rays',
    manageBackup => 'Manage backup & restore',
    manageStaff => 'Manage staff',
    cancelInvoices => 'Cancel invoices',
    takePayments => 'Take payments',
    manageExpenses => 'Add expenses',
    editExpenses => 'Edit & delete expenses',
    viewExpenses => 'View expense totals & profit',
    callPatients => 'Call patients',
    scheduleSocial => 'Social media posting',
    viewReportingHub => 'See Detailed Reporting Hub',
    setupReception => 'Set up the reception screen',
    _ => key,
  };

  static String describe(String key) => switch (key) {
    viewFinancials => 'Revenue figures, billing totals, and the Reports screen',
    accessBilling => 'Open the Billing screen: invoices, payments and printing',
    billAppointments => 'Bill button on the Appointments screen',
    prescribe => 'Prescribe button on the Appointments screen',
    manageWhatsapp =>
      'WhatsApp screen: connections, reminder language and offers',
    viewPatientStats => 'Visit counts, last-visit dates and patient totals',
    exportXrays => 'Download all X-rays as a ZIP',
    manageBackup => 'Backup, restore from cloud, and data export',
    manageStaff => 'Add, edit and remove staff logins',
    cancelInvoices =>
      'Cancel an invoice, or remove a payment recorded by mistake. Owner '
          'can always do this.',
    takePayments =>
      'Record money received on an invoice — the Take Payment button. '
          'Removing a payment needs "Cancel invoices".',
    manageExpenses =>
      'Open the Expenses screen, see every entry and add new ones. Totals '
          'need "View expense totals & profit".',
    editExpenses =>
      'Edit or delete any expense, and manage the category and payment '
          'method lists.',
    viewExpenses =>
      'Expense totals, category breakdown and month-by-month. Net profit '
          'also needs "View financials".',
    callPatients =>
      'Call the next patient to the doctor. The name shows on the '
          'reception screen and is announced.',
    scheduleSocial =>
      'Connect the clinic\'s Facebook Page and Instagram, and plan posts of '
          'Showcase cases. Only on licences with Social media posting.',
    viewReportingHub =>
      'Open the full-screen Hub: every money figure, each dentist, branches '
          'and system health. Protected by the admin\'s own Hub PIN.',
    _ => '',
  };
}

/// Sensible starting point when a clinic has never configured anything.
bool defaultFor(AppRole role, String key) {
  // Off until the owner switches it on — it shows every money figure.
  if (key == Perm.viewReportingHub) return role == AppRole.owner;

  // Open to everyone until the owner restricts them —
  // keeps existing clinics working exactly as before.
  if (key == Perm.accessBilling ||
      key == Perm.billAppointments ||
      key == Perm.prescribe ||
      key == Perm.takePayments ||
      key == Perm.callPatients) {
    return true;
  }

  return switch (role) {
    AppRole.owner => true,
    AppRole.admin => key != Perm.manageBackup && key != Perm.cancelInvoices,
    AppRole.clinician =>
      key == Perm.viewPatientStats || key == Perm.exportXrays,
    AppRole.receptionist => false,
  };
}

final permissionRepositoryProvider = Provider(
  (ref) => PermissionRepository(ref.watch(appDatabaseProvider)),
);

final permissionsProvider = StreamProvider<Map<String, bool>>(
  (ref) => ref.watch(permissionRepositoryProvider).watchAll(),
);

/// The one question every widget asks: may the current user do this?
final canProvider = Provider.family<bool, String>((ref, key) {
  final role = ref.watch(authControllerProvider)?.role;
  if (role == null) return false;
  if (role == AppRole.owner) return true;

  // Owner-only permissions: nobody else, whatever is stored.
  if (Perm.ownerOnly.contains(key)) return false;

  // Admin-only permissions can't be given to anyone else, whatever is stored.
  if (Perm.adminOnly.contains(key) && role != AppRole.admin) return false;

  final map = ref.watch(permissionsProvider).value ?? const {};
  return map['${role.name}|$key'] ?? defaultFor(role, key);
});
