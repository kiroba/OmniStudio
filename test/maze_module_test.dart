// Tests for the OmniStudio maze module (slice 1): config model, theme
// mapping, generated-maze facts, and the 2D layer preview widget.
//
// The engine is pure Dart; generation invariants (659 rooms, 3 bosses,
// 6 secrets, 4 heart rooms) are structural and hold for every fresh
// random maze, so these tests assert them directly.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';
import 'package:phaser_studio/maze_module/maze_module.dart';

void main() {
  group('MazeConfig', () {
    test('defaults match the template manifest', () {
      final MazeConfig config = MazeConfig.defaults();
      expect(config.band, DifficultyBand.novice);
      expect(config.matchLengthMinutes, 60);
      expect(config.matchMidpointMinutes, 30);
      expect(config.toManifestMap(), <String, Object?>{
        'band': 'novice',
        'match_length_minutes': 60,
        'match_midpoint_minutes': 30,
      });
    });

    test('withMatchLength resets the midpoint to half, like the engine', () {
      final MazeConfig config =
          MazeConfig(matchLengthMinutes: 60, matchMidpointMinutes: 30)
              .withMatchLength(90);
      expect(config.matchLengthMinutes, 90);
      expect(config.matchMidpointMinutes, 45);
    });

    test('withBand and withMatchMidpoint keep the other knobs', () {
      final MazeConfig config = MazeConfig.defaults()
          .withBand(DifficultyBand.ultimate)
          .withMatchMidpoint(20);
      expect(config.band, DifficultyBand.ultimate);
      expect(config.matchLengthMinutes, 60);
      expect(config.matchMidpointMinutes, 20);
      expect(config.toManifestMap()['band'], 'ultimate');
    });

    test('rejects values the engine would reject', () {
      expect(() => MazeConfig(matchLengthMinutes: 0), throwsArgumentError);
      expect(
        () => MazeConfig(matchLengthMinutes: 60, matchMidpointMinutes: 0),
        throwsArgumentError,
      );
      expect(
        () => MazeConfig(matchLengthMinutes: 60, matchMidpointMinutes: 61),
        throwsArgumentError,
      );
      expect(
        () => MazeConfig.defaults().withMatchMidpoint(61),
        throwsArgumentError,
      );
    });

    test('fixed engine facts are the spec values', () {
      expect(MazeConfig.structureSize, 13);
      expect(MazeConfig.roomCount, 659);
      expect(MazeConfig.bossCount, 3);
      expect(MazeConfig.secretCount, 6);
      expect(MazeConfig.heartRoomCount, 4);
    });

    test('generate builds the engine pair the config describes', () {
      final MazeConfig config = MazeConfig(
        band: DifficultyBand.master,
        matchLengthMinutes: 90,
        matchMidpointMinutes: 40,
      );
      final ({Maze maze, RoomEngine engine}) result = config.generate();
      expect(result.maze.band, DifficultyBand.master);
      expect(result.engine.matchLength, const Duration(minutes: 90));
      expect(result.engine.matchMidpoint, const Duration(minutes: 40));
      expect(result.maze.rooms.length, 659);
    });
  });

  group('MazeThemeMapping', () {
    test('defaults cover all five room types with conventional keys', () {
      final MazeThemeMapping theme = MazeThemeMapping();
      expect(theme.entries.length, RoomType.values.length);
      for (final RoomType type in RoomType.values) {
        expect(theme.entryFor(type).assetKey, 'room_${type.name}');
        expect(theme.entryFor(type).hasAsset, isFalse);
      }
      expect(theme.mappedCount, 0);
    });

    test('withEntry updates one room type only', () {
      final MazeThemeMapping theme = MazeThemeMapping().withEntry(
        RoomType.boss,
        assetKey: 'boss_throne',
        assetPath: 'assets/sprites/boss_throne.png',
      );
      expect(theme.entryFor(RoomType.boss).assetKey, 'boss_throne');
      expect(
        theme.entryFor(RoomType.boss).assetPath,
        'assets/sprites/boss_throne.png',
      );
      expect(theme.entryFor(RoomType.normal).assetKey, 'room_normal');
      expect(theme.mappedCount, 1);
    });

    test('manifest map keeps the template room_types list', () {
      final Map<String, Object?> manifest = MazeThemeMapping()
          .withEntry(RoomType.heart, assetPath: 'assets/sprites/heart.png')
          .toManifestMap();
      expect(
        manifest['room_types'],
        ['normal', 'hazard', 'secret', 'boss', 'heart'],
      );
      expect(
        (manifest['mappings'] as Map<String, String>)['heart'],
        'room_heart',
      );
      expect(
        (manifest['asset_paths'] as Map<String, String>)['heart'],
        'assets/sprites/heart.png',
      );
    });
  });

  group('MazeFacts', () {
    test('structural invariants hold on a generated maze', () {
      final Maze maze =
          MazeGenerator().generate(band: DifficultyBand.adept);
      final MazeFacts facts = MazeFacts.fromMaze(maze);
      expect(facts.band, DifficultyBand.adept);
      expect(facts.roomCount, 659);
      expect(facts.bossCount, 3);
      expect(facts.secretCount, 6);
      expect(facts.heartCount, 4);
      expect(facts.hazardCount, greaterThan(0));
      expect(facts.hazardCount, lessThan(659));
      expect(
        facts.roomsPerShell.values.reduce((a, b) => a + b),
        659,
      );
      // The four heart rooms sit on the middle layer.
      expect(facts.roomsOnLayer(maze, 6), greaterThanOrEqualTo(4));
      // The exit is one of the heart rooms.
      expect(facts.exitPosition.z, 6);
    });
  });

  group('MazeLayerPreview', () {
    testWidgets('shows the middle layer and the facts panel', (tester) async {
      final Maze maze = MazeGenerator().generate();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MazeLayerPreview(maze: maze),
            ),
          ),
        ),
      );
      // Default layer is z=6, the middle layer with the heart rooms.
      expect(find.text('Layer z6 of 12'), findsOneWidget);
      expect(find.textContaining('659 rooms'), findsOneWidget);
      expect(find.textContaining('Maze facts'), findsOneWidget);
      expect(find.text('Rooms per shell'), findsOneWidget);
    });
  });
}
