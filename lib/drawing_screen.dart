import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:collection'; // For Queue
import 'dart:math'; // For Point
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:universal_html/html.dart' as html;
import 'package:image/image.dart' as img; // Import image package

enum BrushType { pen, marker, fill } // Added fill, removed crayon

// Reverted DrawnPath
class DrawnPath {
  final Path path;
  final Paint paint;
  DrawnPath({required this.path, required this.paint});
}

class DrawingCanvas extends StatefulWidget {
  final String imagePath;

  const DrawingCanvas({super.key, required this.imagePath});

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final GlobalKey _globalKey = GlobalKey();
  final List<DrawnPath> _paths = [];
  final List<DrawnPath> _undonePaths = [];
  Path? _currentPath;
  // Removed _currentCrayonPoints
  Paint _currentPaint = _createPaint(Colors.black, 5.0, BrushType.pen);
  Color _currentColor = Colors.black;
  double _currentStrokeWidth = 5.0;
  bool _isPanning = false;
  BrushType _currentBrush = BrushType.pen; // Default to pen
  ui.Image? _filledImage; // New state variable for filled image

  static Paint _createPaint(Color color, double strokeWidth, BrushType brushType) {
    Paint paint = Paint();
    switch (brushType) {
      case BrushType.pen:
        paint.color = color;
        paint.strokeWidth = strokeWidth;
        paint.strokeCap = StrokeCap.round;
        paint.style = PaintingStyle.stroke;
        break;
      case BrushType.marker:
        paint.color = color.withOpacity(0.3);
        paint.strokeWidth = strokeWidth * 2;
        paint.strokeCap = StrokeCap.round;
        paint.style = PaintingStyle.stroke;
        break;
      case BrushType.fill:
        paint.color = color; // Fill color
        paint.style = PaintingStyle.fill; // For filling shapes
        break;
    }
    return paint;
  }

  Future<void> _saveImage() async {
    try {
      RenderRepaintBoundary boundary =
          _globalKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      Uint8List pngBytes = byteData!.buffer.asUint8List();

      final blob = html.Blob([pngBytes]);
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute("download", "coloring_art.png")
        ..click();
      html.Url.revokeObjectUrl(url);
    } catch (e) {
      print('Error saving image: $e');
    }
  }

  void _startPath(Offset offset) {
    setState(() {
      if (_currentBrush == BrushType.fill) {
        _performFill(offset);
      } else {
        _currentPath = Path()..moveTo(offset.dx, offset.dy);
      }
      _currentPaint = _createPaint(_currentColor, _currentStrokeWidth, _currentBrush);
    });
  }

  void _updatePath(Offset offset) {
    setState(() {
      if (_currentBrush != BrushType.fill) {
        _currentPath?.lineTo(offset.dx, offset.dy);
      }
    });
  }

  void _endPath() {
    setState(() {
      if (_currentBrush != BrushType.fill) {
        if (_currentPath != null) {
          _paths.add(DrawnPath(path: _currentPath!, paint: _currentPaint));
          _undonePaths.clear();
        }
        _currentPath = null;
      }
    });
  }

