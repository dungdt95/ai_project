import 'package:flutter/material.dart';

/// Biểu tượng theo tên khai báo trong categories.json; tên lạ → biểu tượng chung.
IconData categoryIcon(String name) {
  switch (name) {
    case 'local_florist':
      return Icons.local_florist;
    case 'pets':
      return Icons.pets;
    case 'checkroom':
      return Icons.checkroom;
    case 'category':
      return Icons.category;
    default:
      return Icons.category_outlined;
  }
}
