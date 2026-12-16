/// Thông tin tệp APK cài đặt cho một kiến trúc ABI cụ thể hoặc bản mặc định.
class ApkArtifact {
  const ApkArtifact({
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    this.abi,
  });

  final String url;
  final String sha256;
  final int sizeBytes;
  final String? abi;
}

/// Thông tin phiên bản phát hành mới nhất của một ứng dụng trong `manifest.json`.
class ReleaseInfo {
  const ReleaseInfo({
    required this.appId,
    required this.appName,
    required this.latestVersion,
    required this.buildNumber,
    required this.minBuildNumber,
    required this.changelog,
    required this.publishedAt,
    required this.apkUrl,
    required this.sha256,
    required this.sizeBytes,
    this.abiArtifacts = const <String, ApkArtifact>{},
  });

  final String appId;
  final String appName;
  final String latestVersion;
  final int buildNumber;
  final int minBuildNumber;
  final String changelog;
  final DateTime? publishedAt;
  final String apkUrl;
  final String sha256;
  final int sizeBytes;
  final Map<String, ApkArtifact> abiArtifacts;

  static final RegExp _sha256Regex = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Chọn bản sao [ReleaseInfo] khớp ABI đầu tiên trong [supportedAbis],
  /// hoặc giữ nguyên bản mặc định (`this`) nếu không có ABI phù hợp.
  ReleaseInfo resolveForAbis(List<String> supportedAbis) {
    if (abiArtifacts.isEmpty || supportedAbis.isEmpty) {
      return this;
    }
    for (final rawAbi in supportedAbis) {
      final abi = rawAbi.trim();
      final artifact = abiArtifacts[abi];
      if (artifact != null) {
        return ReleaseInfo(
          appId: appId,
          appName: appName,
          latestVersion: latestVersion,
          buildNumber: buildNumber,
          minBuildNumber: minBuildNumber,
          changelog: changelog,
          publishedAt: publishedAt,
          apkUrl: artifact.url,
          sha256: artifact.sha256,
          sizeBytes: artifact.sizeBytes,
          abiArtifacts: abiArtifacts,
        );
      }
    }
    return this;
  }

  /// Phân tích dữ liệu `manifest.json` cho [appId] với kiểm tra kiểu an toàn.
  ///
  /// Ném [FormatException] với thông báo rõ ràng nếu dữ liệu thiếu hoặc sai định dạng.
  factory ReleaseInfo.fromManifestJson(
    Map<String, dynamic> root,
    String appId,
  ) {
    final trimmedAppId = appId.trim();
    if (trimmedAppId.isEmpty) {
      throw const FormatException('Mã ứng dụng (appId) không hợp lệ.');
    }

    final appsRaw = root['apps'];
    if (appsRaw is! Map) {
      throw const FormatException(
        'Dữ liệu cập nhật thiếu danh sách ứng dụng hợp lệ.',
      );
    }

    final appRaw = appsRaw[trimmedAppId];
    if (appRaw is! Map) {
      throw FormatException(
        'Không tìm thấy thông tin phát hành cho ứng dụng "$trimmedAppId".',
      );
    }

    final latestVersion = _readRequiredNonEmptyString(
      appRaw,
      'latest_version',
      'Thiếu số phiên bản mới nhất.',
    );

    final buildNumber = _readInt(
      appRaw,
      'build_number',
      minValue: 1,
      errorMessage: 'Số build phát hành không hợp lệ.',
    );

    final minBuildRaw = appRaw['min_build_number'];
    final int minBuildNumber;
    if (minBuildRaw == null) {
      minBuildNumber = 1;
    } else if (minBuildRaw is int && minBuildRaw >= 0) {
      minBuildNumber = minBuildRaw;
    } else {
      throw const FormatException('Số build tối thiểu không hợp lệ.');
    }

    final appNameRaw = appRaw['app_name'];
    final String appName;
    if (appNameRaw == null) {
      appName = trimmedAppId;
    } else if (appNameRaw is String) {
      appName = appNameRaw.trim().isEmpty ? trimmedAppId : appNameRaw.trim();
    } else {
      throw const FormatException('Tên ứng dụng trong manifest không hợp lệ.');
    }

    final changelogRaw = appRaw['changelog'];
    final String changelog;
    if (changelogRaw == null) {
      changelog = '';
    } else if (changelogRaw is String) {
      changelog = changelogRaw;
    } else {
      throw const FormatException(
          'Nội dung thay đổi (changelog) không hợp lệ.');
    }

    final publishedAtRaw = appRaw['published_at'];
    DateTime? publishedAt;
    if (publishedAtRaw is String && publishedAtRaw.trim().isNotEmpty) {
      publishedAt = DateTime.tryParse(publishedAtRaw.trim());
    } else if (publishedAtRaw != null && publishedAtRaw is! String) {
      throw const FormatException('Thời gian phát hành không hợp lệ.');
    }

    final androidRaw = appRaw['android'];
    if (androidRaw is! Map) {
      throw const FormatException('Thiếu thông tin gói cài đặt Android.');
    }

    final defaultArtifact = _parseApkArtifact(androidRaw);
    final abiArtifacts = _parseAbiArtifacts(androidRaw['abis']);

    return ReleaseInfo(
      appId: trimmedAppId,
      appName: appName,
      latestVersion: latestVersion,
      buildNumber: buildNumber,
      minBuildNumber: minBuildNumber,
      changelog: changelog,
      publishedAt: publishedAt,
      apkUrl: defaultArtifact.url,
      sha256: defaultArtifact.sha256,
      sizeBytes: defaultArtifact.sizeBytes,
      abiArtifacts: abiArtifacts,
    );
  }

