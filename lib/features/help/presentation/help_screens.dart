import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:is_dental/core/constants/views.dart';
import 'package:is_dental/core/router/app_routes.dart';
import 'package:is_dental/core/router/nav_destinations.dart';

import '../data/help_models.dart';

/// The `screen` value in help_articles → the DentOS screen it belongs to.
/// Anything not listed (or 'general') counts as General help.
const kHelpScreenRoutes = <String, String>{
  'dashboard': AppRoutes.dashboard,
  'appointments': AppRoutes.appointments,
  'prescriptions': AppRoutes.prescriptions,
  'patients': AppRoutes.patients,
  'whatsapp': AppRoutes.whatsapp,
  'treatments': AppRoutes.treatments,
  'billing': AppRoutes.billing,
  'expenses': AppRoutes.expenses,
  'showcase': AppRoutes.showcase,
  'social': AppRoutes.social,
  'reports': AppRoutes.reports,
  'reception_setup': AppRoutes.receptionSetup,
  'settings': AppRoutes.settings,
};

/// The help screen id for a route ('/appointments' → 'appointments').
String helpScreenFor(String route) {
  for (final e in kHelpScreenRoutes.entries) {
    if (route == e.value || route.startsWith('${e.value}/')) return e.key;
  }
  return 'general';
}

NavDestination? _dest(String screen) {
  final route = kHelpScreenRoutes[screen];
  if (route == null) return null;
  for (final d in kNavDestinations) {
    if (d.route == route) return d;
  }
  return null;
}

/// "Appointments", "Billing & Invoices", … — the same words as the side menu.
String helpScreenLabel(String screen) => _dest(screen)?.label ?? 'General';

IconData helpScreenIcon(String screen) =>
    _dest(screen)?.icon ?? Icons.help_outline_rounded;

/// Only the help this clinic AND this user can use: an article about a screen
/// the plan doesn't include, or the user's role can't open, is left out —
/// the same rule as the side menu (navAllowed). Call from build().
List<HelpArticle> visibleHelp(WidgetRef ref, List<HelpArticle> all) {
  final ent = ref.watch(entitlementsProvider);
  final allowed = <String, bool>{};
  bool ok(String screen) => allowed.putIfAbsent(screen, () {
    final route = kHelpScreenRoutes[screen];
    if (route == null) return true; // general help: everyone
    return navAllowed(route, ent, (p) => ref.watch(canProvider(p)));
  });
  return [
    for (final a in all)
      if (ok(a.screen)) a,
  ];
}
