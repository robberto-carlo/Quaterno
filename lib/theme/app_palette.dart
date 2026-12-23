import 'package:flutter/material.dart';

/// Every color that depends on the theme.
class AppPalette {
  /// Fixed color of the brand, the same in both themes.
  static const brand = Color(0xff4b55c8);

  final bool dark;
  const AppPalette(this.dark);
  static AppPalette of(BuildContext context) =>
      AppPalette(Theme.of(context).brightness == Brightness.dark);
  Color get background =>
      dark ? const Color(0xff1c2030) : const Color(0xfff6f3ed);
  Color get surface => dark ? const Color(0xff262b3c) : const Color(0xffffffff);
  Color get text => dark ? const Color(0xfff4f0ec) : const Color(0xff161d2e);
  Color get secondary =>
      dark ? const Color(0xffb3b9c9) : const Color(0xff3d4659);
  Color get accent => dark ? const Color(0xffb5a5ff) : const Color(0xff5149b9);
  Color get border => dark ? const Color(0xff343b4f) : const Color(0xffc4bdca);
  Color get tint => dark ? const Color(0xff32344d) : const Color(0xffe7e2f9);
  Color get success => dark ? const Color(0xff8fe0c0) : const Color(0xff1f7a5c);
  Color get danger => dark ? const Color(0xffff8388) : const Color(0xffb42a37);

  /// Solid red that keeps white text readable in both themes.
  Color get dangerFill =>
      dark ? const Color(0xffcf3a45) : const Color(0xffc4313d);
  Color get dangerTint =>
      dark ? const Color(0xff452a38) : const Color(0xfff8dfde);
}
