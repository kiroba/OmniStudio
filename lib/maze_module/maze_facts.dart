/// Facts computed from a generated maze, for the preview panel.
///
/// Pure counts — no match is ever run in the Studio, so this reads the
/// maze only. Structural invariants (659 rooms, 3 bosses, 6 secrets,
/// 4 heart rooms) are asserted by the tests, not assumed here.
library;

import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';

/// Counted facts about one generated maze.
class MazeFacts {
  MazeFacts.fromMaze(Maze maze)
      : band = maze.band,
        roomCount = maze.rooms.length,
        bossCount = maze.bossRooms.length,
        secretCount = maze.secretRooms.length,
        heartCount = maze.heartRooms.length,
        hazardCount =
            maze.rooms.where((room) => room.type == RoomType.hazard).length,
        roomsPerShell = _countPerShell(maze),
        exitPosition = maze.exitRoom.position;

  /// The difficulty band the maze was generated under.
  final DifficultyBand band;

  /// Total rooms in this maze (engine target: 659).
  final int roomCount;

  /// Boss rooms (engine: 3, one per band).
  final int bossCount;

  /// Secret rooms (engine: 6, two per band).
  final int secretCount;

  /// Heart rooms (engine: 4, on the middle layer z=6).
  final int heartCount;

  /// Hazard rooms. Varies per maze: base rate by shell band times the
  /// difficulty multiplier, capped at 60%.
  final int hazardCount;

  /// Rooms per difficulty shell: shell 0 is the heart, shells 1..6 run
  /// outermost (S1) to innermost (S6).
  final Map<int, int> roomsPerShell;

  /// Position of the one correct exit room.
  final Vec3 exitPosition;

  /// Rooms on one z-layer (0..12). The middle layer (z=6) holds the
  /// four heart rooms.
  int roomsOnLayer(Maze maze, int z) =>
      maze.rooms.where((room) => room.position.z == z).length;

  static Map<int, int> _countPerShell(Maze maze) {
    final Map<int, int> counts = <int, int>{
      for (int shell = 0; shell <= 6; shell++) shell: 0,
    };
    for (final MazeRoom room in maze.rooms) {
      counts[room.shell] = (counts[room.shell] ?? 0) + 1;
    }
    return Map<int, int>.unmodifiable(counts);
  }

  /// Band name for a shell number: heart (S0), beginner (S1–S2),
  /// intermediate (S3–S4), veteran (S5–S6). Mirrors `MazeRoom.bandName`.
  static String shellBandName(int shell) {
    if (shell == 0) return 'heart';
    if (shell <= 2) return 'beginner';
    if (shell <= 4) return 'intermediate';
    return 'veteran';
  }
}
