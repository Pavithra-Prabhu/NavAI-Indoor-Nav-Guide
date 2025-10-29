// lib/world_map.dart
import 'dart:math';

class WorldMap {
  /// Each cell's state: 0 = Unknown, 1 = Free, 2 = Obstacle
  List<List<int>> grid;

  /// The size of each grid cell in meters (e.g., 10cm)
  final double cellSize;

  /// The width of the grid in cells
  final int gridWidth;

  /// The height of the grid in cells
  final int gridHeight;

  WorldMap({
    this.gridWidth = 100, // 100 cells = 10 meters wide if cellSize is 0.1
    this.gridHeight = 100, // 100 cells = 10 meters deep
    this.cellSize = 0.1,
  }) : grid = List.generate(gridHeight, (_) => List.filled(gridWidth, 0));

  /// Converts a 3D world coordinate (x, z) to a 2D grid coordinate (col, row)
  /// (0, 0) in world space is mapped to the center of the grid.
  (int, int) worldToGrid(double worldX, double worldZ) {
    // Translate world origin to grid origin (top-left)
    int gridX = (worldX / cellSize).floor() + (gridWidth ~/ 2);
    int gridZ = (worldZ / cellSize).floor() + (gridHeight ~/ 2);

    return (gridX, gridZ);
  }

  /// Updates the state of a cell in the grid
  void updateObstacle(double worldX, double worldZ, {required bool isObstacle}) {
    final (gridX, gridZ) = worldToGrid(worldX, worldZ);

    // Check bounds
    if (gridZ >= 0 && gridZ < gridHeight && gridX >= 0 && gridX < gridWidth) {
      grid[gridZ][gridX] = isObstacle ? 2 : 1; // 2 = Obstacle, 1 = Free
    }
  }
}