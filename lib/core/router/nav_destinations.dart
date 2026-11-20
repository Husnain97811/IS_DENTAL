import 'package:flutter/material.dart';
import '../constants/views.dart';
import 'app_routes.dart';

enum DrawerKind { none, patient, booking, invoice }

enum NavGroup { clinical, operations, system }

class NavDestination {
  const NavDestination({
    required this.route,
    required this.icon,
    required this.label,
    required this.group,
    required this.title,
    required this.subtitle,
    required this.primaryAction,
    required this.drawer,
    this.badge,
  });
  final String route, label, title, subtitle, primaryAction;
  final IconData icon;
  final NavGroup group;
  final DrawerKind drawer;
  final String? badge;
}

/// Order here defines the StatefulShellRoute branch indices.
const kNavDestinations = <NavDestination>[
  NavDestination(
    route: AppRoutes.dashboard,
    icon: Icons.grid_view_rounded,
    label: 'Dashboard',
    group: NavGroup.clinical,
    title: 'Clinical Dashboard',
    subtitle: 'Overview of appointments & patients',
    primaryAction: 'New Appointment',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.appointments,
    icon: Icons.calendar_today_rounded,
    label: 'Appointments',
    group: NavGroup.clinical,
    title: 'Appointments',
    subtitle: 'Calendar & scheduling',
    primaryAction: 'New Appointment',
    drawer: DrawerKind.booking,
    // badge: '18',
  ),
  NavDestination(
    route: AppRoutes.prescriptions,
    icon: Icons.medication_rounded,
    label: 'Prescriptions',
    group: NavGroup.clinical,
    title: 'Prescriptions',
    subtitle: 'Medicines, precautions & format',
    primaryAction: 'Add Medicine',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.patients,
    icon: Icons.people_alt_rounded,
    label: 'Patients',
    group: NavGroup.clinical,
    title: 'Patient Records',
    subtitle: '',
    primaryAction: 'Add Patient',
    drawer: DrawerKind.patient,
  ),
  NavDestination(
    route: AppRoutes.whatsapp,
    icon: Icons.chat_rounded,
    label: 'WhatsApp & Reminders',
    group: NavGroup.operations,
    title: 'WhatsApp & Reminders',
    subtitle: 'Connections, reminders & offers',
    primaryAction: '',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.treatments,
    icon: Icons.medical_services_rounded,
    label: 'Treatments',
    group: NavGroup.clinical,
    title: 'Treatment Catalog',
    subtitle: 'Procedures & pricing',
    primaryAction: 'New Procedure',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.billing,
    icon: Icons.receipt_long_rounded,
    label: 'Billing & Invoices',
    group: NavGroup.operations,
    title: 'Billing & Invoices',
    subtitle: 'Click an invoice to preview',
    primaryAction: 'New Invoice',
    drawer: DrawerKind.invoice,
  ),
  NavDestination(
    route: AppRoutes.expenses,
    icon: Icons.account_balance_wallet_rounded,
    label: 'Expenses',
    group: NavGroup.operations,
    title: 'Expenses',
    subtitle: 'Clinic spending & net profit',
    primaryAction: 'Add Expense',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.showcase,
    icon: Icons.auto_awesome_rounded,
    label: 'Showcase',
    group: NavGroup.operations,
    title: 'Smile Showcase',
    subtitle: 'Your best results — ready to post and show',
    primaryAction: '',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.social,
    icon: Icons.campaign_rounded,
    label: 'Social Media',
    group: NavGroup.operations,
    title: 'Social Media',
    subtitle: 'Facebook & Instagram posting plans',
    primaryAction: '',
    drawer: DrawerKind.none,
  ),
  // NavDestination(
  //   route: AppRoutes.inventory,
  //   icon: Icons.inventory_2_rounded,
  //   label: 'Inventory',
  //   group: NavGroup.operations,
  //   title: 'Inventory',
  //   subtitle: 'Supplies & stock control',
  //   primaryAction: 'Add Item',
  //   drawer: DrawerKind.none,
  // ),
  NavDestination(
    route: AppRoutes.reports,
    icon: Icons.insights_rounded,
    label: 'Reports & Analytics',
    group: NavGroup.operations,
    title: 'Reports & Analytics',
    subtitle: 'Practice performance',
    primaryAction: 'Export Report',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.receptionSetup,
    icon: Icons.tv_rounded,
    label: 'Reception',
    group: NavGroup.system,
    title: 'Reception Screen',
    subtitle: 'The waiting-room TV',
    primaryAction: '',
    drawer: DrawerKind.none,
  ),
  NavDestination(
    route: AppRoutes.settings,
    icon: Icons.settings_rounded,
    label: 'Settings',
    group: NavGroup.system,
    title: 'Settings',
    subtitle: 'Clinic configuration',
    primaryAction: 'Save Changes',
    drawer: DrawerKind.none,
  ),
];

/// Licence gate per route. Routes not listed are always allowed.
///
/// Single source of truth — consumed by the sidebar filter AND the router
/// redirect. Add new gated screens here only, never in the widgets.
/// Role permission needed per route. Routes not listed need none.
const kRoutePerm = <String, String>{
  AppRoutes.whatsapp: Perm.manageWhatsapp,
  AppRoutes.billing: Perm.accessBilling,
  AppRoutes.expenses: Perm.viewExpenses,
  AppRoutes.showcase: Perm.exportXrays,
  AppRoutes.reports: Perm.viewFinancials,
  AppRoutes.social: Perm.scheduleSocial,
  AppRoutes.receptionSetup: Perm.setupReception,
};

/// Licence gate + role permission per route.
/// Single source of truth — used by the sidebar filter AND the router
/// redirect. Add new gated screens here only, never in the widgets.
/// Shown in the sidebar with a lock: the screen opens, but explains that the
/// feature is on a higher plan (it sells the upgrade instead of hiding it).
bool navLocked(String route, Entitlements ent) => switch (route) {
  AppRoutes.showcase => !ent.showcase,
  _ => false,
};

bool navAllowed(String route, Entitlements ent, bool Function(String) can) {
  final licensed = switch (route) {
    AppRoutes.whatsapp => ent.whatsapp,
    // switched off by Inover Studio → gone from the menu (a Basic clinic
    // still sees it with a lock — that one is an upgrade, see navLocked)
    AppRoutes.showcase => !ent.switchedOff(LicenseFeature.photos),
    AppRoutes.social => ent.socialPosting,
    AppRoutes.receptionSetup => ent.patientCall,
    _ => true,
  };
  if (!licensed) return false;

  // Recording an expense needs the screen even without seeing the totals —
  // a record-only user sees just the entries they added themselves.
  if (route == AppRoutes.expenses) {
    return can(Perm.viewExpenses) ||
        can(Perm.manageExpenses) ||
        can(Perm.editExpenses);
  }

  final perm = kRoutePerm[route];
  return perm == null || can(perm);
}
