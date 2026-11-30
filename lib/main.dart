import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const ClockworkPuzzleApp());
}

class ClockworkPuzzleApp extends StatelessWidget {
  const ClockworkPuzzleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Clockwork Gear Puzzle',
      theme: ThemeData.dark(useMaterial3: true),
      home: const GearPuzzleScreen(),
    );
  }
}

enum GearSize { small, medium, large }

extension GearSizeProps on GearSize {
  double get radius {
    switch (this) {
      case GearSize.small:
        return 0.085;
      case GearSize.medium:
        return 0.125;
      case GearSize.large:
        return 0.165;
    }
  }

  int get teeth {
    switch (this) {
      case GearSize.small:
        return 8;
      case GearSize.medium:
        return 12;
      case GearSize.large:
        return 16;
    }
  }

  String get label {
    switch (this) {
      case GearSize.small:
        return 'Small (8T)';
      case GearSize.medium:
        return 'Medium (12T)';
      case GearSize.large:
        return 'Large (16T)';
    }
  }
}

class _GearNode {
  final String id;
  final Offset pos; // normalized 0..1
  final bool isDriver;
  final bool isTarget;
  final bool isFixed;
  GearSize? size;
  double angle = 0.0;
  double angularVel = 0.0;
  bool jammed = false;

  _GearNode({
    required this.id,
    required this.pos,
    this.isDriver = false,
    this.isTarget = false,
    this.isFixed = false,
    this.size,
  });
}

class GearPuzzleScreen extends StatefulWidget {
  const GearPuzzleScreen({super.key});

  @override
  State<GearPuzzleScreen> createState() => _GearPuzzleScreenState();
}

class _GearPuzzleScreenState extends State<GearPuzzleScreen> {
  int _levelIndex = 0;
  GearSize _selectedBrush = GearSize.medium;
  late List<_GearNode> _nodes;
  bool _levelSolved = false;
  Timer? _loop;

  List<List<_GearNode>> _buildLevels() {
    return [
      // Level 1: Direct bridge
      [
        _GearNode(
          id: 'd',
          pos: const Offset(0.24, 0.50),
          isDriver: true,
          isFixed: true,
          size: GearSize.medium,
        ),
        _GearNode(id: 'p1', pos: const Offset(0.50, 0.50)),
        _GearNode(
          id: 't',
          pos: const Offset(0.76, 0.50),
          isTarget: true,
          isFixed: true,
          size: GearSize.medium,
        ),
      ],
      // Level 2: Angled transmission
      [
        _GearNode(
          id: 'd',
          pos: const Offset(0.22, 0.30),
          isDriver: true,
          isFixed: true,
          size: GearSize.large,
        ),
        _GearNode(id: 'p1', pos: const Offset(0.45, 0.44)),
        _GearNode(id: 'p2', pos: const Offset(0.65, 0.58)),
        _GearNode(
          id: 't',
          pos: const Offset(0.82, 0.72),
          isTarget: true,
          isFixed: true,
          size: GearSize.small,
        ),
      ],
      // Level 3: Avoid obstacle peg
      [
        _GearNode(
          id: 'd',
          pos: const Offset(0.22, 0.72),
          isDriver: true,
          isFixed: true,
          size: GearSize.medium,
        ),
        _GearNode(id: 'p1', pos: const Offset(0.42, 0.56)),
        _GearNode(id: 'p2', pos: const Offset(0.50, 0.30)),
        _GearNode(id: 'p3', pos: const Offset(0.73, 0.36)),
        _GearNode(
          id: 't',
          pos: const Offset(0.80, 0.62),
          isTarget: true,
          isFixed: true,
          size: GearSize.medium,
        ),
      ],
      // Level 4: Step-up gear train
      [
        _GearNode(
          id: 'd',
          pos: const Offset(0.20, 0.25),
          isDriver: true,
          isFixed: true,
          size: GearSize.small,
        ),
        _GearNode(id: 'p1', pos: const Offset(0.41, 0.25)),
        _GearNode(id: 'p2', pos: const Offset(0.62, 0.43)),
        _GearNode(id: 'p3', pos: const Offset(0.43, 0.64)),
        _GearNode(id: 'p4', pos: const Offset(0.65, 0.76)),
        _GearNode(
          id: 't',
          pos: const Offset(0.84, 0.76),
          isTarget: true,
          isFixed: true,
          size: GearSize.small,
        ),
      ],
      // Level 5: Grand Clockwork
      [
        _GearNode(
          id: 'd',
          pos: const Offset(0.20, 0.50),
          isDriver: true,
          isFixed: true,
          size: GearSize.large,
        ),
        _GearNode(id: 'p1', pos: const Offset(0.43, 0.33)),
        _GearNode(id: 'p2', pos: const Offset(0.43, 0.67)),
        _GearNode(id: 'p3', pos: const Offset(0.64, 0.50)),
        _GearNode(
          id: 't',
          pos: const Offset(0.84, 0.50),
          isTarget: true,
          isFixed: true,
          size: GearSize.small,
        ),
      ],
    ];
  }

