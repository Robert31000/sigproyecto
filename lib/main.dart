import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

// Tipos y grafo
import 'package:proyecto/models.dart';

// Datos de las líneas (line1..line11, busLines)
import 'package:proyecto/latlong.dart' as data;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Planificador de micros',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    // Solo una pestaña: "Recorridos"
    _tabController = TabController(length: 1, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Planificación de rutas en microbús'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [Tab(text: 'Recorridos')],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [LineExplorerTab(lines: data.busLines)],
      ),
    );
  }
}

/// =======================
///  Pestaña: Recorridos
/// =======================

class LineExplorerTab extends StatefulWidget {
  final List<BusLine> lines;

  const LineExplorerTab({super.key, required this.lines});

  @override
  State<LineExplorerTab> createState() => _LineExplorerTabState();
}

class _LineExplorerTabState extends State<LineExplorerTab> {
  final TextEditingController _searchController = TextEditingController();

  late List<BusLine> _filteredLines;
  BusLine? _selectedLine;
  List<LatLng> _selectedPolyline = [];
  LatLng? _startMarker;
  LatLng? _endMarker;

  // === Para Dijkstra dentro de esta misma pestaña ===
  late final RouteGraph _graph;
  LatLng? _origin;
  LatLng? _destination;
  List<LatLng> _routePolyline = [];
  double? _routeDistanceMeters;
  double? _routeTimeMinutes;

