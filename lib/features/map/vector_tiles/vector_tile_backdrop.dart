import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart'
    as vt;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:trainlog_app/features/map/vector_tiles/vector_tile_style.dart';
import 'package:trainlog_app/features/map/vector_tiles/vector_tile_style_service.dart';
import 'package:trainlog_app/ui/adaptive/map_theme.dart';

/// The vector tile backdrop shared by every map surface: loads the app's
/// shared [vt.Style] (from the [VectorTileStyleService]) for the current map
/// brightness and renders a [vt.VectorTileLayer] under the surface's own
/// markers, polylines and controls, with the native flutter_map attribution
/// above it.
///
/// It owns nothing the service owns: the [vt.Style] is fetched and disposed by
/// the [VectorTileStyleService], never by this widget. On a failed or
/// still-pending style fetch it renders a neutral background, mirroring the
/// old empty-tile tolerance, so the map never crashes.
class VectorTileBackdrop extends StatefulWidget {
  const VectorTileBackdrop({super.key});

  @override
  State<VectorTileBackdrop> createState() => _VectorTileBackdropState();
}

class _VectorTileBackdropState extends State<VectorTileBackdrop> {
  VectorTileStyleService? _service;
  Brightness? _brightness;
  vt.Style? _style;

  @override
  Widget build(BuildContext context) {
    // Resolved in build (mapBrightness uses context.select, which is only
    // valid inside build). When the theme flips to a brightness we do not
    // already show, seed with the cached style — so a light↔dark switch shows
    // the other theme's tiles immediately instead of flashing the neutral
    // background — and load the (already-cached) style.
    final service = context.read<VectorTileStyleService>();
    final brightness = mapBrightness(context);
    if (!identical(service, _service) || brightness != _brightness) {
      _service = service;
      _brightness = brightness;
      _style = service.cachedStyleFor(brightness);
      _load();
    }

    final style = _style;
    if (style == null) {
      return SizedBox.expand(
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      );
    }
    return Stack(
      children: [
        vt.VectorTileLayer(
          theme: style.theme,
          tileProviders: style.providers,
          rasterSources: style.rasterSources,
          sprites: style.sprites,
          glyphs: style.glyphs,
        ),
        SimpleAttributionLayer.singleLink(
          text: kVtAttribution,
          onTap: _openAttribution,
        ),
      ],
    );
  }

  Future<void> _load() async {
    final service = _service;
    final brightness = _brightness;
    if (service == null || brightness == null) return;
    final style = await service.styleForBrightness(brightness);
    if (!mounted) return;
    // Ignore a stale load (theme flipped while this was in flight).
    if (!identical(service, _service) || brightness != _brightness) return;
    setState(() => _style = style);
  }
}

/// Opens OpenFreeMap's credits page, which credits OpenMapTiles and
/// OpenStreetMap contributors.
void _openAttribution() => launchUrl(
  Uri.parse(kVtAttributionUrl),
  mode: LaunchMode.externalApplication,
);