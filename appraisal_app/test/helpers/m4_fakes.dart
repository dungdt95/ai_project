import 'dart:io';
import 'dart:typed_data';

import 'package:appraisal_app/core/platform/backup_file_picker.dart';
import 'package:appraisal_app/data/backup_service.dart';
import 'package:appraisal_app/data/report_content.dart';
import 'package:appraisal_app/data/report_service.dart';
import 'package:appraisal_app/data/share_service.dart';
import 'package:appraisal_app/features/report/pdf_printer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

class FakeDatabase extends Fake implements Database {}

class SharedCall {
  const SharedCall(this.path, this.mimeType, this.subject);

  final String path;
  final String mimeType;
  final String? subject;
}

class FakeShareService implements ShareService {
  final List<SharedCall> calls = [];
  Object? error;

  @override
  Future<void> shareFile({
    required String path,
    required String mimeType,
    String? subject,
  }) async {
    final e = error;
    if (e != null) throw e;
    calls.add(SharedCall(path, mimeType, subject));
  }
}

class FakeBackupFilePicker implements BackupFilePicker {
  FakeBackupFilePicker(this.path);

  String? path;
  Object? error;
  int picks = 0;

  @override
  Future<String?> pickBackupFile() async {
    picks++;
    final e = error;
    if (e != null) throw e;
    return path;
  }
}

class FakeBackupService extends Fake implements BackupService {
  FakeBackupService({required this.database});

  final Database database;
  BackupManifest manifest = const BackupManifest(
    createdAt: '2026-12-05T02:30:00.000Z',
    dbVersion: 1,
    itemCount: 2,
    photoCount: 5,
  );
  Object? createError;
  Object? inspectError;
  Object? restoreError;
  bool restoreSucceeds = true;
  int creates = 0;
  final List<String> inspected = [];
  final List<String> restored = [];
  final List<String> discarded = [];

  @override
  Future<BackupResult> createBackup({
    void Function(BackupProgress progress)? onProgress,
  }) async {
    creates++;
    final e = createError;
    if (e != null) throw e;
    onProgress?.call(const BackupProgress('Đang nén dữ liệu…', 0.5));
    return BackupResult(
      file: File('/tmp/giamdinh-backup-test.zip'),
      manifest: manifest,
      sizeBytes: 3 * 1024 * 1024,
    );
  }

  @override
  Future<BackupManifest> inspect(String zipPath) async {
    inspected.add(zipPath);
    final e = inspectError;
    if (e != null) throw e;
    return manifest;
  }

  @override
  Future<RestoreOutcome> restore(
    String zipPath, {
    void Function(BackupProgress progress)? onProgress,
  }) async {
    restored.add(zipPath);
    final e = restoreError;
    if (e != null) throw e;
    return RestoreOutcome(
      restored: restoreSucceeds,
      database: database,
      manifest: manifest,
      message: restoreSucceeds
          ? 'Đã khôi phục ${manifest.itemCount} hồ sơ và ${manifest.photoCount} ảnh.'
          : 'Không khôi phục được dữ liệu. Dữ liệu cũ đã được giữ nguyên.',
    );
  }

  @override
  Future<void> discardIfTemporary(String path) async => discarded.add(path);
}

class FakePdfPrinter implements PdfPrinter {
  final List<String> printed = [];
  Object? printError;

  @override
  Widget preview(Uint8List bytes, String fileName) =>
      Center(child: Text('PREVIEW ${bytes.length}'));

  @override
  Future<void> printPdf(Uint8List bytes, String fileName) async {
    final e = printError;
    if (e != null) throw e;
    printed.add(fileName);
  }
}

class FakeReportService extends Fake implements ReportService {
  List<ReportCheckOption> options = const [
    ReportCheckOption(checkId: 'c2', createdAt: 1796000000000),
    ReportCheckOption(checkId: 'c1', createdAt: 1790000000000),
  ];
  Object? optionsError;
  final List<String?> built = [];
  int generated = 0;
  int failGenerateTimes = 0;
  final Uint8List pdf = Uint8List.fromList('%PDF-1.4 fake'.codeUnits);

  @override
  Future<List<ReportCheckOption>> doneChecks(String itemId) async {
    final e = optionsError;
    if (e != null) throw e;
    return options;
  }

  @override
  Future<ReportContent> buildContent(String itemId, {String? checkId}) async {
    built.add(checkId);
    return ReportContent(
      itemId: itemId,
      title: 'Hồ sơ thử',
      infoLines: const [],
      banners: const [],
      photos: const [],
      sections: const [],
      disclaimer: const [],
      exportedAtText: '',
    );
  }

  @override
  Future<Uint8List> generatePdf(ReportContent content) async {
    generated++;
    if (failGenerateTimes > 0) {
      failGenerateTimes--;
      throw StateError('lỗi giả lập');
    }
    return pdf;
  }

  @override
  Future<File> writeTemp(Uint8List bytes) async =>
      File('/tmp/bao-cao-giamdinh-20261205.pdf');

  @override
  String fileName() => 'bao-cao-giamdinh-20261205.pdf';
}
