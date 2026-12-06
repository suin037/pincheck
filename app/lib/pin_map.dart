import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'map_config.dart';
import 'models.dart';

class PinMap extends StatefulWidget {
  const PinMap({
    super.key,
    required this.pins,
    this.onPinTap,
    this.onMapTap,
    this.bottomPadding = 0,
    this.topPadding = 0,
  });

  final List<Pin> pins;
  final ValueChanged<Pin>? onPinTap;
  final VoidCallback? onMapTap;
  // 아래 시트와 위쪽 바에 가려지지 않게 지도 여백을 줌
  final double bottomPadding;
  final double topPadding;

  @override
  State<PinMap> createState() => PinMapState();
}

// 웹 지도는 기본 핀 색 지정(defaultMarkerWithHue)이 안 먹어서 상태별 핀 그림을 씀
const _pinFiles = {
  Verdict.unchecked: 'unchecked',
  Verdict.ok: 'valid',
  Verdict.issue: 'closed',
  Verdict.unknown: 'unknown',
};

class PinMapState extends State<PinMap> {
  GoogleMapController? _controller;
  Map<Verdict, BitmapDescriptor> _icons = {};

  @override
  void initState() {
    super.initState();
    _loadIcons();
  }

  Future<void> _loadIcons() async {
    final icons = <Verdict, BitmapDescriptor>{};
    for (final e in _pinFiles.entries) {
      icons[e.key] = await BitmapDescriptor.asset(
        const ImageConfiguration(),
        'assets/pins/${e.value}.png',
        width: 30,
      );
    }
    if (mounted) setState(() => _icons = icons);
  }

  List<Pin> get _placed => widget.pins.where((p) => p.hasPosition).toList();

  @override
  void didUpdateWidget(PinMap old) {
    super.didUpdateWidget(old);
    if (old.pins.length != widget.pins.length) _fitAll();
  }

  // 친구가 새로 담은 곳처럼 한 곳을 가운데에 보여 줄 때
  Future<void> focus(Pin p) async {
    if (!p.hasPosition) return;
    await _controller?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.lat!, p.lng!), 14));
  }

  // 저장한 곳이 모두 보이게 지도 범위를 맞춤
  Future<void> _fitAll() async {
    final c = _controller;
    final placed = _placed;
    if (c == null || placed.isEmpty) return;
    if (placed.length == 1) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(LatLng(placed[0].lat!, placed[0].lng!), 14));
      return;
    }
    final lats = placed.map((p) => p.lat!);
    final lngs = placed.map((p) => p.lng!);
    final bounds = LatLngBounds(
      southwest: LatLng(lats.reduce((a, b) => a < b ? a : b), lngs.reduce((a, b) => a < b ? a : b)),
      northeast: LatLng(lats.reduce((a, b) => a > b ? a : b), lngs.reduce((a, b) => a > b ? a : b)),
    );
    await c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 56));
  }

  @override
  Widget build(BuildContext context) {
    if (!mapsReady) {
      return Container(
        color: const Color(0xFFE6EEF7),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: const Text(
          '지도 키가 없어서 지도를 표시하지 못했어요.\n'
          '실행할 때 --dart-define=MAPS_KEY=... 를 넣어 주세요.',
          textAlign: TextAlign.center,
        ),
      );
    }

    final placed = _placed;
    final start = placed.isEmpty
        ? const CameraPosition(target: LatLng(35.0, 135.0), zoom: 4.5)
        : CameraPosition(target: LatLng(placed[0].lat!, placed[0].lng!), zoom: 12);

    return GoogleMap(
      initialCameraPosition: start,
      padding: EdgeInsets.only(top: widget.topPadding, bottom: widget.bottomPadding),
      zoomControlsEnabled: false,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      markers: {
        for (final p in placed)
          Marker(
            markerId: MarkerId(p.id),
            position: LatLng(p.lat!, p.lng!),
            icon: _icons[p.verdict] ?? BitmapDescriptor.defaultMarker,
            onTap: () => widget.onPinTap?.call(p),
          ),
      },
      onTap: (_) => widget.onMapTap?.call(),
      onMapCreated: (c) {
        _controller = c;
        // 지도가 화면에 자리 잡은 뒤에 범위를 맞춰야 웹에서 오류가 안 남
        Future.delayed(const Duration(milliseconds: 300), _fitAll);
      },
    );
  }
}
