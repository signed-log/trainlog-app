/// The MapLibre-style vector tile sources used by every map surface, via
/// the `flutter_map_vector_tiles` package.
///
/// The hosts are pinned here, once, for the whole app. The tiles are served
/// by OpenFreeMap's public instance: no API key is required, and it serves
/// the MapLibre style JSON (light `liberty` and dark `dark`) directly at
/// these URLs.
library;

/// The light map style: OpenFreeMap's `liberty`.
const String kVtLightStyleUrl = 'https://tiles.openfreemap.org/styles/liberty';

/// The dark map style: OpenFreeMap's `dark`.
const String kVtDarkStyleUrl = 'https://tiles.openfreemap.org/styles/dark';

/// The attribution shown on every vector tile surface, required by
/// OpenFreeMap for non-MapLibre clients (it credits the underlying
/// OpenMapTiles and OpenStreetMap data).
const String kVtAttribution =
    '© OpenFreeMap · © OpenMapTiles · © OpenStreetMap contributors';

/// Where the attribution links, so users can read the full credits.
const String kVtAttributionUrl = 'https://openfreemap.org/';