  @override
  void initState() {
    super.initState();
    _loadLevel(0);
    _loop = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      _tickMechanics();
    });
  }

  void _loadLevel(int idx) {
    final levels = _buildLevels();
    _levelIndex = idx % levels.length;
    _nodes = levels[_levelIndex];
    _levelSolved = false;
    _recomputeKinematics();
    setState(() {});
  }

  void _recomputeKinematics() {
    for (final n in _nodes) {
      n.angularVel = 0.0;
      n.jammed = false;
    }

    final driver = _nodes.firstWhere((n) => n.isDriver);
    driver.angularVel = 0.035;

    final visited = <String>{driver.id};
    final queue = <_GearNode>[driver];

    while (queue.isNotEmpty) {
      final curr = queue.removeAt(0);
      if (curr.size == null) continue;

      for (final other in _nodes) {
        if (other.id == curr.id || other.size == null) continue;
        final dist = (curr.pos - other.pos).distance;
        final idealDist = curr.size!.radius + other.size!.radius;

        // Overlapping gears jam the mechanism
        if (dist < idealDist - 0.024) {
          curr.jammed = true;
          other.jammed = true;
          continue;
        }

        // Meshing tolerance
        if ((dist - idealDist).abs() <= 0.024) {
          final ratio = curr.size!.teeth / other.size!.teeth;
          final expectedVel = -curr.angularVel * ratio;

          if (!visited.contains(other.id)) {
            visited.add(other.id);
            other.angularVel = expectedVel;
            queue.add(other);
          } else if ((other.angularVel - expectedVel).abs() > 0.002) {
            // Conflicting rotation direction -> gear lock!
            curr.jammed = true;
            other.jammed = true;
          }
        }
      }
    }

    final anyJam = _nodes.any((n) => n.jammed);
    if (anyJam) {
      for (final n in _nodes) {
        n.angularVel = 0.0;
      }
      _levelSolved = false;
      return;
    }

    final target = _nodes.firstWhere((n) => n.isTarget);
    _levelSolved = target.angularVel.abs() > 0.001;
  }

  void _tickMechanics() {
    bool moving = false;
    for (final n in _nodes) {
      if (n.angularVel != 0.0) {
        n.angle += n.angularVel;
        moving = true;
      }
    }
    if (moving) setState(() {});
  }

  void _onCanvasTap(Offset localPos, Size boxSize) {
    final tapNorm = Offset(
      localPos.dx / boxSize.width,
      localPos.dy / boxSize.height,
    );

    _GearNode? nearest;
    double bestDist = 0.14;
    for (final n in _nodes) {
      if (n.isFixed) continue;
      final d = (n.pos - tapNorm).distance;
      if (d < bestDist) {
        bestDist = d;
        nearest = n;
      }
    }

    if (nearest != null) {
      HapticFeedback.lightImpact();
      setState(() {
        if (nearest!.size == _selectedBrush) {
          nearest.size = null;
        } else {
          nearest.size = _selectedBrush;
        }
        _recomputeKinematics();
        if (_levelSolved) {
          HapticFeedback.mediumImpact();
        }
      });
    }
  }

  @override
  void dispose() {
    _loop?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isJammed = _nodes.any((n) => n.jammed);

    return Scaffold(
      backgroundColor: const Color(0xFF171310),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'Clockwork Gear Puzzle',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () => _loadLevel(_levelIndex),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Reset Level',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _statusChip(
                  'LEVEL ${_levelIndex + 1} / 5',
                  const Color(0xFFF59E0B),
                ),
                _statusChip(
                  isJammed
                      ? 'GEAR JAMMED!'
                      : _levelSolved
                      ? 'MECHANISM ACTIVE!'
                      : 'CONNECT TO GOLD GEAR',
                  isJammed
                      ? const Color(0xFFEF4444)
                      : _levelSolved
                      ? const Color(0xFF10B981)
                      : Colors.white70,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final boxSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return GestureDetector(
                        onTapDown: (d) =>
                            _onCanvasTap(d.localPosition, boxSize),
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF231D18),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: const Color(0xFF44372C),
                              width: 2,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: CustomPaint(
                              painter: _ClockworkPainter(nodes: _nodes),
                              size: Size.infinite,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_levelSolved)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _loadLevel(_levelIndex + 1),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text(
                      'NEXT MECHANISM',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: GearSize.values.map((g) {
                return ChoiceChip(
                  selected: _selectedBrush == g,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedBrush = g);
                  },
                  label: Text(
                    g.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            const Text(
              'Select a gear size below, then tap empty brass pins to mount or remove',
              style: TextStyle(fontSize: 11.5, color: Colors.white60),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF231D18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF44372C)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12.5,
          color: color,
        ),
      ),
    );
  }
}

