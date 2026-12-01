import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file (flutter_test convention).
///
/// The app uses the platform system font (SF Pro on iOS, Roboto on Android).
/// The test machine has neither, so without this every Russian string would
/// be measured with the wide placeholder test font and layouts would
/// "overflow" only in tests. Roboto from the Flutter SDK is registered under
/// the family names the Material typography asks for on both platforms
/// (SF Pro itself cannot be bundled; Roboto is the closest stand-in).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = _sdkFonts();
  if (dir != null) {
    const files = [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Black.ttf',
    ];
    for (final family in const [
      'Roboto',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.SF UI Text',
      '.SF UI Display',
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        final file = File('${dir.path}/$f');
        if (file.existsSync()) {
          loader.addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())),
          );
        }
      }
      await loader.load();
    }
    final icons = File('${dir.path}/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(ByteData.sublistView(icons.readAsBytesSync())),
          ))
          .load();
    }
  }
  await testMain();
}

/// `<flutter>/bin/cache/artifacts/material_fonts`, found from the running
/// Dart SDK (`<flutter>/bin/cache/dart-sdk/bin/dart`).
Directory? _sdkFonts() {
  var d = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 6; i++) {
    final candidate = Directory('${d.path}/bin/cache/artifacts/material_fonts');
    if (candidate.existsSync()) return candidate;
    final inCache = Directory('${d.path}/artifacts/material_fonts');
    if (inCache.existsSync()) return inCache;
    d = d.parent;
  }
  const fallback = '/opt/flutter/bin/cache/artifacts/material_fonts';
  return Directory(fallback).existsSync() ? Directory(fallback) : null;
}
