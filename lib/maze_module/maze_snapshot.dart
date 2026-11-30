/// The `maze` section of the API-hook snapshot (spec §6, slice 2).
///
/// Pure Dart: builds the section from the module's live state — the
/// current maze config, the theme mapping, and the generated maze if
/// one exists. No Flutter imports, no I/O, no match state: the hook
/// never runs a match, so this is config + facts only.
///
/// Shape (parallel to the snapshot's `state` and `library` sections):
/// ```json
/// {
///   "config": {
///     "band": "novice",
///     "match_length_minutes": 60,
///     "match_midpoint_minutes": 30
///   },
///   "theme": {"mapped_room_types": 0, "total_room_types": 5},
///   "engine": {
///     "package": "nine_by_nine_maze",
///     "version": "0.1.0",
///     "tag": "nine_by_nine_maze-v0.1.0"
///   },
///   "facts": null
/// }
/// ```
/// `facts` is null until a maze has been generated — never fabricated.
/// Once generated it carries the counted facts (room/boss/secret/
/// hazard/heart counts, exit position, rooms per shell).
library;

import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';

import 'maze_config.dart';
import 'maze_facts.dart';
import 'maze_theme.dart';

/// The engine this module edits for, pinned by git tag (ruled Nov 29).
const String mazeEnginePackage = 'nine_by_nine_maze';

/// Engine version, matching the pubspec git dependency's resolved version.
const String mazeEngineVersion = '0.1.0';

/// Git tag pin for the engine dependency.
const String mazeEngineTag = 'nine_by_nine_maze-v0.1.0';

/// Build the `maze` snapshot section from the module's live state.
///
/// [maze] is the generated maze, or null when none has been generated
/// yet — in that case `facts` is null, honestly, and nothing about the
/// maze is invented.
Map<String, Object?> mazeSnapshotMap({
  required MazeConfig config,
  required MazeThemeMapping theme,
  Maze? maze,
}) {
  final Map<String, Object?> section = <String, Object?>{
    'config': config.toManifestMap(),
    'theme': <String, Object?>{
      'mapped_room_types': theme.mappedCount,
      'total_room_types': theme.entries.length,
    },
    'engine': const <String, Object?>{
      'package': mazeEnginePackage,
      'version': mazeEngineVersion,
      'tag': mazeEngineTag,
    },
    'facts': maze == null ? null : _mazeFactsMap(MazeFacts.fromMaze(maze)),
  };
  return section;
}

Map<String, Object?> _mazeFactsMap(MazeFacts facts) {
  return <String, Object?>{
    'room_count': facts.roomCount,
    'boss_count': facts.bossCount,
    'secret_count': facts.secretCount,
    'hazard_count': facts.hazardCount,
    'heart_count': facts.heartCount,
    'exit_position': <int>[
      facts.exitPosition.x,
      facts.exitPosition.y,
      facts.exitPosition.z,
    ],
    'rooms_per_shell': <String, int>{
      for (int shell = 0; shell <= 6; shell++)
        'S$shell': facts.roomsPerShell[shell] ?? 0,
    },
  };
}
