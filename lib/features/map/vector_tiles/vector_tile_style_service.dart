import 'package:flutter/material.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    as vt;

import 'vector_tile_style.dart';

/// A reader resolves a style URL into a parsed, renderable [vt.Style].
typedef VectorTileStyleReader = Future<vt.Style> Function(String uri);

/// The default reader: the package's [vt.StyleReader] fetches the URI (an
/// OpenFreeMap style endpoint), parses the style JSON and pulls the TileJSON,
/// sprites and glyphs it references.
Future<vt.Style> _defaultReader(String uri) => vt.StyleReader(uri: uri).read();

/// Owns the app's MapLibre-style vector tile [vt.Style]s so every map surface
/// shares one fetch, one sprite set and one glyph set per theme, and so widget
/// tests can inject pre-loaded fake styles instead of hitting the network.
///
/// The service is app-lifetime: it is registered in the root `MultiProvider`
/// and disposed there (via `Provider.dispose`). Individual maps must **not**
/// dispose the style they render — this service owns every [vt.Style] it
/// produces.
class VectorTileStyleService {
  VectorTileStyleService({
    VectorTileStyleReader? reader,
    this.brightness,
  }) : _reader = reader ?? _defaultReader;

  final VectorTileStyleReader _reader;

  /// Resolves `ThemeMode.system` to a concrete brightness in [styleFor].
  /// The widgets resolve the brightness from their own themed context and call
  /// [styleForBrightness] directly, so this is only used by [styleFor] and by
  /// tests.
  final Brightness Function()? brightness;

  /// Styles already fetched, keyed by style URL.
  final Map<String, vt.Style> _cache = {};

  /// Styles currently being fetched, keyed by style URL, so concurrent callers
  /// of the same URL share one request.
  final Map<String, Future<vt.Style>> _inFlight = {};

  int _fetchCount = 0;

  /// The style already loaded for [brightness], or null when that theme has
  /// not been fetched yet. Synchronous, so a surface can seed its tiles with
  /// the cached style on a light↔dark switch and avoid a blank flash while the
  /// (already-loaded) style is re-served.
  vt.Style? cachedStyleFor(Brightness brightness) =>
      _cache[_urlFor(brightness)];

  /// How many times a style URL was handed to the reader (successes and
  /// failures), for tests. Distinct themes are separate fetches; a cached or
  /// in-flight URL is not re-fetched.
  @visibleForTesting
  int get fetchCount => _fetchCount;

  String _urlFor(Brightness brightness) =>
      brightness == Brightness.dark ? kVtDarkStyleUrl : kVtLightStyleUrl;

  /// Returns the style for [mode], resolving `ThemeMode.system` through
  /// [brightness] (which defaults to light). Cached styles are reused.
  Future<vt.Style> styleFor(ThemeMode mode) {
    final resolved = switch (mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => brightness?.call() ?? Brightness.light,
    };
    return styleForBrightness(resolved);
  }

  /// Returns the style for a concrete [Brightness]: the OpenFreeMap `liberty`
  /// style for light, `dark` for dark. Reuses already-loaded styles and
  /// memoizes in-flight requests so concurrent callers get the same instance.
  Future<vt.Style> styleForBrightness(Brightness brightness) async {
    final url = _urlFor(brightness);

    final cached = _cache[url];
    if (cached != null) return cached;

    final pending = _inFlight[url];
    if (pending != null) return pending;

    _fetchCount++;
    final future = _reader(url);
    _inFlight[url] = future;
    try {
      final style = await future;
      _cache[url] = style;
      return style;
    } finally {
      // On failure this leaves nothing cached and the request no longer
      // in-flight, so a later call retries.
      _inFlight.remove(url)?.ignore();
    }
  }

  /// Disposes every cached [vt.Style] exactly once and clears the cache.
  /// Idempotent: calling it again, or fetching after it, is safe — later
  /// styles are owned afresh by the service.
  Future<void> dispose() async {
    final styles = _cache.values.toList();
    _cache.clear();
    for (final style in styles) {
      style.dispose();
    }
  }
}