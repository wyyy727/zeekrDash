// KeyboardDismiss.swift / KeyboardHeight.swift → Flutter equivalents.

import 'package:material_ui/material_ui.dart';

/// Tap anywhere outside a text field to dismiss the keyboard.
class V2KeyboardDismiss extends StatelessWidget {
  const V2KeyboardDismiss({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        final FocusScopeNode scope = FocusScope.of(context);
        if (!scope.hasPrimaryFocus && scope.hasFocus) {
          scope.unfocus();
        } else if (scope.hasPrimaryFocus) {
          scope.unfocus();
        }
      },
      child: child,
    );
  }
}

abstract final class V2KeyboardHeight {
  /// `MediaQuery.viewInsets.bottom`, the Flutter counterpart of the Swift
  /// keyboard-height publisher.
  static double of(BuildContext context) =>
      MediaQuery.viewInsetsOf(context).bottom;

  static bool isVisible(BuildContext context) => of(context) > 0;
}
