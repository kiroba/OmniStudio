/// 2D layer-slice preview of a generated maze, for the creator.
///
/// Adapted from the 9x9 starter's `_LayerGrid` / `_LayerBar`
/// (`packages/nine_by_nine_maze/example/maze_starter/lib/main.dart`):
/// same 13x13 grid, north up (row 0 = y 12), same room colors. The
/// starter is a player view — movement, keycard scanning, and secret
/// hiding belong to it. This is a creator preview: it never runs a
/// match, shows every room including secrets, and has no game controls.
///
/// The middle layer (z=6) is the default: it holds the four heart rooms.
library;

import 'package:flutter/material.dart';
import 'package:nine_by_nine_maze/nine_by_nine_maze.dart';

import 'maze_facts.dart';

/// Room color by type, matching the starter exactly.
Color mazeRoomColor(MazeRoom room) {
  return switch (room.type) {
    RoomType.normal => Colors.grey.shade800,
    RoomType.hazard => Colors.orange.shade800,
    RoomType.secret => Colors.purple.shade700,
    RoomType.boss => Colors.red.shade900,
    RoomType.heart =>
      room.isExit ? Colors.green.shade600 : Colors.teal.shade800,
  };
}

/// A 2D layer-slice preview of [maze]: layer selector, the 13x13 grid
/// for the selected layer, a legend, and the maze facts panel.
class MazeLayerPreview extends StatefulWidget {
  const MazeLayerPreview({
    super.key,
    required this.maze,
    this.initialLayer = 6,
  });

  /// The generated maze to preview.
  final Maze maze;

  /// Layer shown first. Defaults to 6, the middle layer with the four
  /// heart rooms.
  final int initialLayer;

  @override
  State<MazeLayerPreview> createState() => _MazeLayerPreviewState();
}

class _MazeLayerPreviewState extends State<MazeLayerPreview> {
  late int _layer;
  late MazeFacts _facts;

  @override
  void initState() {
    super.initState();
    _layer = widget.initialLayer;
    _facts = MazeFacts.fromMaze(widget.maze);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LayerBar(
          layer: _layer,
          onLayer: (z) => setState(() => _layer = z),
        ),
        const SizedBox(height: 8),
        AspectRatio(
          aspectRatio: 1,
          child: _LayerGrid(maze: widget.maze, layer: _layer),
        ),
        const SizedBox(height: 8),
        const _Legend(),
        const SizedBox(height: 12),
        MazeFactsPanel(facts: _facts, maze: widget.maze),
      ],
    );
  }
}

/// Layer selector: z0 .. z12.
class _LayerBar extends StatelessWidget {
  const _LayerBar({required this.layer, required this.onLayer});

  final int layer;
  final ValueChanged<int> onLayer;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          onPressed: layer > 0 ? () => onLayer(layer - 1) : null,
          icon: const Icon(Icons.arrow_downward),
          tooltip: 'Layer down',
        ),
        Expanded(
          child: Center(child: Text('Layer z$layer of 12')),
        ),
        IconButton(
          onPressed: layer < Maze.size - 1 ? () => onLayer(layer + 1) : null,
          icon: const Icon(Icons.arrow_upward),
          tooltip: 'Layer up',
        ),
      ],
    );
  }
}

/// The 13x13 room grid for one layer, north up (row 0 shows y 12).
class _LayerGrid extends StatelessWidget {
  const _LayerGrid({required this.maze, required this.layer});

  final Maze maze;
  final int layer;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: Maze.size,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: Maze.size * Maze.size,
      itemBuilder: (context, index) {
        // Row 0 is north (y 12); x runs left to right.
        final int x = index % Maze.size;
        final int y = Maze.size - 1 - (index ~/ Maze.size);
        final MazeRoom? room = maze.roomAt(Vec3(x, y, layer));
        if (room == null) {
          return Container(color: Colors.black26);
        }
        return Container(color: mazeRoomColor(room));
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        _LegendSwatch(color: Color(0xFF424242), label: 'Normal'),
        _LegendSwatch(color: Color(0xFFEF6C00), label: 'Hazard'),
        _LegendSwatch(color: Color(0xFF7B1FA2), label: 'Secret'),
        _LegendSwatch(color: Color(0xFFB71C1C), label: 'Boss'),
        _LegendSwatch(color: Color(0xFF2E7D32), label: 'Heart (exit)'),
        _LegendSwatch(color: Color(0xFF00695C), label: 'Heart (decoy)'),
      ],
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

/// Facts panel for a generated maze: headline counts plus per-shell
/// room counts. All counts come from [MazeFacts]; nothing is editable.
class MazeFactsPanel extends StatelessWidget {
  const MazeFactsPanel({super.key, required this.facts, required this.maze});

  final MazeFacts facts;
  final Maze maze;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF00FFCC).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Maze facts — ${facts.band.name} band',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF00FFCC),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${facts.roomCount} rooms • ${facts.bossCount} bosses • '
            '${facts.secretCount} secrets • ${facts.hazardCount} hazards • '
            '${facts.heartCount} heart rooms',
          ),
          const SizedBox(height: 4),
          Text('Exit room: ${facts.exitPosition}'),
          const SizedBox(height: 8),
          const Text(
            'Rooms per shell',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 4),
          for (int shell = 0; shell <= 6; shell++)
            Text(
              'S$shell (${MazeFacts.shellBandName(shell)}): '
              '${facts.roomsPerShell[shell] ?? 0} rooms',
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }
}
