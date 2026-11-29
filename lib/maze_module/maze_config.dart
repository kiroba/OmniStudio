/// Maze configuration: the three engine-supported knobs for a maze game.
///
/// Only what the 9x9 engine actually accepts — difficulty band, match
/// length, match midpoint. Everything else the engine fixes (13x13x13
/// structure, 659 rooms, 3 bosses, 6 secrets, no seed) is exposed here as
/// fixed facts, never as editable fields. See the maze-module spec §1/§4.
///
/// Manifest field names match the PUZZLE_VAULT strict-stack template
/// (`maze_config` in `tpl_puzzle_9x9_strict_stack.json`): the module is
/// the editor for exactly those fields.
library;

import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';

/// The creator-facing configuration of one maze game.
class MazeConfig {
  /// Create a config. Throws [ArgumentError] for values the engine
  /// itself would reject: a non-positive match length, or a midpoint
  /// outside (0, match length] (see `RoomEngine`).
  MazeConfig({
    this.band = DifficultyBand.novice,
    this.matchLengthMinutes = 60,
    this.matchMidpointMinutes = 30,
  }) {
    if (matchLengthMinutes < 1 || matchLengthMinutes > 240) {
      throw ArgumentError.value(
        matchLengthMinutes,
        'matchLengthMinutes',
        'must be within 1..240',
      );
    }
    if (matchMidpointMinutes < 1 ||
        matchMidpointMinutes > matchLengthMinutes) {
      throw ArgumentError.value(
        matchMidpointMinutes,
        'matchMidpointMinutes',
        'must be within (0, matchLengthMinutes]',
      );
    }
  }

  /// The engine's default config: Novice band, 60-minute match, secrets
  /// unlock at the 30-minute midpoint.
  factory MazeConfig.defaults() => MazeConfig();

  /// Difficulty band. Drives the hazard multiplier (Novice ×1.0,
  /// Adept ×1.25, Master ×1.5, Ultimate ×1.75).
  final DifficultyBand band;

  /// Nominal match length in minutes. Engine default 60.
  final int matchLengthMinutes;

  /// Match time at which secret rooms unlock, in minutes. Engine
  /// default is half the match length.
  final int matchMidpointMinutes;

  /// Copy with a new band. Length and midpoint are unchanged.
  MazeConfig withBand(DifficultyBand newBand) => MazeConfig(
        band: newBand,
        matchLengthMinutes: matchLengthMinutes,
        matchMidpointMinutes: matchMidpointMinutes,
      );

  /// Copy with a new match length. The midpoint resets to half the new
  /// length, mirroring the engine default (`RoomEngine` defaults
  /// `matchMidpoint` to half of `matchLength`).
  MazeConfig withMatchLength(int minutes) => MazeConfig(
        band: band,
        matchLengthMinutes: minutes,
        matchMidpointMinutes: minutes ~/ 2,
      );

  /// Copy with a new midpoint. Must stay within (0, match length].
  MazeConfig withMatchMidpoint(int minutes) => MazeConfig(
        band: band,
        matchLengthMinutes: matchLengthMinutes,
        matchMidpointMinutes: minutes,
      );

  /// The `maze_config` manifest fields, exactly as the template names
  /// them: band, match_length_minutes, match_midpoint_minutes.
  Map<String, Object?> toManifestMap() => <String, Object?>{
        'band': band.name,
        'match_length_minutes': matchLengthMinutes,
        'match_midpoint_minutes': matchMidpointMinutes,
      };

  /// Build the engine pair this config describes: a fresh random maze
  /// plus the room engine for it. The maze is fresh random every call —
  /// the engine has no seed, so the pack carries parameters, not a map.
  ({Maze maze, RoomEngine engine}) generate() {
    final Maze maze = MazeGenerator().generate(band: band);
    final RoomEngine engine = RoomEngine(
      maze: maze,
      matchLength: Duration(minutes: matchLengthMinutes),
      matchMidpoint: Duration(minutes: matchMidpointMinutes),
    );
    return (maze: maze, engine: engine);
  }

  // -- Fixed engine facts (shown as facts, never editable) ------------

  /// Master structure side length: 13 (13x13x13 = 2,197 positions).
  static int get structureSize => Maze.size;

  /// Total rooms in every generated maze.
  static int get roomCount => MazeGenerator.targetRoomCount;

  /// Boss rooms: one per band (beginner / intermediate / veteran).
  static const int bossCount = 3;

  /// Secret rooms: 2 per band x 3 bands.
  static int get secretCount => MazeGenerator.secretsPerBand * 3;

  /// Heart rooms: the 2x2 square on the middle layer (z=6).
  static int get heartRoomCount => MazeGenerator.heartCells.length;
}
