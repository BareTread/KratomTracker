import 'dart:io';

import 'package:flutter/services.dart';

/// Resolves Flutter's cached `material_fonts` directory portably across local
/// machines and CI runners without hardcoding a developer home path.
String? findMaterialFontsDir() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    final candidate = Directory('$envRoot/bin/cache/artifacts/material_fonts');
    if (candidate.existsSync()) return candidate.path;
  }

  // `flutter_tester` runs from `<flutter>/bin/cache/artifacts/engine/<os>/`
  // or `<flutter>/bin/cache/dart-sdk/bin/dart`, so walking ancestors finds
  // `material_fonts` on both local SDK installs and CI runners.
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final suffix in const [
      'material_fonts',
      'artifacts/material_fonts',
      'bin/cache/artifacts/material_fonts',
    ]) {
      final candidate = Directory('${dir.path}/$suffix');
      if (candidate.existsSync()) return candidate.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

Future<void> loadToolFonts({bool includeRoboto = true}) async {
  final materialDir = findMaterialFontsDir();
  if (includeRoboto && materialDir != null) {
    final loader = FontLoader('Roboto');
    for (final f in const ['Regular', 'Medium', 'Bold']) {
      final file = File('$materialDir/Roboto-$f.ttf');
      if (file.existsSync()) {
        final bytes = file.readAsBytesSync();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
    }
    await loader.load();
  }

  for (final entry in {
    'Hanken': [400, 500, 600, 700].map((w) => 'HankenGrotesk-$w.ttf'),
    'InstrumentSerif': const [
      'InstrumentSerif-Regular.ttf',
      'InstrumentSerif-Italic.ttf',
    ],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final f in entry.value) {
      final bytes = File('assets/fonts/$f').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  if (materialDir != null) {
    final iconFile = File('$materialDir/MaterialIcons-Regular.otf');
    if (iconFile.existsSync()) {
      final icons = FontLoader('MaterialIcons');
      final bytes = iconFile.readAsBytesSync();
      icons.addFont(Future.value(ByteData.view(bytes.buffer)));
      await icons.load();
    }
  }
}
