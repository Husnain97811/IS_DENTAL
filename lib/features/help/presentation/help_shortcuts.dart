import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'help_panel.dart';

/// F1 and Ctrl+K (Cmd+K on Mac) open help for the current screen — also
/// while typing in a text box. Only inside the main app (the reception TV
/// and the lock screen are outside it), and not over an open dialog.
class HelpShortcuts extends StatefulWidget {
  const HelpShortcuts({
    super.key,
    required this.currentRoute,
    required this.child,
  });

  /// The route of the screen being shown right now.
  final String Function() currentRoute;
  final Widget child;

  @override
  State<HelpShortcuts> createState() => _HelpShortcutsState();
}

class _HelpShortcutsState extends State<HelpShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted) return false;
    final kb = HardwareKeyboard.instance;
    final isF1 = e.logicalKey == LogicalKeyboardKey.f1;
    final isCtrlK =
        e.logicalKey == LogicalKeyboardKey.keyK &&
        (kb.isControlPressed || kb.isMetaPressed) &&
        !kb.isAltPressed &&
        !kb.isShiftPressed;
    if (!isF1 && !isCtrlK) return false;
    // a dialog, drawer or the help itself is on top → leave the key alone
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    openHelp(context, route: widget.currentRoute());
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
