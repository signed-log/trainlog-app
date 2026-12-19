import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    as vt;
import 'package:trainlog_app/features/map/vector_tiles/vector_tile_style.dart';
import 'package:trainlog_app/features/map/vector_tiles/vector_tile_style_service.dart';

/// A lightweight [vt.Style] that records when it is disposed, so the service
/// tests can assert single-dispose semantics. Empty theme and providers are
/// enough for identity tests and for the fake-style injection used by the
/// widget tests in Tasks 3-4.
class _FakeStyle extends vt.Style {
  _FakeStyle()
      : super(
          theme: const vt.Theme(id: 'test', layers: []),
          providers: const vt.TileProviders({}),
        );

  int disposeCount = 0;

  @override
  void dispose() {
    disposeCount++;
    super.dispose();
  }
}

/// A fake `StyleReader` that records the URLs it was asked for and returns a
/// [_FakeStyle], or throws when [shouldThrow] is set (to test error paths).
class _FakeReader {
  final urls = <String>[];
  bool shouldThrow = false;
  final _styles = <_FakeStyle>[];

  _FakeStyle get lastStyle => _styles.last;

  Future<vt.Style> call(String uri) async {
    urls.add(uri);
    if (shouldThrow) throw Exception('fake fetch failed');
    final style = _FakeStyle();
    _styles.add(style);
    return style;
  }
}

void main() {
  group('VectorTileStyleService', () {
    test('returns the same Style instance for concurrent calls', () async {
      final reader = _FakeReader();
      final service = VectorTileStyleService(reader: reader.call);

      final a = service.styleFor(ThemeMode.light);
      final b = service.styleFor(ThemeMode.light);
      final sa = await a;
      final sb = await b;

      expect(identical(sa, sb), isTrue);
      expect(service.fetchCount, 1);
      expect(reader.urls, [kVtLightStyleUrl]);
    });

    test('dark and light load different URLs', () async {
      final reader = _FakeReader();
      final service = VectorTileStyleService(reader: reader.call);

      await service.styleFor(ThemeMode.light);
      await service.styleFor(ThemeMode.dark);

      expect(reader.urls, [kVtLightStyleUrl, kVtDarkStyleUrl]);
      expect(service.fetchCount, 2);
    });

    test('system resolves through the injected brightness', () async {
      final reader = _FakeReader();
      final service = VectorTileStyleService(
        reader: reader.call,
        brightness: () => Brightness.dark,
      );

      await service.styleFor(ThemeMode.system);

      expect(reader.urls, [kVtDarkStyleUrl]);
    });

    test('dispose is idempotent and single', () async {
      final reader = _FakeReader();
      final service = VectorTileStyleService(reader: reader.call);

      await service.styleFor(ThemeMode.light);
      final style = reader.lastStyle;

      await service.dispose();
      await service.dispose();

      expect(style.disposeCount, 1);

      // A subsequent fetch after dispose returns a fresh style.
      final fresh = await service.styleFor(ThemeMode.light);
      expect(identical(fresh, style), isFalse);
      expect(service.fetchCount, 2);
    });

    test('a failed fetch surfaces the error and allows retry', () async {
      final reader = _FakeReader();
      final service = VectorTileStyleService(reader: reader.call);
      reader.shouldThrow = true;

      await expectLater(service.styleFor(ThemeMode.light), throwsException);
      expect(service.fetchCount, 1);

      // The failure is not cached: a retry fetches again.
      reader.shouldThrow = false;
      final style = await service.styleFor(ThemeMode.light);
      expect(style, isNotNull);
      expect(service.fetchCount, 2);
    });
  });
}