import 'package:latlong2/latlong.dart';

/// Un punto/parada de una línea
class RouteStop {
  final int idPunto; // ID de la parada
  final int order; // orden dentro de la línea
  final double lat;
  final double lng;

  const RouteStop({
    required this.idPunto,
    required this.order,
    required this.lat,
    required this.lng,
  });

  LatLng get latLng => LatLng(lat, lng);
}

/// Una línea de micro (colección de paradas ordenadas)
class BusLine {
  final int id;
  final String name;
  final List<RouteStop> stops;

  const BusLine({required this.id, required this.name, required this.stops});
}

/// Grafo de paradas + algoritmo de Dijkstra
class RouteGraph {
  /// idPunto -> coordenadas
  final Map<int, LatLng> nodePositions = {};

  /// idPunto -> { vecinoId -> pesoEnMetros }
  final Map<int, Map<int, double>> adj = {};

  final Distance _distanceCalc = const Distance();

  RouteGraph(List<BusLine> lines) {
    for (final line in lines) {
      // ordenamos por order por si vienen desordenadas
      final stops = [...line.stops]..sort((a, b) => a.order.compareTo(b.order));

      for (int i = 0; i < stops.length - 1; i++) {
        final a = stops[i];
        final b = stops[i + 1];

        nodePositions.putIfAbsent(a.idPunto, () => a.latLng);
        nodePositions.putIfAbsent(b.idPunto, () => b.latLng);

        final w = _distance(a.latLng, b.latLng); // metros

        adj.putIfAbsent(a.idPunto, () => {});
        adj.putIfAbsent(b.idPunto, () => {});

        // grafo no dirigido
        adj[a.idPunto]![b.idPunto] = w;
        adj[b.idPunto]![a.idPunto] = w;
      }
    }
  }

  double _distance(LatLng a, LatLng b) {
    // devuelve metros usando fórmula de haversine
    return _distanceCalc(a, b);
  }

  /// Dijkstra: camino más corto entre start y target.
  /// Devuelve lista de idPunto en orden.
  List<int> shortestPath(int start, int target) {
    final nodes = nodePositions.keys.toList();

    final dist = <int, double>{};
    final prev = <int, int?>{};
    final visited = <int, bool>{};

    for (final n in nodes) {
      dist[n] = double.infinity;
      prev[n] = null;
      visited[n] = false;
    }

    dist[start] = 0;

    while (true) {
      int? u;
      double best = double.infinity;

      // Elegir nodo NO visitado con menor distancia
      for (final n in nodes) {
        if (visited[n] == false && dist[n]! < best) {
          best = dist[n]!;
          u = n;
        }
      }

      if (u == null || best == double.infinity) {
        break; // no hay más alcanzables
      }
      if (u == target) {
        break; // ya llegamos al destino
      }

      visited[u] = true;

      final neighbors = adj[u];
      if (neighbors == null) continue;

      neighbors.forEach((v, w) {
        if (visited[v] == true) return;
        final alt = dist[u]! + w;
        if (alt < dist[v]!) {
          dist[v] = alt;
          prev[v] = u;
        }
      });
    }

    if (dist[target] == double.infinity) {
      return []; // sin camino
    }

    // reconstruir camino desde target hacia atrás
    final path = <int>[];
    int? u = target;
    while (u != null) {
      path.insert(0, u);
      u = prev[u];
    }
    return path;
  }

  /// Convierte ids de punto a LatLng (para dibujar la polilínea)
  List<LatLng> pathToLatLng(List<int> ids) {
    return ids
        .map((id) => nodePositions[id])
        .where((p) => p != null)
        .cast<LatLng>()
        .toList();
  }

  /// Encuentra el idPunto más cercano a una coordenada
  int? nearestNode(LatLng p) {
    int? bestId;
    double bestDist = double.infinity;

    nodePositions.forEach((id, pos) {
      final d = _distance(p, pos);
      if (d < bestDist) {
        bestDist = d;
        bestId = id;
      }
    });
    return bestId;
  }

  /// Longitud total de un camino (en metros)
  double pathLengthMeters(List<int> path) {
    double sum = 0;
    for (int i = 0; i < path.length - 1; i++) {
      final a = nodePositions[path[i]]!;
      final b = nodePositions[path[i + 1]]!;
      sum += _distance(a, b);
    }
    return sum;
  }
}
