import 'package:flutter/services.dart';

void touchFeedback({bool confirm = false}) {
  if (confirm) {
    HapticFeedback.lightImpact();
    SystemSound.play(SystemSoundType.click);
  } else {
    HapticFeedback.selectionClick();
  }
}
