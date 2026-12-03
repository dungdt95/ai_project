import 'package:flutter/material.dart';

import '../../models/recipe_enums.dart';

String categoryLabel(RecipeCategory c) => switch (c) {
  RecipeCategory.man => 'Món mặn',
  RecipeCategory.canh => 'Canh',
  RecipeCategory.xao => 'Món xào',
  RecipeCategory.sang => 'Bữa sáng',
  RecipeCategory.trangMieng => 'Tráng miệng',
  RecipeCategory.khac => 'Món khác',
};

String regionLabel(RecipeRegion r) => switch (r) {
  RecipeRegion.bac => 'Miền Bắc',
  RecipeRegion.trung => 'Miền Trung',
  RecipeRegion.nam => 'Miền Nam',
  RecipeRegion.chung => 'Mọi miền',
};

String difficultyLabel(Difficulty d) => switch (d) {
  Difficulty.easy => 'Dễ',
  Difficulty.medium => 'Vừa',
  Difficulty.hard => 'Khó',
};

String sourceLabel(RecipeSource s) => switch (s) {
  RecipeSource.builtin => 'Có sẵn',
  RecipeSource.aiSaved => 'AI đã lưu',
  RecipeSource.userCustom => 'Của tôi',
};

IconData categoryIcon(RecipeCategory c) => switch (c) {
  RecipeCategory.man => Icons.dinner_dining,
  RecipeCategory.canh => Icons.soup_kitchen,
  RecipeCategory.xao => Icons.local_fire_department,
  RecipeCategory.sang => Icons.free_breakfast,
  RecipeCategory.trangMieng => Icons.icecream,
  RecipeCategory.khac => Icons.restaurant,
};

Color categoryColor(RecipeCategory c) => switch (c) {
  RecipeCategory.man => const Color(0xFFB5541C),
  RecipeCategory.canh => const Color(0xFF2E7D6B),
  RecipeCategory.xao => const Color(0xFF7A9A1F),
  RecipeCategory.sang => const Color(0xFFD99A00),
  RecipeCategory.trangMieng => const Color(0xFFC2557A),
  RecipeCategory.khac => const Color(0xFF6B5B95),
};

String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes phút';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h giờ' : '$h giờ $m phút';
}