class _ClockworkPainter extends CustomPainter {
  final List<_GearNode> nodes;

  _ClockworkPainter({required this.nodes});

  @override
  void paint(Canvas canvas, Size size) {
    // Blueprint grid
    final gridPaint = Paint()
      ..color = Colors.amber.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 32) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += 32) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (final n in nodes) {
      final center = Offset(n.pos.dx * size.width, n.pos.dy * size.height);
      if (n.size == null) {
        // Empty brass mounting peg
        canvas.drawCircle(
          center,
          14,
          Paint()
            ..color = Colors.amber.withValues(alpha: 0.14)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        canvas.drawCircle(center, 5, Paint()..color = const Color(0xFF927556));
      } else {
        final r = n.size!.radius * size.width;
        final color = n.jammed
            ? const Color(0xFFEF4444)
            : n.isDriver
            ? const Color(0xFF38BDF8)
            : n.isTarget
            ? const Color(0xFFF59E0B)
            : const Color(0xFFD97706);

        _drawGear(
          canvas: canvas,
          center: center,
          radius: r,
          teeth: n.size!.teeth,
          angle: n.angle,
          color: color,
        );
      }
    }
  }

  void _drawGear({
    required Canvas canvas,
    required Offset center,
    required double radius,
    required int teeth,
    required double angle,
    required Color color,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);

    final toothDepth = 7.0;
    final innerR = radius - toothDepth * 0.5;
    final outerR = radius + toothDepth * 0.5;

    final path = Path();
    final step = (2 * pi) / teeth;

    for (int i = 0; i < teeth; i++) {
      final a0 = i * step;
      final a1 = a0 + step * 0.22;
      final a2 = a0 + step * 0.32;
      final a3 = a0 + step * 0.68;
      final a4 = a0 + step * 0.78;

      final p0 = Offset(cos(a0) * innerR, sin(a0) * innerR);
      final p1 = Offset(cos(a1) * innerR, sin(a1) * innerR);
      final p2 = Offset(cos(a2) * outerR, sin(a2) * outerR);
      final p3 = Offset(cos(a3) * outerR, sin(a3) * outerR);
      final p4 = Offset(cos(a4) * innerR, sin(a4) * innerR);

      if (i == 0) {
        path.moveTo(p0.dx, p0.dy);
      } else {
        path.lineTo(p0.dx, p0.dy);
      }
      path
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..lineTo(p4.dx, p4.dy);
    }
    path.close();

    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.85));
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Spokes & axle hub
    canvas.drawCircle(
      Offset.zero,
      innerR * 0.62,
      Paint()..color = const Color(0xFF1F1915),
    );
    for (int s = 0; s < 4; s++) {
      final sa = s * pi / 2;
      canvas.drawLine(
        Offset.zero,
        Offset(cos(sa) * innerR * 0.65, sin(sa) * innerR * 0.65),
        Paint()
          ..color = color
          ..strokeWidth = 4,
      );
    }
    canvas.drawCircle(Offset.zero, 7, Paint()..color = const Color(0xFFE5E7EB));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ClockworkPainter oldDelegate) => true;
}
