import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    as vt;
import 'package:trainlog_app/features/map/vector_tiles/vector_tile_style_service.dart';

/// A lightweight [vt.Style] with an empty theme and no providers, sufficient
/// for rendering a [vt.VectorTileLayer] in widget tests (it paints nothing but
/// does not touch the network or spawn decoders).
vt.Style emptyVectorStyle() => vt.Style(
  theme: const vt.Theme(id: 'test', layers: []),
  providers: const vt.TileProviders({}),
);

/// A [VectorTileStyleService] whose reader returns [emptyVectorStyle] for any
/// URL, so widget tests render the vector backdrop without the network.
VectorTileStyleService fakeVectorTileStyleService() =>
    VectorTileStyleService(reader: (_) async => emptyVectorStyle());