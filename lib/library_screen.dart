import 'package:flutter/material.dart';
import './drawing_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  // For now, we'll hardcode the list of images.
  final List<String> _imagePaths = const [
    'assets/coloring_page.png',
    'assets/image_2.png',
    'assets/image_3.png',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('컬러링 도안 선택'),
        backgroundColor: Colors.blueGrey,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(8.0),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, // Show 2 images per row
          crossAxisSpacing: 8.0,
          mainAxisSpacing: 8.0,
        ),
        itemCount: _imagePaths.length,
        itemBuilder: (context, index) {
          final imagePath = _imagePaths[index];
          return GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DrawingCanvas(imagePath: imagePath),
                ),
              );
            },
            child: Card(
              elevation: 4.0,
              child: Image.asset(imagePath, fit: BoxFit.cover),
            ),
          );
        },
      ),
    );
  }
}
