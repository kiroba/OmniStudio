// Tests for the API-hook maze section (lib/studio_api.dart +
// lib/maze_module/maze_snapshot.dart). HTTP-level, through a real
// server: the stub provider builds the maze section the same way the
// shell does, from live config / theme / generated-maze state.
// Uses dart:io HttpClient only — no extra test dependencies.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';
import 'package:phaser_studio/maze_module/maze_module.dart';
import 'package:phaser_studio/studio_api.dart';

void main() {
  const String testToken = 'test-token-fixed';

  // Mutable stub state, mirroring the shell's _mazeConfig / _mazeTheme /
  // _maze. The provider closure reads the current values on each call.
  MazeConfig config = MazeConfig();
  MazeThemeMapping theme = MazeThemeMapping();
  Maze? maze;

  Map<String, Object?> stubProvider() {
    return <String, Object?>{
      'state': <String, Object?>{'title': 'Stub Project'},
      'library': <String, Object?>{},
      'maze': mazeSnapshotMap(config: config, theme: theme, maze: maze),
    };
  }

  late StudioApiServer server;

  setUp(() async {
    config = MazeConfig();
    theme = MazeThemeMapping();
    maze = null;
    server = StudioApiServer(
      provider: stubProvider,
      token: testToken,
      port: 0, // ephemeral
      version: 'test-version',
    );
    final bool started = await server.start();
    expect(started, isTrue);
    expect(server.isRunning, isTrue);
    expect(server.port, greaterThan(0));
  });

  tearDown(() async {
    await server.stop();
  });

  Future<HttpClientResponse> get(String path, {bool withToken = true}) async {
    final HttpClient client = HttpClient();
    final HttpClientRequest request = await client.get(
      InternetAddress.loopbackIPv4.host,
      server.port,
      path,
    );
    if (withToken) {
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $testToken',
      );
    }
    final HttpClientResponse response = await request.close();
    client.close();
    return response;
  }

  Future<String> bodyText(HttpClientResponse response) async {
    return response.transform(utf8.decoder).join();
  }

  Future<Map<String, dynamic>> mazeSection({
    bool withToken = true,
  }) async {
    final HttpClientResponse response = await get(
      '/api/v1/studio/maze',
      withToken: withToken,
    );
    expect(response.statusCode, HttpStatus.ok);
    final Map<String, dynamic> body =
        jsonDecode(await bodyText(response)) as Map<String, dynamic>;
    return body['maze'] as Map<String, dynamic>;
  }

  test('maze 200 with config defaults before any maze is generated',
      () async {
    final Map<String, dynamic> mazeSectionMap = await mazeSection();
    final Map<String, dynamic> mazeConfig =
        mazeSectionMap['config'] as Map<String, dynamic>;
    expect(mazeConfig['band'], 'novice');
    expect(mazeConfig['match_length_minutes'], 60);
    expect(mazeConfig['match_midpoint_minutes'], 30);
    final Map<String, dynamic> mazeTheme =
        mazeSectionMap['theme'] as Map<String, dynamic>;
    expect(mazeTheme['mapped_room_types'], 0);
    expect(mazeTheme['total_room_types'], 5);
    final Map<String, dynamic> engine =
        mazeSectionMap['engine'] as Map<String, dynamic>;
    expect(engine['package'], 'nine_by_nine_maze');
    expect(engine['version'], '0.1.0');
    expect(engine['tag'], 'nine_by_nine_maze-v0.1.0');
  });

  test('maze facts absent before generation', () async {
    final Map<String, dynamic> mazeSectionMap = await mazeSection();
    expect(mazeSectionMap['facts'], isNull);
  });

  test('maze facts present with correct counts after generation', () async {
    maze = MazeConfig().generate().maze;
    final Map<String, dynamic> mazeSectionMap = await mazeSection();
    final Map<String, dynamic> facts =
        mazeSectionMap['facts'] as Map<String, dynamic>;
    expect(facts['room_count'], 659);
    expect(facts['boss_count'], 3);
    expect(facts['secret_count'], 6);
    expect(facts['heart_count'], 4);
    expect(facts['hazard_count'], isA<int>());
    expect(facts['hazard_count'], greaterThan(0));
    final List<dynamic> exit = facts['exit_position'] as List<dynamic>;
    expect(exit, hasLength(3));
    expect(exit[2], 6); // the exit is a heart room, on the middle layer
    final Map<String, dynamic> perShell =
        facts['rooms_per_shell'] as Map<String, dynamic>;
    expect(perShell.keys.toSet(), <String>{
      'S0',
      'S1',
      'S2',
      'S3',
      'S4',
      'S5',
      'S6',
    });
    expect(perShell['S0'], 4);
    final int total = perShell.values
        .fold<int>(0, (int sum, dynamic count) => sum + (count as int));
    expect(total, 659);
  });

  test('maze theme mapped count reflects theme state', () async {
    theme = theme
        .withEntry(RoomType.secret, assetPath: 'assets/rooms/secret.png')
        .withEntry(RoomType.boss, assetPath: 'assets/rooms/boss.png');
    final Map<String, dynamic> mazeSectionMap = await mazeSection();
    final Map<String, dynamic> mazeTheme =
        mazeSectionMap['theme'] as Map<String, dynamic>;
    expect(mazeTheme['mapped_room_types'], 2);
    expect(mazeTheme['total_room_types'], 5);
  });

  test('maze config reflects a non-default config', () async {
    config = MazeConfig(
      band: DifficultyBand.adept,
      matchLengthMinutes: 90,
      matchMidpointMinutes: 45,
    );
    final Map<String, dynamic> mazeSectionMap = await mazeSection();
    final Map<String, dynamic> mazeConfig =
        mazeSectionMap['config'] as Map<String, dynamic>;
    expect(mazeConfig['band'], 'adept');
    expect(mazeConfig['match_length_minutes'], 90);
    expect(mazeConfig['match_midpoint_minutes'], 45);
  });

  test('maze 401 without token', () async {
    final HttpClientResponse response = await get(
      '/api/v1/studio/maze',
      withToken: false,
    );
    expect(response.statusCode, HttpStatus.unauthorized);
    final Map<String, dynamic> body =
        jsonDecode(await bodyText(response)) as Map<String, dynamic>;
    expect(body['error'], 'unauthorized');
  });

  test('maze response never leaks the token', () async {
    final HttpClientResponse response = await get('/api/v1/studio/maze');
    expect(response.statusCode, HttpStatus.ok);
    final String text = await bodyText(response);
    expect(text, isNot(contains(testToken)));
  });
}
