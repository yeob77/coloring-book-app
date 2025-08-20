import 'package:flutter/material.dart';
import 'library_screen.dart';

void main() {
  runApp(const ColoringBookApp());
}

class ColoringBookApp extends StatelessWidget {
  const ColoringBookApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Coloring Book',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: const LibraryScreen(), // Set the LibraryScreen as the home screen
      debugShowCheckedModeBanner: false,
    );
  }
}