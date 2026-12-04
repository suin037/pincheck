import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'map_config.dart';
import 'models.dart';

class PinMap extends StatefulWidget {
  const PinMap({super.key, required this.pins});

  final List<Pin> pins;

  @override
  State<PinMap> createState() => _PinMapState();
}

// 웹 지도는 기본 핀 색 지정(defaultMarkerWithHue)이 안 먹어서 상태별 핀 그림을 씀
const _pinFiles = <String?, String>{
  null: 'unchecked',
  '유효': 'valid',
  '변경': 'changed',
  '종료': 'closed',
  '확인 불가': 'unknown',
};

class _PinMapState extends State<PinMap> {
  GoogleMapController? _controller;
  Map<String?, BitmapDescriptor> _icons = {};

  @override
  void initState() {
    super.initState();
    _loadIcons();
  }

  Future<void> _loadIcons() async {
    final icons = <String?, BitmapDescriptor>{};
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
    await c.animateCamera(CameraUpdate.newLatLngBounds(bounds, 48));
  }

  @override
  Widget build(BuildContext context) {
    if (!mapsReady) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '지도 키가 없어서 지도를 표시하지 못했어요.\n'
            '실행할 때 --dart-define=MAPS_KEY=... 를 넣어 주세요.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final placed = _placed;
    final start = placed.isEmpty
        ? const CameraPosition(target: LatLng(35.0, 135.0), zoom: 4.5)
        : CameraPosition(target: LatLng(placed[0].lat!, placed[0].lng!), zoom: 12);

    return GoogleMap(
      initialCameraPosition: start,
      markers: {
        for (final p in placed)
          Marker(
            markerId: MarkerId(p.id),
            position: LatLng(p.lat!, p.lng!),
            icon: _icons[p.checkStatus] ?? BitmapDescriptor.defaultMarker,
            infoWindow: InfoWindow(
              title: p.checkStatus == null ? p.name : '${p.name} · ${p.checkStatus}',
              snippet: p.reasons.join(', '),
            ),
          ),
      },
      onMapCreated: (c) {
        _controller = c;
        // 지도가 화면에 자리 잡은 뒤에 범위를 맞춰야 웹에서 오류가 안 남
        Future.delayed(const Duration(milliseconds: 300), _fitAll);
      },
    );
  }
}
