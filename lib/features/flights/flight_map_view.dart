import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/time_format.dart';
import '../../geo/great_circle.dart';
import '../../geo/h3_location_service.dart';
import '../auth/auth_controller.dart';
import 'flight_gamification.dart';
import 'flight_models.dart';
import 'loft_controller.dart';
import 'weather_wind_service.dart';

/// Live map screen connected to the authenticated Supabase session.
class FlightMapView extends ConsumerWidget {
  const FlightMapView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loft = ref.watch(loftControllerProvider);
    final ctrl = ref.read(loftControllerProvider.notifier);
    final myUserId = ref.watch(authControllerProvider).userId;
    final contactNames = {
      for (final c in loft.contacts) c.id: '@${c.username}',
    };

    return FlightMapCanvas(
      myLocation: loft.myLocation,
      flights: loft.flights,
      nowUtc: loft.nowUtc,
      myUserId: myUserId,
      contactNames: contactNames,
      windByFlightId: loft.windByFlightId,
      isSyncingLocation: loft.isSyncingLocation,
      errorMessage: loft.errorMessage,
      onSyncGps: ctrl.syncForegroundLocation,
    );
  }
}

/// Reusable map canvas rendering approximate neighborhood hexagons, great-circle
/// flight paths, animated pigeon markers, Open-Meteo wind info, and flight cards.
class FlightMapCanvas extends StatefulWidget {
  const FlightMapCanvas({
    super.key,
    required this.myLocation,
    required this.flights,
    required this.nowUtc,
    required this.myUserId,
    required this.contactNames,
    required this.windByFlightId,
    required this.isSyncingLocation,
    this.onSelectCity,
    this.onSyncGps,
    this.errorMessage,
  });

  final SnappedLocation? myLocation;
  final List<FlightRecord> flights;
  final DateTime nowUtc;
  final String? myUserId;
  final Map<String, String> contactNames;
  final Map<String, WindCondition> windByFlightId;
  final bool isSyncingLocation;
  final Future<SnappedLocation?> Function()? onSyncGps;
  final Future<void> Function(CoarseCityPreset preset)? onSelectCity;
  final String? errorMessage;

  @override
  State<FlightMapCanvas> createState() => _FlightMapCanvasState();
}

