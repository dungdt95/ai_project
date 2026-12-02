import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/features/library/domain/title_cleaner.dart';

void main() {
  String t(String title, [String artist = 'Kênh']) =>
      cleanYoutubeTitle(title, artist).title;

  test('bỏ (Official MV) / [Official Music Video]', () {
    expect(t('Em Của Ngày Hôm Qua (Official MV)'), 'Em Của Ngày Hôm Qua');
    expect(t('Shape of You [Official Music Video]'), 'Shape of You');
  });

  test('bỏ lyrics/audio/visualizer, không phân biệt hoa thường', () {
    expect(t('Song (LYRICS)'), 'Song');
    expect(t('Song [Lyric Video]'), 'Song');
    expect(t('Song (Official Audio)'), 'Song');
    expect(t('Song (visualizer)'), 'Song');
    expect(t('Song (Lyrics Video)'), 'Song');
  });

  test('bỏ (MV), [4K], [Official M/V]', () {
    expect(t('Song (MV)'), 'Song');
    expect(t('Song [4K]'), 'Song');
    expect(t('Song [Official M/V]'), 'Song');
  });

  test('giữ (Live) và ngoặc có nghĩa khác', () {
    expect(t('Song (Live)'), 'Song (Live)');
    expect(t('Song (feat. Ai Đó)'), 'Song (feat. Ai Đó)');
    expect(t('Song (Official Live Video)'), 'Song (Official Live Video)');
  });

  test('cắt phần sau dấu |', () {
    expect(t('Chạy Ngay Đi | Nhạc trẻ hay nhất 2024'), 'Chạy Ngay Đi');
    expect(t('Song (Official MV) | Sơn Tùng M-TP'), 'Song');
  });

  test('bỏ hashtag cuối', () {
    expect(t('Song #nhactre #lofi'), 'Song');
  });

  test('tách "Ca sĩ - Bài hát" khi artist là Unknown/rỗng', () {
    final r = cleanYoutubeTitle(
        'Sơn Tùng M-TP - Hãy Trao Cho Anh (Official MV)', 'Unknown');
    expect(r.artist, 'Sơn Tùng M-TP');
    expect(r.title, 'Hãy Trao Cho Anh');
    expect(cleanYoutubeTitle('A - B', '').artist, 'A');
  });

  test('tách khi artist là kênh VEVO / Official', () {
    final r = cleanYoutubeTitle('Adele - Hello (Official Video)', 'AdeleVEVO');
    expect((r.artist, r.title), ('Adele', 'Hello'));
    final o = cleanYoutubeTitle('Đen - Bài Này Chill Phết', 'Đen Vâu Official');
    expect((o.artist, o.title), ('Đen', 'Bài Này Chill Phết'));
  });

  test('kênh "X - Topic" lấy X làm nghệ sĩ, giữ nguyên tiêu đề', () {
    final r = cleanYoutubeTitle('Lemon Tree', "Fool's Garden - Topic");
    expect((r.artist, r.title), ("Fool's Garden", 'Lemon Tree'));
    final r2 = cleanYoutubeTitle('Song - Remastered', 'Band - Topic');
    expect((r2.artist, r2.title), ('Band', 'Song - Remastered'));
  });

  test('không tách khi artist là nghệ sĩ thật', () {
    final r = cleanYoutubeTitle('Live - Part 2', 'Taylor Swift');
    expect((r.artist, r.title), ('Taylor Swift', 'Live - Part 2'));
  });

  test('gộp khoảng trắng, trim', () {
    expect(t('  Song   Name   (Official MV)  '), 'Song Name');
  });

  test('không bao giờ trả title rỗng', () {
    expect(t('(Official MV)'), '(Official MV)');
    expect(t('[HD] | abc'), '[HD] | abc');
  });
}