  @override
  void initState() {
    super.initState();
    _filteredLines = widget.lines;
    _searchController.addListener(_onSearchChanged);

    // Grafo global construido con todas las líneas
    _graph = RouteGraph(widget.lines);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredLines = widget.lines
          .where((line) => line.name.toLowerCase().contains(query))
          .toList();
    });
  }

  void _selectLine(BusLine line) {
    final stops = [...line.stops]..sort((a, b) => a.order.compareTo(b.order));
    final polyline = stops.map((s) => s.latLng).toList();

    setState(() {
      _selectedLine = line;
      _selectedPolyline = polyline;
      if (polyline.isNotEmpty) {
        _startMarker = polyline.first;
        _endMarker = polyline.last;
      } else {
        _startMarker = null;
        _endMarker = null;
      }

      // limpiar ruta óptima si se cambia de línea
      _routePolyline = [];
      _routeDistanceMeters = null;
      _routeTimeMinutes = null;
      _origin = null;
      _destination = null;
    });
  }

  // Toque en el mapa: primero ORIGEN, luego DESTINO
  void _onMapTap(TapPosition tapPos, LatLng latLng) {
    setState(() {
      if (_origin == null) {
        _origin = latLng;
        _destination = null;
        _routePolyline = [];
        _routeDistanceMeters = null;
        _routeTimeMinutes = null;
      } else if (_destination == null) {
        _destination = latLng;
        _routePolyline = [];
        _routeDistanceMeters = null;
        _routeTimeMinutes = null;
      } else {
        // Si ya había origen y destino, empezamos de nuevo
        _origin = latLng;
        _destination = null;
        _routePolyline = [];
        _routeDistanceMeters = null;
        _routeTimeMinutes = null;
      }
    });
  }

  // Calcula ruta óptima con Dijkstra usando RouteGraph
  void _calculateRoute() {
    if (_origin == null || _destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero selecciona origen y destino tocando el mapa.'),
        ),
      );
      return;
    }

    final startId = _graph.nearestNode(_origin!);
    final endId = _graph.nearestNode(_destination!);

    if (startId == null || endId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontraron paradas cercanas a esos puntos.'),
        ),
      );
      return;
    }

    final pathIds = _graph.shortestPath(startId, endId);
    if (pathIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No existe ruta entre origen y destino.')),
      );
      return;
    }

    final polyline = _graph.pathToLatLng(pathIds);
    final dist = _graph.pathLengthMeters(pathIds);

    // Velocidad promedio: ~15 km/h => ~250 m/min
    final estMinutes = dist / 250.0;

    setState(() {
      _routePolyline = polyline;
      _routeDistanceMeters = dist;
      _routeTimeMinutes = estMinutes;
    });
  }

  @override
  Widget build(BuildContext context) {
    final center = _selectedPolyline.isNotEmpty
        ? _selectedPolyline.first
        : widget.lines.first.stops.first.latLng;

    return Row(
      children: [
        // ---------------- LADO IZQUIERDO: lista de líneas ----------------
        SizedBox(
          width: 220,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8.0,
                  vertical: 4.0,
                ),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                    labelText: 'Buscar línea',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _filteredLines.length,
                  itemBuilder: (context, index) {
                    final line = _filteredLines[index];
                    final selected = _selectedLine?.id == line.id;
                    return ListTile(
                      title: Text(line.name),
                      selected: selected,
                      onTap: () => _selectLine(line),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        // ---------------- LADO DERECHO: info + mapa ----------------
        Expanded(
          child: Column(
            children: [
              // Panel superior: instrucciones + botón + resumen de ruta
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Toca el mapa para elegir ORIGEN (primer toque) '
                      'y DESTINO (segundo toque).',
                      style: TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _origin == null
                          ? 'Origen: no seleccionado'
                          : 'Origen: ${_origin!.latitude.toStringAsFixed(5)}, '
                                '${_origin!.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    Text(
                      _destination == null
                          ? 'Destino: no seleccionado'
                          : 'Destino: ${_destination!.latitude.toStringAsFixed(5)}, '
                                '${_destination!.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: _calculateRoute,
                          icon: const Icon(Icons.route),
                          label: const Text('Buscar ruta óptima'),
                        ),
                        const SizedBox(width: 8),
                        if (_routeDistanceMeters != null &&
                            _routeTimeMinutes != null)
                          Text(
                            '${(_routeDistanceMeters! / 1000).toStringAsFixed(2)} km, '
                            '${_routeTimeMinutes!.toStringAsFixed(1)} min aprox.',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Mapa
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: 14,
                    onTap: _onMapTap,
                  ),
                  children: [
                    // Usamos MapTiler (con tu key) para los tiles
                    TileLayer(
                      urlTemplate:
                          'https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=UA9TVVKRdxpzetdcGPRF',
                      additionalOptions: const {'key': 'UA9TVVKRdxpzetdcGPRF'},
                      userAgentPackageName: 'com.example.proyecto',
                    ),

                    // Polilínea de la línea seleccionada
                    if (_selectedPolyline.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _selectedPolyline,
                            strokeWidth: 5,
                            color: Colors.blueAccent,
                          ),
                        ],
                      ),

                    // Polilínea de la ruta óptima
                    if (_routePolyline.isNotEmpty)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _routePolyline,
                            strokeWidth: 6,
                            color: Colors.black87,
                          ),
                        ],
                      ),

                    // Marcadores (inicio/fin de línea + origen/destino + flechas)
                    MarkerLayer(markers: _buildMarkers()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Inicio y fin de la línea seleccionada
    if (_startMarker != null) {
      markers.add(
        Marker(
          point: _startMarker!,
          width: 40,
          height: 40,
          child: const Icon(Icons.circle, color: Colors.green, size: 18),
        ),
      );
    }

    if (_endMarker != null) {
      markers.add(
        Marker(
          point: _endMarker!,
          width: 40,
          height: 40,
          child: const Icon(Icons.circle, color: Colors.red, size: 18),
        ),
      );
    }

    // Flechas para indicar el sentido de la línea seleccionada
    for (int i = 0; i < _selectedPolyline.length; i += 4) {
      final p = _selectedPolyline[i];
      markers.add(
        Marker(
          point: p,
          width: 30,
          height: 30,
          child: const Icon(
            Icons.arrow_forward,
            color: Colors.blueGrey,
            size: 18,
          ),
        ),
      );
    }

    // Origen y destino escogidos por el usuario
    if (_origin != null) {
      markers.add(
        Marker(
          point: _origin!,
          width: 40,
          height: 40,
          child: const Icon(Icons.place, color: Colors.green, size: 26),
        ),
      );
    }

    if (_destination != null) {
      markers.add(
        Marker(
          point: _destination!,
          width: 40,
          height: 40,
          child: const Icon(Icons.flag, color: Colors.red, size: 26),
        ),
      );
    }

    return markers;
  }
}