class _FlightMapCanvasState extends State<FlightMapCanvas>
    with TickerProviderStateMixin {
  static const double _hexagonZoom = 15.0;
  static const double _worldFallbackZoom = 3.0;
  static const Duration _cameraAnimDuration = Duration(milliseconds: 550);

  final MapController _mapController = MapController();
  AnimationController? _cameraAnimController;
  bool _mapReady = false;

  @override
  void dispose() {
    _cameraAnimController?.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant FlightMapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldActive = _activeFlightsFor(oldWidget.flights, oldWidget.nowUtc);
    final newActive = _activeFlightsFor(widget.flights, widget.nowUtc);
    final activeFlightsChanged =
        _flightSignature(oldActive) != _flightSignature(newActive);
    final locationJustLoaded =
        oldWidget.myLocation == null && widget.myLocation != null;

    if (activeFlightsChanged || locationJustLoaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_mapReady) return;
        if (newActive.isNotEmpty) {
          _fitActiveFlights(newActive);
        } else if (widget.myLocation != null) {
          _animateCameraTo(widget.myLocation!.center, _hexagonZoom);
        }
      });
    }
  }

  List<FlightRecord> _activeFlightsFor(
    List<FlightRecord> flights,
    DateTime nowUtc,
  ) =>
      flights.where((f) => !f.isLandedAt(nowUtc)).toList(growable: false);

  String _flightSignature(List<FlightRecord> flights) =>
      flights.map((f) => f.id).join(',');

  CameraFit? _buildFlightsCameraFit(List<FlightRecord> activeFlights) {
    if (activeFlights.isEmpty) return null;

    final points = <LatLng>[
      if (widget.myLocation != null) widget.myLocation!.center,
      for (final flight in activeFlights)
        ...GreatCircle.buildArc(
          flight.origin,
          flight.destination,
          segments: 12,
        ),
    ];
    if (points.isEmpty) return null;

    return CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.fromLTRB(48, 96, 48, 180),
      maxZoom: _hexagonZoom,
    );
  }

  CameraFit _buildFlightCameraFit(FlightRecord flight) {
    final points = GreatCircle.buildArc(
      flight.origin,
      flight.destination,
      segments: 24,
    );
    return CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(points),
      padding: const EdgeInsets.fromLTRB(48, 96, 48, 160),
      maxZoom: _hexagonZoom,
    );
  }

  void _fitActiveFlights([List<FlightRecord>? precomputed]) {
    final activeFlights =
        precomputed ?? _activeFlightsFor(widget.flights, widget.nowUtc);
    final fit = _buildFlightsCameraFit(activeFlights);
    if (fit != null) {
      _animateToCameraFit(fit);
    }
  }

  void _fitFlight(FlightRecord flight) {
    _animateToCameraFit(_buildFlightCameraFit(flight));
  }

  void _animateToCameraFit(CameraFit fit) {
    if (!mounted || !_mapReady) return;
    final target = fit.fit(_mapController.camera);
    _animateCameraTo(target.center, target.zoom);
  }

  void _animateCameraTo(LatLng destCenter, double destZoom) {
    if (!mounted || !_mapReady) return;

    final startCenter = _mapController.camera.center;
    final startZoom = _mapController.camera.zoom;

    if ((startCenter.latitude - destCenter.latitude).abs() < 1e-6 &&
        (startCenter.longitude - destCenter.longitude).abs() < 1e-6 &&
        (startZoom - destZoom).abs() < 1e-3) {
      return;
    }

    _cameraAnimController?.stop();
    _cameraAnimController?.dispose();

    final controller = AnimationController(
      duration: _cameraAnimDuration,
      vsync: this,
    );
    _cameraAnimController = controller;

    final curve = CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOutCubic,
    );
    final latTween = Tween<double>(
      begin: startCenter.latitude,
      end: destCenter.latitude,
    );
    final lngTween = Tween<double>(
      begin: startCenter.longitude,
      end: destCenter.longitude,
    );
    final zoomTween = Tween<double>(
      begin: startZoom,
      end: destZoom,
    );

    controller.addListener(() {
      if (!mounted || !_mapReady) return;
      _mapController.move(
        LatLng(latTween.evaluate(curve), lngTween.evaluate(curve)),
        zoomTween.evaluate(curve),
      );
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (_cameraAnimController == controller) {
          _cameraAnimController = null;
        }
        controller.dispose();
      }
    });

    controller.forward();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final center =
        widget.myLocation?.center ?? const LatLng(48.8566, 2.3522);
    final activeFlights = _activeFlightsFor(widget.flights, widget.nowUtc);
    final initialFit = _buildFlightsCameraFit(activeFlights);

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: center,
            initialZoom:
                widget.myLocation != null ? _hexagonZoom : _worldFallbackZoom,
            initialCameraFit: initialFit,
            minZoom: 2.0,
            maxZoom: 17.0,
            onMapReady: () => _mapReady = true,
          ),
          children: [
            TileLayer(
              urlTemplate: AppConfig.mapTileUrl,
              userAgentPackageName: 'dev.loftpost.loftpost',
              maxNativeZoom: 19,
            ),
            if (widget.myLocation != null &&
                widget.myLocation!.boundary.length >= 3)
              PolygonLayer(
                polygons: [
                  Polygon(
                    points: widget.myLocation!.boundary,
                    color: scheme.secondary.withValues(alpha: 0.22),
                    borderColor: scheme.secondary,
                    borderStrokeWidth: 2,
                  ),
                ],
              ),
            if (widget.flights.isNotEmpty)
              PolylineLayer(
                polylines: [
                  for (final flight in widget.flights)
                    Polyline(
                      points: GreatCircle.buildArc(
                        flight.origin,
                        flight.destination,
                        segments: 40,
                      ),
                      color: flight.isLandedAt(widget.nowUtc)
                          ? scheme.secondary.withValues(alpha: 0.28)
                          : scheme.primary.withValues(alpha: 0.88),
                      strokeWidth:
                          flight.isLandedAt(widget.nowUtc) ? 1.5 : 3.0,
                    ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (widget.myLocation != null)
                  Marker(
                    point: widget.myLocation!.center,
                    width: 36,
                    height: 36,
                    child: Tooltip(
                      message: 'Your approximate neighborhood',
                      child: Container(
                        decoration: BoxDecoration(
                          color: scheme.secondary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.of(context).borderSketch,
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          Icons.home_rounded,
                          size: 18,
                          color: scheme.onSecondary,
                        ),
                      ),
                    ),
                  ),
                for (final flight in activeFlights) ...[
                  Marker(
                    point: flight.destination,
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.primary, width: 1.5),
                      ),
                      child: Icon(
                        Icons.flag_rounded,
                        size: 13,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  Marker(
                    point: flight.positionAt(widget.nowUtc),
                    width: 42,
                    height: 42,
                    child: GestureDetector(
                      onTap: () => _fitFlight(flight),
                      child: _PigeonMarker(
                        bearingDegrees: flight.bearingAt(widget.nowUtc),
                        isOutgoing: flight.senderId == widget.myUserId,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            ExpandableAttributionLayer(
              expandedBuilder: (context) =>
                  const Text('OpenStreetMap contributors'),
            ),
          ],
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: _LocationStatusBar(
            myLocation: widget.myLocation,
            isSyncing: widget.isSyncingLocation,
            errorMessage: widget.errorMessage,
            onSyncGps: widget.onSyncGps == null
                ? null
                : () async {
                    final snapped = await widget.onSyncGps!();
                    if (snapped != null && mounted && _mapReady) {
                      if (_activeFlightsFor(widget.flights, widget.nowUtc)
                          .isEmpty) {
                        _animateCameraTo(snapped.center, _hexagonZoom);
                      } else {
                        _fitActiveFlights();
                      }
                    }
                  },
            onSelectCity: widget.onSelectCity == null
                ? null
                : (preset) async {
                    await widget.onSelectCity!(preset);
                    if (!mounted || !_mapReady) return;
                    if (_activeFlightsFor(widget.flights, widget.nowUtc)
                        .isEmpty) {
                      _animateCameraTo(
                        LatLng(preset.lat, preset.lng),
                        _hexagonZoom,
                      );
                    } else {
                      _fitActiveFlights();
                    }
                  },
          ),
        ),
        if (activeFlights.isNotEmpty)
          Positioned(
            left: 12,
            right: 12,
            bottom: 16,
            child: _ActiveFlightsDeck(
              flights: activeFlights,
              nowUtc: widget.nowUtc,
              myUserId: widget.myUserId,
              contactNames: widget.contactNames,
              windByFlightId: widget.windByFlightId,
              onFocusFlight: _fitFlight,
            ),
          ),
      ],
    );
  }
}

class _PigeonMarker extends StatelessWidget {
  const _PigeonMarker({
    required this.bearingDegrees,
    required this.isOutgoing,
  });

  final double bearingDegrees;
  final bool isOutgoing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isOutgoing ? scheme.primary : scheme.secondary;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.of(context).mapHudOverlay,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
        boxShadow: AppShadows.hardOffsetSmall(context),
      ),
      child: Transform.rotate(
        angle: bearingDegrees * math.pi / 180.0,
        child: Icon(
          Icons.navigation_rounded,
          color: color,
          size: 20,
        ),
      ),
    );
  }
}