  // Flood Fill Algorithm Implementation
  Future<void> _performFill(Offset offset) async {
    if (_isPanning) return; // Don't fill if in panning mode

    try {
      RenderRepaintBoundary boundary = _globalKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 1.0); // Capture current rendered state
      ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      Uint8List pngBytes = byteData!.buffer.asUint8List();

      img.Image? baseImage = img.decodePng(pngBytes);
      if (baseImage == null) {
        print('Failed to decode image for fill.');
        return;
      }

      // Convert tap offset to image pixel coordinates
      // Need to account for BoxFit.contain if image is not filling the whole boundary
      // For simplicity, assume image is scaled to fit and fill is relative to boundary
      final double scaleX = baseImage.width / boundary.size.width;
      final double scaleY = baseImage.height / boundary.size.height;
      final int startX = (offset.dx * scaleX).toInt();
      final int startY = (offset.dy * scaleY).toInt();

      if (startX < 0 || startX >= baseImage.width || startY < 0 || startY >= baseImage.height) {
        print('Tap outside image bounds for fill.');
        return;
      }

      int targetColor = baseImage.getPixelSafe(startX, startY);
      int fillColor = img.getColor(_currentColor.red, _currentColor.green, _currentColor.blue, _currentColor.alpha);

      if (targetColor == fillColor) return; // Don't fill if target is already fill color

      final Queue<Point<int>> queue = Queue();
      queue.add(Point(startX, startY));

      // Directions for 4-directional flood fill
      final List<Point<int>> directions = [
        Point(0, 1), Point(0, -1), Point(1, 0), Point(-1, 0)
      ];

      while (queue.isNotEmpty) {
        final Point<int> p = queue.removeFirst();
        final int x = p.x;
        final int y = p.y;

        // Check bounds and color
        if (x >= 0 && x < baseImage.width && y >= 0 && y < baseImage.height) {
          int currentColor = baseImage.getPixelSafe(x, y);
          if (currentColor == targetColor) {
            baseImage.setPixelSafe(x, y, fillColor); // Set new color

            // Add neighbors to queue
            for (final dir in directions) {
              queue.add(Point(x + dir.x, y + dir.y));
            }
          }
        }
      }

      // Convert back to ui.Image
      ui.Image filledUiImage = await _convertImageToUiImage(baseImage);

      setState(() {
        _filledImage = filledUiImage;
        _paths.clear(); // Clear existing paths if a fill occurs
        _undonePaths.clear();
      });

    } catch (e) {
      print('Error performing fill: $e');
    }
  }

  // Helper to convert img.Image to ui.Image
  Future<ui.Image> _convertImageToUiImage(img.Image image) async {
    ui.Codec codec = await ui.instantiateImageCodec(Uint8List.fromList(img.encodePng(image)));
    ui.FrameInfo frameInfo = await codec.getNextFrame();
    return frameInfo.image;
  }

  void _changeColor(Color color) {
    setState(() {
      _currentColor = color;
    });
  }

  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('색상 선택'),
          content: SingleChildScrollView(
            child: ColorPicker(
              pickerColor: _currentColor,
              onColorChanged: _changeColor,
              pickerAreaHeightPercent: 0.8,
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('선택'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _changeStrokeWidth(double width) {
    setState(() {
      _currentStrokeWidth = width;
    });
  }

  void _clearCanvas() {
    setState(() {
      _paths.clear();
      _undonePaths.clear();
    });
  }

  void _undo() {
    if (_paths.isNotEmpty) {
      setState(() {
        _undonePaths.add(_paths.removeLast());
      });
    }
  }

  void _redo() {
    if (_undonePaths.isNotEmpty) {
      setState(() {
        _paths.add(_undonePaths.removeLast());
      });
    }
  }

  void _togglePanning(bool isPanning) {
    setState(() {
      _isPanning = isPanning;
    });
  }

  void _changeBrush(BrushType newBrush) {
    setState(() {
      _currentBrush = newBrush;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('컬러링 - ${_currentBrush.name}')), // Show current brush
      backgroundColor: Colors.white,
      body: RepaintBoundary(
        key: _globalKey,
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          scaleEnabled: _isPanning,
          child: Stack(
            children: [
              Image.asset(
                widget.imagePath,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.contain,
              ),
              if (_filledImage != null) // Draw the filled image if available
                Positioned.fill(
                  child: RawImage(
                    image: _filledImage,
                    fit: BoxFit.contain,
                  ),
                ),
              IgnorePointer(
                ignoring: _isPanning || _currentBrush == BrushType.fill, // Ignore drawing gestures if fill tool is selected
                child: GestureDetector(
                  onPanDown: (details) => _startPath(details.localPosition),
                  onPanUpdate: (details) => _updatePath(details.localPosition),
                  onPanEnd: (_) => _endPath(),
                  child: CustomPaint(
                    painter: CanvasPainter(
                        paths: _paths,
                        currentPath: _currentPath,
                        currentPaint: _currentPaint),
                    size: Size.infinite,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(icon: Icon(Icons.edit, color: !_isPanning ? Theme.of(context).primaryColor : Colors.grey), onPressed: () => _togglePanning(false)),
                IconButton(icon: Icon(Icons.pan_tool, color: _isPanning ? Theme.of(context).primaryColor : Colors.grey), onPressed: () => _togglePanning(true)),
                IconButton(icon: const Icon(Icons.undo), onPressed: _undo),
                IconButton(icon: const Icon(Icons.redo), onPressed: _redo),
                IconButton(icon: const Icon(Icons.color_lens_outlined), onPressed: _showColorPicker),
                
                // Updated PopupMenuButton for brush selection
                PopupMenuButton<BrushType>(
                  icon: const Icon(Icons.brush_outlined),
                  onSelected: (BrushType result) {
                    _changeBrush(result);
                  },
                  itemBuilder: (BuildContext context) => <PopupMenuEntry<BrushType>>[
                    PopupMenuItem<BrushType>(
                      value: BrushType.pen,
                      child: Row(children: [Icon(Icons.edit), Text(' 펜')]),
                    ),
                    PopupMenuItem<BrushType>(
                      value: BrushType.marker,
                      child: Row(children: [Icon(Icons.brush), Text(' 마카')]),
                    ),
                    PopupMenuItem<BrushType>(
                      value: BrushType.fill,
                      child: Row(children: [Icon(Icons.format_paint), Text(' 채우기')]), // Added fill option
                    ),
                  ],
                ),

                IconButton(icon: const Icon(Icons.edit_off_outlined), onPressed: () => _changeColor(Colors.white)),
                IconButton(icon: const Icon(Icons.save_alt_outlined), onPressed: _saveImage),
                IconButton(icon: const Icon(Icons.delete_forever), onPressed: _clearCanvas),
              ],
            ),
            Row(
              children: [
                const Text('  굵기:'),
                Expanded(
                  child: Slider(
                    value: _currentStrokeWidth,
                    min: 1.0,
                    max: 30.0,
                    onChanged: _changeStrokeWidth,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CanvasPainter extends CustomPainter {
  final List<DrawnPath> paths;
  final Path? currentPath;
  final Paint currentPaint;

  CanvasPainter({
    required this.paths,
    this.currentPath,
    required this.currentPaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw all completed paths
    for (final drawnPath in paths) {
      canvas.drawPath(drawnPath.path!, drawnPath.paint);
    }

    // Draw the path currently being drawn
    if (currentPath != null) {
      canvas.drawPath(currentPath!, currentPaint);
    }
  }

  @override
  bool shouldRepaint(CanvasPainter oldDelegate) => true;
}