  static ApkArtifact _parseApkArtifact(
    Map<dynamic, dynamic> source, {
    String? abi,
  }) {
    final apkUrl = _readRequiredNonEmptyString(
      source,
      'url',
      'Thiếu đường dẫn tải tệp APK.',
    );
    final parsedUri = Uri.tryParse(apkUrl);
    if (parsedUri == null ||
        (parsedUri.scheme != 'https' && parsedUri.scheme != 'http') ||
        parsedUri.host.isEmpty) {
      throw const FormatException(
        'Đường dẫn tải tệp APK phải sử dụng HTTP hoặc HTTPS hợp lệ.',
      );
    }

    final sha256Raw = _readRequiredNonEmptyString(
      source,
      'sha256',
      'Thiếu mã kiểm tra SHA-256 của tệp APK.',
    );
    if (!_sha256Regex.hasMatch(sha256Raw)) {
      throw const FormatException(
        'Mã kiểm tra SHA-256 phải gồm đúng 64 ký tự thập lục phân.',
      );
    }

    final sizeRaw = source['size_bytes'];
    final int sizeBytes;
    if (sizeRaw == null) {
      sizeBytes = 0;
    } else if (sizeRaw is int && sizeRaw >= 0) {
      sizeBytes = sizeRaw;
    } else {
      throw const FormatException('Dung lượng tệp APK không hợp lệ.');
    }

    return ApkArtifact(
      url: apkUrl,
      sha256: sha256Raw.toLowerCase(),
      sizeBytes: sizeBytes,
      abi: abi,
    );
  }

  static Map<String, ApkArtifact> _parseAbiArtifacts(Object? abisRaw) {
    if (abisRaw == null) {
      return const <String, ApkArtifact>{};
    }
    if (abisRaw is! Map) {
      throw const FormatException('Danh sách biến thể ABI không hợp lệ.');
    }

    final parsed = <String, ApkArtifact>{};
    for (final entry in abisRaw.entries) {
      final rawKey = entry.key;
      if (rawKey is! String || rawKey.trim().isEmpty) {
        throw const FormatException('Tên ABI trong manifest không hợp lệ.');
      }
      final abiName = rawKey.trim();
      final value = entry.value;
      if (value is! Map) {
        throw FormatException(
          'Thông tin gói APK cho ABI "$abiName" không hợp lệ.',
        );
      }
      parsed[abiName] = _parseApkArtifact(value, abi: abiName);
    }
    return Map<String, ApkArtifact>.unmodifiable(parsed);
  }

  static String _readRequiredNonEmptyString(
    Map<dynamic, dynamic> source,
    String key,
    String errorMessage,
  ) {
    final value = source[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(errorMessage);
    }
    return value.trim();
  }

  static int _readInt(
    Map<dynamic, dynamic> source,
    String key, {
    required int minValue,
    required String errorMessage,
  }) {
    final value = source[key];
    if (value is! int || value < minValue) {
      throw FormatException(errorMessage);
    }
    return value;
  }
}
