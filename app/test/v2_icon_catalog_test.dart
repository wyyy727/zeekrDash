// P3 acceptance: the full xcassets catalogue is shipped, every asset is
// registered in V2Icons.catalog, and every SVG parses under flutter_svg 2.6.

import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeekr_dash/theme/tokens.dart';
import 'package:zeekr_dash/widgets/v2_icon.dart';

void main() {
  test('V2Icons.catalog matches the icons on disk (no missing icons)', () {
    final Set<String> onDisk = Directory('assets/icons')
        .listSync()
        .whereType<File>()
        .where((File f) => f.path.endsWith('.svg'))
        .map((File f) => f.path.replaceAll(r'\', '/'))
        .toSet();
    final Set<String> inCatalog = V2Icons.catalog.toSet();
    expect(inCatalog.length, V2Icons.catalog.length, reason: 'no duplicates');
    expect(
      inCatalog.difference(onDisk),
      isEmpty,
      reason: 'catalog points to a missing file',
    );
    expect(
      onDisk.difference(inCatalog),
      isEmpty,
      reason: 'unregistered icon asset',
    );
    expect(inCatalog.length, 64);
  });

  test('V2Icons.byName resolves bare names and rejects unknown names', () {
    expect(V2Icons.byName('tab-dashboard'), V2Icons.tabDashboard);
    expect(V2Icons.byName(V2Icons.ctrlClimate), V2Icons.ctrlClimate);
    expect(V2Icons.nameOf(V2Icons.ctrlClimate), 'ctrl-climate');
    expect(() => V2Icons.byName('does-not-exist'), throwsArgumentError);
  });

  testWidgets('all 64 catalogue SVGs parse and render', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(
            children: <Widget>[
              for (final String asset in V2Icons.catalog)
                V2Icon(asset, size: 24, color: V2Color.accent),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(SvgPicture), findsNWidgets(V2Icons.catalog.length));
  });

  testWidgets('all 64 catalogue SVGs decode to a real non-empty picture', (
    WidgetTester tester,
  ) async {
    // Counting SvgPicture widgets only proves the loader was constructed.
    // Decode every asset through flutter_svg's real vector-graphics loader and
    // require a non-empty PictureInfo — a broken path or malformed SVG fails
    // here instead of silently rendering a placeholder.
    await tester.runAsync(() async {
      for (final String asset in V2Icons.catalog) {
        final PictureInfo info = await vg.loadPicture(
          SvgAssetLoader(asset),
          null,
        );
        expect(info.size.width, greaterThan(0), reason: 'decode $asset');
        expect(info.size.height, greaterThan(0), reason: 'decode $asset');
        info.picture.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });

  test('P0.5 Spike specimen contract is preserved', () {
    expect(V2Icons.all, hasLength(8));
    expect(V2Icons.all, V2Icons.specimens);
  });
}
