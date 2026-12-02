import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:giessen_app/funktionen/fn_allgemein.dart';
import 'package:giessen_app/funktionen/offline_sync_service.dart';
import 'package:giessen_app/mobil/massnahmen_fotos_widget.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';

class MobileKarteView extends StatefulWidget {
  final int selectedKW;
  final String? selectedKFZ;
  final VoidCallback? onOfflineVorgangGespeichert;

  const MobileKarteView({
    super.key,
    required this.selectedKW,
    this.selectedKFZ,
    this.onOfflineVorgangGespeichert,
  });

  @override
  State<MobileKarteView> createState() => _MobileKarteViewState();
}

class _MobileKarteViewState extends State<MobileKarteView> {
  final MapController _mapController = MapController();
  List<dynamic> _alleAusfuehrungen = [];
  List<dynamic> _gefilterteAusfuehrungen = [];
  bool _isLoading = false;
  int _mapMode = 0;

  @override
  void initState() {
    super.initState();
    _ladeAusfuehrungen();
  }

  @override
  void didUpdateWidget(MobileKarteView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedKW != widget.selectedKW) {
      _ladeAusfuehrungen();
    } else if (oldWidget.selectedKFZ != widget.selectedKFZ) {
      _filterAnwenden();
    }
  }

  Future<void> _ladeAusfuehrungen() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final daten = await GiesAppLogik.ladeAusfuehrungenProKW(
        widget.selectedKW,
      );
      if (mounted) {
        setState(() {
          _alleAusfuehrungen = daten;
          _isLoading = false;
        });
        _filterAnwenden();
      }
    } catch (e) {
      debugPrint("Kartenfehler beim Laden: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filterAnwenden() {
    final kfz = widget.selectedKFZ;
    List<dynamic> gefiltert;

    if (kfz == null || kfz == "Alle") {
      gefiltert = List.from(_alleAusfuehrungen);
    } else {
      gefiltert = _alleAusfuehrungen
          .where((item) => item['kennzeichen']?.toString() == kfz)
          .toList();
    }

    setState(() => _gefilterteAusfuehrungen = gefiltert);
  }

  Future<void> _updateStatus(dynamic a, bool neuerStatus) async {
    setState(() => _isLoading = true);
    try {
      final online = await OfflineSyncService.istOnline();

      if (online) {
        if (neuerStatus) {
          await GiesAppLogik.erledigenUndPlanen(a, kfz: widget.selectedKFZ);
        } else {
          await GiesAppLogik.resetToLastStatus(a);
        }
      } else {
        await OfflineSyncService.speichereLokal(
          ausfuehrung: a,
          typ: neuerStatus ? 'erledigt' : 'reset',
          kfz: widget.selectedKFZ,
        );
        widget.onOfflineVorgangGespeichert?.call();
      }

      if (mounted) {
        Navigator.pop(context);
        await _ladeAusfuehrungen();
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  online ? Icons.cloud_done : Icons.cloud_off,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  online
                      ? (neuerStatus
                            ? "Erledigt & synchronisiert"
                            : "Zurückgesetzt")
                      : "Offline gespeichert – wird bei Verbindung synchronisiert",
                ),
              ],
            ),
            backgroundColor: online
                ? (neuerStatus ? Colors.green : Colors.orange)
                : Colors.blueGrey,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint("Update Fehler Karte: $e");
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Fehler: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Marker> markers = _gefilterteAusfuehrungen
        .where((a) {
          final ort = a['massnahmen']?['orte'];
          return ort != null &&
              ort['latitude'] != null &&
              ort['longitude'] != null;
        })
        .map((a) {
          final bool done = a['erledigt'] ?? false;
          final ort = a['massnahmen']?['orte'];
          final double lat = double.tryParse(ort['latitude'].toString()) ?? 0.0;
          final double lng =
              double.tryParse(ort['longitude'].toString()) ?? 0.0;

          return Marker(
            point: LatLng(lat, lng),
            width: 45,
            height: 45,
            child: GestureDetector(
              onTap: () => _zeigeDetails(a),
              child: Icon(
                Icons.location_on,
                color: done ? Colors.green : Colors.redAccent,
                size: 40,
                shadows: const [Shadow(color: Colors.black45, blurRadius: 8)],
              ),
            ),
          );
        })
        .toList();

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: const MapOptions(
            initialCenter: LatLng(50.2015, 10.0765),
            initialZoom: 15,
          ),
          children: [
            if (_mapMode == 0)
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.deinefirma.giessapp',
              )
            else ...[
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.deinefirma.giessapp',
              ),
              TileLayer(
                urlTemplate:
                    'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Reference_Overlay/MapServer/tile/{z}/{y}/{x}',
                userAgentPackageName: 'com.deinefirma.giessapp',
              ),
              if (_mapMode == 2)
                Opacity(
                  opacity: 0.50,
                  child: TileLayer(
                    urlTemplate:
                        'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                    userAgentPackageName: 'com.deinefirma.giessapp',
                  ),
                ),
            ],
            MarkerClusterLayerWidget(
              options: MarkerClusterLayerOptions(
                maxClusterRadius: 45,
                size: const Size(40, 40),
                alignment: Alignment.center,
                markers: markers,
                builder: (context, localMarkers) {
                  return Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.blue.withValues(alpha: 0.9),
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Center(
                      child: Text(
                        localMarkers.length.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        Positioned(
          bottom: 20,
          right: 20,
          child: FloatingActionButton(
            mini: true,
            backgroundColor: Colors.white,
            onPressed: () => setState(() => _mapMode = (_mapMode + 1) % 3),
            child: Icon(
              _mapMode == 0
                  ? Icons.map
                  : (_mapMode == 1 ? Icons.satellite_alt : Icons.layers),
              color: Colors.blue[800],
            ),
          ),
        ),
        if (_isLoading) const Center(child: CircularProgressIndicator()),
      ],
    );
  }

  void _zeigeDetails(dynamic a) {
    final ort = a['massnahmen']?['orte'];
    final bool erledigt = a['erledigt'] ?? false;
    final String strasse =
        "${ort?['strassen']?['name'] ?? 'Unbekannt'} ${ort?['hausnummer'] ?? ''}"
            .trim();
    final String beschr = ort?['beschreibung_genau'] ?? 'Keine Details';
    final String taetigkeit =
        a['massnahmen']?['taetigkeiten']?['beschreibung_kurz'] ?? 'Pflege';
    final String auftrag = (a['massnahmen']?['auftragsnummer'] ?? '')
        .toString();
    final massnahmeId = (a['massnahme_id'] ?? a['massnahmen']?['id'])
        .toString();
    final fotos = List<String>.from(a['massnahmen']?['fotos'] ?? const []);
    final String geplant = a['geplant_am'] != null
        ? DateFormat('dd.MM.yyyy').format(DateTime.parse(a['geplant_am']))
        : '---';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        padding: EdgeInsets.fromLTRB(
          25,
          12,
          25,
          MediaQuery.of(ctx).padding.bottom + 30,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              strasse,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              beschr,
              style: const TextStyle(fontSize: 16, color: Colors.blueGrey),
            ),
            const Divider(height: 30),
            _infoItem(Icons.calendar_today, "Geplant", geplant),
            _infoItem(Icons.task_alt, "Aufgabe", taetigkeit),
            if (auftrag.isNotEmpty)
              _infoItem(Icons.assignment, "Auftrag", auftrag),
            const SizedBox(height: 8),
            MassnahmenFotosWidget(massnahmeId: massnahmeId, fotos: fotos),
            const SizedBox(height: 30),
            if (!erledigt) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green[700],
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  onPressed: () => _updateStatus(a, true),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text(
                    "ALS ERLEDIGT MARKIEREN",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  onPressed: () => _updateStatus(a, false),
                  icon: const Icon(Icons.undo),
                  label: const Text("ZURÜCKSETZEN"),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoItem(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.blueGrey),
          const SizedBox(width: 12),
          Text("$label: ", style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
