import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model_office/core/theme/app_theme.dart';

void main() {
  test('immersive overlay: transparent bars, contrast follows brightness',
      () {
    final light = immersiveOverlayStyle(Brightness.light);
    expect(light.statusBarColor, Colors.transparent);
    expect(light.systemNavigationBarColor, Colors.transparent);
    expect(light.systemNavigationBarDividerColor, Colors.transparent);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);
    expect(light.systemStatusBarContrastEnforced, isFalse);
    expect(light.systemNavigationBarContrastEnforced, isFalse);

    final dark = immersiveOverlayStyle(Brightness.dark);
    expect(dark.statusBarColor, Colors.transparent);
    expect(dark.systemNavigationBarColor, Colors.transparent);
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(dark.systemStatusBarContrastEnforced, isFalse);
    expect(dark.systemNavigationBarContrastEnforced, isFalse);
  });

  test('app bar theme carries the same immersive overlay', () {
    final lightTheme = buildAppTheme(Brightness.light);
    expect(lightTheme.appBarTheme.systemOverlayStyle?.statusBarColor,
        Colors.transparent);
    expect(lightTheme.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
        Brightness.dark);
    final darkTheme = buildAppTheme(Brightness.dark);
    expect(darkTheme.appBarTheme.systemOverlayStyle?.statusBarColor,
        Colors.transparent);
    expect(darkTheme.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
        Brightness.light);
    buildAppTheme(Brightness.light);
  });

  test('overlay style type is SystemUiOverlayStyle for AnnotatedRegion', () {
    expect(immersiveOverlayStyle(Brightness.light),
        isA<SystemUiOverlayStyle>());
  });
}
