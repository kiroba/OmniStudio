/// Maze theme: the mapping from engine room types to creator assets.
///
/// The engine carries no visuals — a room is only a type, a position, a
/// shell, doors, `isExit`, and `difficultyT`. A theme supplies what the
/// room state is (ruled Nov 29): one asset key per room type, plus an
/// optional asset path, reusing the Assets tab's key/path mapping shape.
///
/// Manifest field names extend the template's `theme_mappings`
/// (`room_types` list) with the module's own `mappings` (room type ->
/// asset key) and `asset_paths` (room type -> path, non-empty only).
library;

import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';

/// One room type's theme entry: the asset key (and optional path) that
/// represents rooms of this type.
class MazeThemeEntry {
  const MazeThemeEntry({
    required this.roomType,
    required this.assetKey,
    this.assetPath = '',
  });

  /// The engine room type this entry covers.
  final RoomType roomType;

  /// Creator-supplied asset key for this room type.
  final String assetKey;

  /// Creator-supplied asset path, empty when not set.
  final String assetPath;

  /// True when this entry points at a real asset (a non-empty path).
  bool get hasAsset => assetPath.isNotEmpty;

  MazeThemeEntry copyWith({String? assetKey, String? assetPath}) =>
      MazeThemeEntry(
        roomType: roomType,
        assetKey: assetKey ?? this.assetKey,
        assetPath: assetPath ?? this.assetPath,
      );
}

/// The full theme: one entry per room type, in [RoomType.values] order.
class MazeThemeMapping {
  /// Default theme: conventional keys (`room_normal`, ...), no paths yet.
  MazeThemeMapping() : entries = _defaultEntries();

  MazeThemeMapping.fromEntries(List<MazeThemeEntry> entries)
      : entries = List<MazeThemeEntry>.unmodifiable(entries) {
    if (entries.length != RoomType.values.length) {
      throw ArgumentError.value(
        entries,
        'entries',
        'must cover every RoomType exactly once',
      );
    }
  }

  /// The five entries, one per room type.
  final List<MazeThemeEntry> entries;

  static List<MazeThemeEntry> _defaultEntries() =>
      RoomType.values
          .map(
            (RoomType type) => MazeThemeEntry(
              roomType: type,
              assetKey: 'room_${type.name}',
            ),
          )
          .toList(growable: false);

  /// The entry for [type].
  MazeThemeEntry entryFor(RoomType type) =>
      entries.firstWhere((entry) => entry.roomType == type);

  /// Copy with one entry replaced. Unknown keys/paths leave the entry
  /// unchanged apart from the given field.
  MazeThemeMapping withEntry(
    RoomType type, {
    String? assetKey,
    String? assetPath,
  }) {
    return MazeThemeMapping.fromEntries(
      entries
          .map(
            (entry) => entry.roomType == type
                ? entry.copyWith(assetKey: assetKey, assetPath: assetPath)
                : entry,
          )
          .toList(growable: false),
    );
  }

  /// Number of room types with an asset path set (0..5).
  int get mappedCount =>
      entries.where((entry) => entry.hasAsset).length;

  /// The `theme_mappings` manifest fields: the template's `room_types`
  /// list plus the module's `mappings` (room type -> asset key) and
  /// `asset_paths` (room type -> path, only where set).
  Map<String, Object?> toManifestMap() => <String, Object?>{
        'room_types':
            RoomType.values.map((type) => type.name).toList(growable: false),
        'mappings': <String, String>{
          for (final entry in entries) entry.roomType.name: entry.assetKey,
        },
        'asset_paths': <String, String>{
          for (final entry in entries)
            if (entry.hasAsset) entry.roomType.name: entry.assetPath,
        },
      };
}