class _LocationStatusBar extends StatelessWidget {
  const _LocationStatusBar({
    required this.myLocation,
    required this.isSyncing,
    this.onSelectCity,
    this.onSyncGps,
    this.errorMessage,
  });

  final SnappedLocation? myLocation;
  final bool isSyncing;
  final VoidCallback? onSyncGps;
  final ValueChanged<CoarseCityPreset>? onSelectCity;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasCell = myLocation != null;

    return Card(
      color: AppColors.of(context).mapHudOverlay,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  hasCell ? Icons.place_outlined : Icons.location_off_outlined,
                  color: hasCell ? scheme.secondary : scheme.primary,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasCell
                        ? 'Your area is active'
                        : 'Share your area to send pigeons',
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isSyncing)
                  const Padding(
                    padding: EdgeInsets.all(6),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else ...[
                  if (onSyncGps != null)
                    TextButton.icon(
                      onPressed: onSyncGps,
                      icon: const Icon(Icons.my_location, size: 16),
                      label: Text(hasCell ? 'Update' : 'Set area'),
                    ),
                  if (onSelectCity != null)
                    PopupMenuButton<CoarseCityPreset>(
                      tooltip: 'Choose a city',
                      icon: const Icon(Icons.public, size: 18),
                      onSelected: onSelectCity,
                      itemBuilder: (_) => [
                        for (final city in kFallbackCityPresets)
                          PopupMenuItem(
                            value: city,
                            child: Text(city.name),
                          ),
                      ],
                    ),
                ],
              ],
            ),
            if (errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  errorMessage!,
                  style: AppTypography.errorSmall(scheme),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActiveFlightsDeck extends StatelessWidget {
  const _ActiveFlightsDeck({
    required this.flights,
    required this.nowUtc,
    required this.myUserId,
    required this.contactNames,
    required this.windByFlightId,
    required this.onFocusFlight,
  });

  final List<FlightRecord> flights;
  final DateTime nowUtc;
  final String? myUserId;
  final Map<String, String> contactNames;
  final Map<String, WindCondition> windByFlightId;
  final ValueChanged<FlightRecord> onFocusFlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: flights.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final flight = flights[index];
          final isOutgoing = flight.senderId == myUserId;
          final peerId = isOutgoing ? flight.recipientId : flight.senderId;
          final peerName = contactNames[peerId] ?? 'friend';
          final progress = flight.progressAt(nowUtc);
          final remaining = flight.remainingAt(nowUtc);
          final km = (flight.distanceMeters / 1000.0).toStringAsFixed(0);
          final flavor = FlightStatusFlavor.describe(
            flightId: flight.id,
            progress: progress,
            landed: false,
          );
          final wind = windByFlightId[flight.id];

          return SizedBox(
            width: 280,
            child: Card(
              color: AppColors.of(context).mapDeckOverlay,
              child: InkWell(
                borderRadius: AppRadii.card,
                onTap: () => onFocusFlight(flight),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isOutgoing
                                ? Icons.flight_takeoff
                                : Icons.flight_land,
                            size: 16,
                            color: isOutgoing
                                ? scheme.primary
                                : scheme.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isOutgoing ? 'To $peerName' : 'From $peerName',
                              style: Theme.of(context).textTheme.labelLarge,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${EuTimeFormat.formatDuration(remaining)} · ${EuTimeFormat.formatTime(flight.deliverAt)}',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(color: scheme.primary),
                          ),
                        ],
                      ),
                      LinearProgressIndicator(value: progress),
                      Text(
                        '$flavor • $km km',
                        style: AppTypography.secondaryBodySmall(context),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (wind != null)
                        Text(
                          'Wind: ${wind.summary}',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: scheme.secondary),
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
