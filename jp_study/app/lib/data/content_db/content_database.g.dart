// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'content_database.dart';

// ignore_for_file: type=lint
class $PacksTable extends Packs with TableInfo<$PacksTable, PackRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PacksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<String> version = GeneratedColumn<String>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packTypeMeta = const VerificationMeta(
    'packType',
  );
  @override
  late final GeneratedColumn<String> packType = GeneratedColumn<String>(
    'pack_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jlptLevelMeta = const VerificationMeta(
    'jlptLevel',
  );
  @override
  late final GeneratedColumn<String> jlptLevel = GeneratedColumn<String>(
    'jlpt_level',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _driveFileIdMeta = const VerificationMeta(
    'driveFileId',
  );
  @override
  late final GeneratedColumn<String> driveFileId = GeneratedColumn<String>(
    'drive_file_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _md5Meta = const VerificationMeta('md5');
  @override
  late final GeneratedColumn<String> md5 = GeneratedColumn<String>(
    'md5',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isEnabledMeta = const VerificationMeta(
    'isEnabled',
  );
  @override
  late final GeneratedColumn<bool> isEnabled = GeneratedColumn<bool>(
    'is_enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaDirMeta = const VerificationMeta(
    'mediaDir',
  );
  @override
  late final GeneratedColumn<String> mediaDir = GeneratedColumn<String>(
    'media_dir',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _installedAtMeta = const VerificationMeta(
    'installedAt',
  );
  @override
  late final GeneratedColumn<int> installedAt = GeneratedColumn<int>(
    'installed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    packId,
    name,
    version,
    packType,
    jlptLevel,
    source,
    driveFileId,
    md5,
    isEnabled,
    sizeBytes,
    mediaDir,
    installedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'packs';
  @override
  VerificationContext validateIntegrity(
    Insertable<PackRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('pack_type')) {
      context.handle(
        _packTypeMeta,
        packType.isAcceptableOrUnknown(data['pack_type']!, _packTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_packTypeMeta);
    }
    if (data.containsKey('jlpt_level')) {
      context.handle(
        _jlptLevelMeta,
        jlptLevel.isAcceptableOrUnknown(data['jlpt_level']!, _jlptLevelMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('drive_file_id')) {
      context.handle(
        _driveFileIdMeta,
        driveFileId.isAcceptableOrUnknown(
          data['drive_file_id']!,
          _driveFileIdMeta,
        ),
      );
    }
    if (data.containsKey('md5')) {
      context.handle(
        _md5Meta,
        md5.isAcceptableOrUnknown(data['md5']!, _md5Meta),
      );
    }
    if (data.containsKey('is_enabled')) {
      context.handle(
        _isEnabledMeta,
        isEnabled.isAcceptableOrUnknown(data['is_enabled']!, _isEnabledMeta),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeBytesMeta);
    }
    if (data.containsKey('media_dir')) {
      context.handle(
        _mediaDirMeta,
        mediaDir.isAcceptableOrUnknown(data['media_dir']!, _mediaDirMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaDirMeta);
    }
    if (data.containsKey('installed_at')) {
      context.handle(
        _installedAtMeta,
        installedAt.isAcceptableOrUnknown(
          data['installed_at']!,
          _installedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_installedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {packId};
  @override
  PackRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PackRow(
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version'],
      )!,
      packType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_type'],
      )!,
      jlptLevel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}jlpt_level'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      driveFileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}drive_file_id'],
      ),
      md5: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}md5'],
      ),
      isEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_enabled'],
      )!,
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      mediaDir: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_dir'],
      )!,
      installedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}installed_at'],
      )!,
    );
  }

  @override
  $PacksTable createAlias(String alias) {
    return $PacksTable(attachedDatabase, alias);
  }
}

class PackRow extends DataClass implements Insertable<PackRow> {
  final String packId;
  final String name;
  final String version;
  final String packType;
  final String? jlptLevel;

  /// `local` hoặc `drive`.
  final String source;
  final String? driveFileId;
  final String? md5;
  final bool isEnabled;
  final int sizeBytes;

  /// Tên thư mục media tương đối so với thư mục gốc `packs/` (không lưu đường dẫn tuyệt đối).
  final String mediaDir;

  /// Epoch ms UTC.
  final int installedAt;
  const PackRow({
    required this.packId,
    required this.name,
    required this.version,
    required this.packType,
    this.jlptLevel,
    required this.source,
    this.driveFileId,
    this.md5,
    required this.isEnabled,
    required this.sizeBytes,
    required this.mediaDir,
    required this.installedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['pack_id'] = Variable<String>(packId);
    map['name'] = Variable<String>(name);
    map['version'] = Variable<String>(version);
    map['pack_type'] = Variable<String>(packType);
    if (!nullToAbsent || jlptLevel != null) {
      map['jlpt_level'] = Variable<String>(jlptLevel);
    }
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || driveFileId != null) {
      map['drive_file_id'] = Variable<String>(driveFileId);
    }
    if (!nullToAbsent || md5 != null) {
      map['md5'] = Variable<String>(md5);
    }
    map['is_enabled'] = Variable<bool>(isEnabled);
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['media_dir'] = Variable<String>(mediaDir);
    map['installed_at'] = Variable<int>(installedAt);
    return map;
  }

  PacksCompanion toCompanion(bool nullToAbsent) {
    return PacksCompanion(
      packId: Value(packId),
      name: Value(name),
      version: Value(version),
      packType: Value(packType),
      jlptLevel: jlptLevel == null && nullToAbsent
          ? const Value.absent()
          : Value(jlptLevel),
      source: Value(source),
      driveFileId: driveFileId == null && nullToAbsent
          ? const Value.absent()
          : Value(driveFileId),
      md5: md5 == null && nullToAbsent ? const Value.absent() : Value(md5),
      isEnabled: Value(isEnabled),
      sizeBytes: Value(sizeBytes),
      mediaDir: Value(mediaDir),
      installedAt: Value(installedAt),
    );
  }

  factory PackRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PackRow(
      packId: serializer.fromJson<String>(json['packId']),
      name: serializer.fromJson<String>(json['name']),
      version: serializer.fromJson<String>(json['version']),
      packType: serializer.fromJson<String>(json['packType']),
      jlptLevel: serializer.fromJson<String?>(json['jlptLevel']),
      source: serializer.fromJson<String>(json['source']),
      driveFileId: serializer.fromJson<String?>(json['driveFileId']),
      md5: serializer.fromJson<String?>(json['md5']),
      isEnabled: serializer.fromJson<bool>(json['isEnabled']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      mediaDir: serializer.fromJson<String>(json['mediaDir']),
      installedAt: serializer.fromJson<int>(json['installedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'packId': serializer.toJson<String>(packId),
      'name': serializer.toJson<String>(name),
      'version': serializer.toJson<String>(version),
      'packType': serializer.toJson<String>(packType),
      'jlptLevel': serializer.toJson<String?>(jlptLevel),
      'source': serializer.toJson<String>(source),
      'driveFileId': serializer.toJson<String?>(driveFileId),
      'md5': serializer.toJson<String?>(md5),
      'isEnabled': serializer.toJson<bool>(isEnabled),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'mediaDir': serializer.toJson<String>(mediaDir),
      'installedAt': serializer.toJson<int>(installedAt),
    };
  }

  PackRow copyWith({
    String? packId,
    String? name,
    String? version,
    String? packType,
    Value<String?> jlptLevel = const Value.absent(),
    String? source,
    Value<String?> driveFileId = const Value.absent(),
    Value<String?> md5 = const Value.absent(),
    bool? isEnabled,
    int? sizeBytes,
    String? mediaDir,
    int? installedAt,
  }) => PackRow(
    packId: packId ?? this.packId,
    name: name ?? this.name,
    version: version ?? this.version,
    packType: packType ?? this.packType,
    jlptLevel: jlptLevel.present ? jlptLevel.value : this.jlptLevel,
    source: source ?? this.source,
    driveFileId: driveFileId.present ? driveFileId.value : this.driveFileId,
    md5: md5.present ? md5.value : this.md5,
    isEnabled: isEnabled ?? this.isEnabled,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    mediaDir: mediaDir ?? this.mediaDir,
    installedAt: installedAt ?? this.installedAt,
  );
  PackRow copyWithCompanion(PacksCompanion data) {
    return PackRow(
      packId: data.packId.present ? data.packId.value : this.packId,
      name: data.name.present ? data.name.value : this.name,
      version: data.version.present ? data.version.value : this.version,
      packType: data.packType.present ? data.packType.value : this.packType,
      jlptLevel: data.jlptLevel.present ? data.jlptLevel.value : this.jlptLevel,
      source: data.source.present ? data.source.value : this.source,
      driveFileId: data.driveFileId.present
          ? data.driveFileId.value
          : this.driveFileId,
      md5: data.md5.present ? data.md5.value : this.md5,
      isEnabled: data.isEnabled.present ? data.isEnabled.value : this.isEnabled,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      mediaDir: data.mediaDir.present ? data.mediaDir.value : this.mediaDir,
      installedAt: data.installedAt.present
          ? data.installedAt.value
          : this.installedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PackRow(')
          ..write('packId: $packId, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('packType: $packType, ')
          ..write('jlptLevel: $jlptLevel, ')
          ..write('source: $source, ')
          ..write('driveFileId: $driveFileId, ')
          ..write('md5: $md5, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mediaDir: $mediaDir, ')
          ..write('installedAt: $installedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    packId,
    name,
    version,
    packType,
    jlptLevel,
    source,
    driveFileId,
    md5,
    isEnabled,
    sizeBytes,
    mediaDir,
    installedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PackRow &&
          other.packId == this.packId &&
          other.name == this.name &&
          other.version == this.version &&
          other.packType == this.packType &&
          other.jlptLevel == this.jlptLevel &&
          other.source == this.source &&
          other.driveFileId == this.driveFileId &&
          other.md5 == this.md5 &&
          other.isEnabled == this.isEnabled &&
          other.sizeBytes == this.sizeBytes &&
          other.mediaDir == this.mediaDir &&
          other.installedAt == this.installedAt);
}

class PacksCompanion extends UpdateCompanion<PackRow> {
  final Value<String> packId;
  final Value<String> name;
  final Value<String> version;
  final Value<String> packType;
  final Value<String?> jlptLevel;
  final Value<String> source;
  final Value<String?> driveFileId;
  final Value<String?> md5;
  final Value<bool> isEnabled;
  final Value<int> sizeBytes;
  final Value<String> mediaDir;
  final Value<int> installedAt;
  final Value<int> rowid;
  const PacksCompanion({
    this.packId = const Value.absent(),
    this.name = const Value.absent(),
    this.version = const Value.absent(),
    this.packType = const Value.absent(),
    this.jlptLevel = const Value.absent(),
    this.source = const Value.absent(),
    this.driveFileId = const Value.absent(),
    this.md5 = const Value.absent(),
    this.isEnabled = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.mediaDir = const Value.absent(),
    this.installedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PacksCompanion.insert({
    required String packId,
    required String name,
    required String version,
    required String packType,
    this.jlptLevel = const Value.absent(),
    required String source,
    this.driveFileId = const Value.absent(),
    this.md5 = const Value.absent(),
    this.isEnabled = const Value.absent(),
    required int sizeBytes,
    required String mediaDir,
    required int installedAt,
    this.rowid = const Value.absent(),
  }) : packId = Value(packId),
       name = Value(name),
       version = Value(version),
       packType = Value(packType),
       source = Value(source),
       sizeBytes = Value(sizeBytes),
       mediaDir = Value(mediaDir),
       installedAt = Value(installedAt);
  static Insertable<PackRow> custom({
    Expression<String>? packId,
    Expression<String>? name,
    Expression<String>? version,
    Expression<String>? packType,
    Expression<String>? jlptLevel,
    Expression<String>? source,
    Expression<String>? driveFileId,
    Expression<String>? md5,
    Expression<bool>? isEnabled,
    Expression<int>? sizeBytes,
    Expression<String>? mediaDir,
    Expression<int>? installedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (packId != null) 'pack_id': packId,
      if (name != null) 'name': name,
      if (version != null) 'version': version,
      if (packType != null) 'pack_type': packType,
      if (jlptLevel != null) 'jlpt_level': jlptLevel,
      if (source != null) 'source': source,
      if (driveFileId != null) 'drive_file_id': driveFileId,
      if (md5 != null) 'md5': md5,
      if (isEnabled != null) 'is_enabled': isEnabled,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (mediaDir != null) 'media_dir': mediaDir,
      if (installedAt != null) 'installed_at': installedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PacksCompanion copyWith({
    Value<String>? packId,
    Value<String>? name,
    Value<String>? version,
    Value<String>? packType,
    Value<String?>? jlptLevel,
    Value<String>? source,
    Value<String?>? driveFileId,
    Value<String?>? md5,
    Value<bool>? isEnabled,
    Value<int>? sizeBytes,
    Value<String>? mediaDir,
    Value<int>? installedAt,
    Value<int>? rowid,
  }) {
    return PacksCompanion(
      packId: packId ?? this.packId,
      name: name ?? this.name,
      version: version ?? this.version,
      packType: packType ?? this.packType,
      jlptLevel: jlptLevel ?? this.jlptLevel,
      source: source ?? this.source,
      driveFileId: driveFileId ?? this.driveFileId,
      md5: md5 ?? this.md5,
      isEnabled: isEnabled ?? this.isEnabled,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mediaDir: mediaDir ?? this.mediaDir,
      installedAt: installedAt ?? this.installedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (version.present) {
      map['version'] = Variable<String>(version.value);
    }
    if (packType.present) {
      map['pack_type'] = Variable<String>(packType.value);
    }
    if (jlptLevel.present) {
      map['jlpt_level'] = Variable<String>(jlptLevel.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (driveFileId.present) {
      map['drive_file_id'] = Variable<String>(driveFileId.value);
    }
    if (md5.present) {
      map['md5'] = Variable<String>(md5.value);
    }
    if (isEnabled.present) {
      map['is_enabled'] = Variable<bool>(isEnabled.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (mediaDir.present) {
      map['media_dir'] = Variable<String>(mediaDir.value);
    }
    if (installedAt.present) {
      map['installed_at'] = Variable<int>(installedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PacksCompanion(')
          ..write('packId: $packId, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('packType: $packType, ')
          ..write('jlptLevel: $jlptLevel, ')
          ..write('source: $source, ')
          ..write('driveFileId: $driveFileId, ')
          ..write('md5: $md5, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mediaDir: $mediaDir, ')
          ..write('installedAt: $installedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LessonsTable extends Lessons with TableInfo<$LessonsTable, LessonRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LessonsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderIndexMeta = const VerificationMeta(
    'orderIndex',
  );
  @override
  late final GeneratedColumn<int> orderIndex = GeneratedColumn<int>(
    'order_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [uid, packId, title, orderIndex];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lessons';
  @override
  VerificationContext validateIntegrity(
    Insertable<LessonRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('order_index')) {
      context.handle(
        _orderIndexMeta,
        orderIndex.isAcceptableOrUnknown(data['order_index']!, _orderIndexMeta),
      );
    } else if (isInserting) {
      context.missing(_orderIndexMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  LessonRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LessonRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      orderIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order_index'],
      )!,
    );
  }

  @override
  $LessonsTable createAlias(String alias) {
    return $LessonsTable(attachedDatabase, alias);
  }
}

class LessonRow extends DataClass implements Insertable<LessonRow> {
  final String uid;
  final String packId;
  final String title;
  final int orderIndex;
  const LessonRow({
    required this.uid,
    required this.packId,
    required this.title,
    required this.orderIndex,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    map['title'] = Variable<String>(title);
    map['order_index'] = Variable<int>(orderIndex);
    return map;
  }

  LessonsCompanion toCompanion(bool nullToAbsent) {
    return LessonsCompanion(
      uid: Value(uid),
      packId: Value(packId),
      title: Value(title),
      orderIndex: Value(orderIndex),
    );
  }

  factory LessonRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LessonRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      title: serializer.fromJson<String>(json['title']),
      orderIndex: serializer.fromJson<int>(json['orderIndex']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'title': serializer.toJson<String>(title),
      'orderIndex': serializer.toJson<int>(orderIndex),
    };
  }

  LessonRow copyWith({
    String? uid,
    String? packId,
    String? title,
    int? orderIndex,
  }) => LessonRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    title: title ?? this.title,
    orderIndex: orderIndex ?? this.orderIndex,
  );
  LessonRow copyWithCompanion(LessonsCompanion data) {
    return LessonRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      title: data.title.present ? data.title.value : this.title,
      orderIndex: data.orderIndex.present
          ? data.orderIndex.value
          : this.orderIndex,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LessonRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('title: $title, ')
          ..write('orderIndex: $orderIndex')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uid, packId, title, orderIndex);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LessonRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.title == this.title &&
          other.orderIndex == this.orderIndex);
}

class LessonsCompanion extends UpdateCompanion<LessonRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String> title;
  final Value<int> orderIndex;
  final Value<int> rowid;
  const LessonsCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.title = const Value.absent(),
    this.orderIndex = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LessonsCompanion.insert({
    required String uid,
    required String packId,
    required String title,
    required int orderIndex,
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       title = Value(title),
       orderIndex = Value(orderIndex);
  static Insertable<LessonRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? title,
    Expression<int>? orderIndex,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (title != null) 'title': title,
      if (orderIndex != null) 'order_index': orderIndex,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LessonsCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String>? title,
    Value<int>? orderIndex,
    Value<int>? rowid,
  }) {
    return LessonsCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      title: title ?? this.title,
      orderIndex: orderIndex ?? this.orderIndex,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (orderIndex.present) {
      map['order_index'] = Variable<int>(orderIndex.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LessonsCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('title: $title, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VocabsTable extends Vocabs with TableInfo<$VocabsTable, VocabRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VocabsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lessonUidMeta = const VerificationMeta(
    'lessonUid',
  );
  @override
  late final GeneratedColumn<String> lessonUid = GeneratedColumn<String>(
    'lesson_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'word',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readingMeta = const VerificationMeta(
    'reading',
  );
  @override
  late final GeneratedColumn<String> reading = GeneratedColumn<String>(
    'reading',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pitchMeta = const VerificationMeta('pitch');
  @override
  late final GeneratedColumn<int> pitch = GeneratedColumn<int>(
    'pitch',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hanVietMeta = const VerificationMeta(
    'hanViet',
  );
  @override
  late final GeneratedColumn<String> hanViet = GeneratedColumn<String>(
    'han_viet',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _meaningViMeta = const VerificationMeta(
    'meaningVi',
  );
  @override
  late final GeneratedColumn<String> meaningVi = GeneratedColumn<String>(
    'meaning_vi',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _posMeta = const VerificationMeta('pos');
  @override
  late final GeneratedColumn<String> pos = GeneratedColumn<String>(
    'pos',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _audioPathMeta = const VerificationMeta(
    'audioPath',
  );
  @override
  late final GeneratedColumn<String> audioPath = GeneratedColumn<String>(
    'audio_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _examplesJsonMeta = const VerificationMeta(
    'examplesJson',
  );
  @override
  late final GeneratedColumn<String> examplesJson = GeneratedColumn<String>(
    'examples_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    lessonUid,
    word,
    reading,
    pitch,
    hanViet,
    meaningVi,
    pos,
    audioPath,
    examplesJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'vocabs';
  @override
  VerificationContext validateIntegrity(
    Insertable<VocabRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('lesson_uid')) {
      context.handle(
        _lessonUidMeta,
        lessonUid.isAcceptableOrUnknown(data['lesson_uid']!, _lessonUidMeta),
      );
    }
    if (data.containsKey('word')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['word']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('reading')) {
      context.handle(
        _readingMeta,
        reading.isAcceptableOrUnknown(data['reading']!, _readingMeta),
      );
    } else if (isInserting) {
      context.missing(_readingMeta);
    }
    if (data.containsKey('pitch')) {
      context.handle(
        _pitchMeta,
        pitch.isAcceptableOrUnknown(data['pitch']!, _pitchMeta),
      );
    }
    if (data.containsKey('han_viet')) {
      context.handle(
        _hanVietMeta,
        hanViet.isAcceptableOrUnknown(data['han_viet']!, _hanVietMeta),
      );
    }
    if (data.containsKey('meaning_vi')) {
      context.handle(
        _meaningViMeta,
        meaningVi.isAcceptableOrUnknown(data['meaning_vi']!, _meaningViMeta),
      );
    } else if (isInserting) {
      context.missing(_meaningViMeta);
    }
    if (data.containsKey('pos')) {
      context.handle(
        _posMeta,
        pos.isAcceptableOrUnknown(data['pos']!, _posMeta),
      );
    }
    if (data.containsKey('audio_path')) {
      context.handle(
        _audioPathMeta,
        audioPath.isAcceptableOrUnknown(data['audio_path']!, _audioPathMeta),
      );
    }
    if (data.containsKey('examples_json')) {
      context.handle(
        _examplesJsonMeta,
        examplesJson.isAcceptableOrUnknown(
          data['examples_json']!,
          _examplesJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  VocabRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VocabRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      lessonUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lesson_uid'],
      ),
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word'],
      )!,
      reading: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading'],
      )!,
      pitch: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pitch'],
      ),
      hanViet: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}han_viet'],
      ),
      meaningVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meaning_vi'],
      )!,
      pos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pos'],
      ),
      audioPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}audio_path'],
      ),
      examplesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}examples_json'],
      )!,
    );
  }

  @override
  $VocabsTable createAlias(String alias) {
    return $VocabsTable(attachedDatabase, alias);
  }
}

class VocabRow extends DataClass implements Insertable<VocabRow> {
  final String uid;
  final String packId;
  final String? lessonUid;
  final String word;
  final String reading;
  final int? pitch;
  final String? hanViet;
  final String meaningVi;
  final String? pos;

  /// Đường dẫn tương đối trong gói (`media/audio/...`), ghép với thư mục gói khi phát.
  final String? audioPath;
  final String examplesJson;
  const VocabRow({
    required this.uid,
    required this.packId,
    this.lessonUid,
    required this.word,
    required this.reading,
    this.pitch,
    this.hanViet,
    required this.meaningVi,
    this.pos,
    this.audioPath,
    required this.examplesJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    if (!nullToAbsent || lessonUid != null) {
      map['lesson_uid'] = Variable<String>(lessonUid);
    }
    map['word'] = Variable<String>(word);
    map['reading'] = Variable<String>(reading);
    if (!nullToAbsent || pitch != null) {
      map['pitch'] = Variable<int>(pitch);
    }
    if (!nullToAbsent || hanViet != null) {
      map['han_viet'] = Variable<String>(hanViet);
    }
    map['meaning_vi'] = Variable<String>(meaningVi);
    if (!nullToAbsent || pos != null) {
      map['pos'] = Variable<String>(pos);
    }
    if (!nullToAbsent || audioPath != null) {
      map['audio_path'] = Variable<String>(audioPath);
    }
    map['examples_json'] = Variable<String>(examplesJson);
    return map;
  }

  VocabsCompanion toCompanion(bool nullToAbsent) {
    return VocabsCompanion(
      uid: Value(uid),
      packId: Value(packId),
      lessonUid: lessonUid == null && nullToAbsent
          ? const Value.absent()
          : Value(lessonUid),
      word: Value(word),
      reading: Value(reading),
      pitch: pitch == null && nullToAbsent
          ? const Value.absent()
          : Value(pitch),
      hanViet: hanViet == null && nullToAbsent
          ? const Value.absent()
          : Value(hanViet),
      meaningVi: Value(meaningVi),
      pos: pos == null && nullToAbsent ? const Value.absent() : Value(pos),
      audioPath: audioPath == null && nullToAbsent
          ? const Value.absent()
          : Value(audioPath),
      examplesJson: Value(examplesJson),
    );
  }

  factory VocabRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VocabRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      lessonUid: serializer.fromJson<String?>(json['lessonUid']),
      word: serializer.fromJson<String>(json['word']),
      reading: serializer.fromJson<String>(json['reading']),
      pitch: serializer.fromJson<int?>(json['pitch']),
      hanViet: serializer.fromJson<String?>(json['hanViet']),
      meaningVi: serializer.fromJson<String>(json['meaningVi']),
      pos: serializer.fromJson<String?>(json['pos']),
      audioPath: serializer.fromJson<String?>(json['audioPath']),
      examplesJson: serializer.fromJson<String>(json['examplesJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'lessonUid': serializer.toJson<String?>(lessonUid),
      'word': serializer.toJson<String>(word),
      'reading': serializer.toJson<String>(reading),
      'pitch': serializer.toJson<int?>(pitch),
      'hanViet': serializer.toJson<String?>(hanViet),
      'meaningVi': serializer.toJson<String>(meaningVi),
      'pos': serializer.toJson<String?>(pos),
      'audioPath': serializer.toJson<String?>(audioPath),
      'examplesJson': serializer.toJson<String>(examplesJson),
    };
  }

  VocabRow copyWith({
    String? uid,
    String? packId,
    Value<String?> lessonUid = const Value.absent(),
    String? word,
    String? reading,
    Value<int?> pitch = const Value.absent(),
    Value<String?> hanViet = const Value.absent(),
    String? meaningVi,
    Value<String?> pos = const Value.absent(),
    Value<String?> audioPath = const Value.absent(),
    String? examplesJson,
  }) => VocabRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    lessonUid: lessonUid.present ? lessonUid.value : this.lessonUid,
    word: word ?? this.word,
    reading: reading ?? this.reading,
    pitch: pitch.present ? pitch.value : this.pitch,
    hanViet: hanViet.present ? hanViet.value : this.hanViet,
    meaningVi: meaningVi ?? this.meaningVi,
    pos: pos.present ? pos.value : this.pos,
    audioPath: audioPath.present ? audioPath.value : this.audioPath,
    examplesJson: examplesJson ?? this.examplesJson,
  );
  VocabRow copyWithCompanion(VocabsCompanion data) {
    return VocabRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      lessonUid: data.lessonUid.present ? data.lessonUid.value : this.lessonUid,
      word: data.word.present ? data.word.value : this.word,
      reading: data.reading.present ? data.reading.value : this.reading,
      pitch: data.pitch.present ? data.pitch.value : this.pitch,
      hanViet: data.hanViet.present ? data.hanViet.value : this.hanViet,
      meaningVi: data.meaningVi.present ? data.meaningVi.value : this.meaningVi,
      pos: data.pos.present ? data.pos.value : this.pos,
      audioPath: data.audioPath.present ? data.audioPath.value : this.audioPath,
      examplesJson: data.examplesJson.present
          ? data.examplesJson.value
          : this.examplesJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VocabRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('word: $word, ')
          ..write('reading: $reading, ')
          ..write('pitch: $pitch, ')
          ..write('hanViet: $hanViet, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('pos: $pos, ')
          ..write('audioPath: $audioPath, ')
          ..write('examplesJson: $examplesJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uid,
    packId,
    lessonUid,
    word,
    reading,
    pitch,
    hanViet,
    meaningVi,
    pos,
    audioPath,
    examplesJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VocabRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.lessonUid == this.lessonUid &&
          other.word == this.word &&
          other.reading == this.reading &&
          other.pitch == this.pitch &&
          other.hanViet == this.hanViet &&
          other.meaningVi == this.meaningVi &&
          other.pos == this.pos &&
          other.audioPath == this.audioPath &&
          other.examplesJson == this.examplesJson);
}

class VocabsCompanion extends UpdateCompanion<VocabRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String?> lessonUid;
  final Value<String> word;
  final Value<String> reading;
  final Value<int?> pitch;
  final Value<String?> hanViet;
  final Value<String> meaningVi;
  final Value<String?> pos;
  final Value<String?> audioPath;
  final Value<String> examplesJson;
  final Value<int> rowid;
  const VocabsCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.lessonUid = const Value.absent(),
    this.word = const Value.absent(),
    this.reading = const Value.absent(),
    this.pitch = const Value.absent(),
    this.hanViet = const Value.absent(),
    this.meaningVi = const Value.absent(),
    this.pos = const Value.absent(),
    this.audioPath = const Value.absent(),
    this.examplesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VocabsCompanion.insert({
    required String uid,
    required String packId,
    this.lessonUid = const Value.absent(),
    required String word,
    required String reading,
    this.pitch = const Value.absent(),
    this.hanViet = const Value.absent(),
    required String meaningVi,
    this.pos = const Value.absent(),
    this.audioPath = const Value.absent(),
    this.examplesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       word = Value(word),
       reading = Value(reading),
       meaningVi = Value(meaningVi);
  static Insertable<VocabRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? lessonUid,
    Expression<String>? word,
    Expression<String>? reading,
    Expression<int>? pitch,
    Expression<String>? hanViet,
    Expression<String>? meaningVi,
    Expression<String>? pos,
    Expression<String>? audioPath,
    Expression<String>? examplesJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (lessonUid != null) 'lesson_uid': lessonUid,
      if (word != null) 'word': word,
      if (reading != null) 'reading': reading,
      if (pitch != null) 'pitch': pitch,
      if (hanViet != null) 'han_viet': hanViet,
      if (meaningVi != null) 'meaning_vi': meaningVi,
      if (pos != null) 'pos': pos,
      if (audioPath != null) 'audio_path': audioPath,
      if (examplesJson != null) 'examples_json': examplesJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VocabsCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String?>? lessonUid,
    Value<String>? word,
    Value<String>? reading,
    Value<int?>? pitch,
    Value<String?>? hanViet,
    Value<String>? meaningVi,
    Value<String?>? pos,
    Value<String?>? audioPath,
    Value<String>? examplesJson,
    Value<int>? rowid,
  }) {
    return VocabsCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      lessonUid: lessonUid ?? this.lessonUid,
      word: word ?? this.word,
      reading: reading ?? this.reading,
      pitch: pitch ?? this.pitch,
      hanViet: hanViet ?? this.hanViet,
      meaningVi: meaningVi ?? this.meaningVi,
      pos: pos ?? this.pos,
      audioPath: audioPath ?? this.audioPath,
      examplesJson: examplesJson ?? this.examplesJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (lessonUid.present) {
      map['lesson_uid'] = Variable<String>(lessonUid.value);
    }
    if (word.present) {
      map['word'] = Variable<String>(word.value);
    }
    if (reading.present) {
      map['reading'] = Variable<String>(reading.value);
    }
    if (pitch.present) {
      map['pitch'] = Variable<int>(pitch.value);
    }
    if (hanViet.present) {
      map['han_viet'] = Variable<String>(hanViet.value);
    }
    if (meaningVi.present) {
      map['meaning_vi'] = Variable<String>(meaningVi.value);
    }
    if (pos.present) {
      map['pos'] = Variable<String>(pos.value);
    }
    if (audioPath.present) {
      map['audio_path'] = Variable<String>(audioPath.value);
    }
    if (examplesJson.present) {
      map['examples_json'] = Variable<String>(examplesJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VocabsCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('word: $word, ')
          ..write('reading: $reading, ')
          ..write('pitch: $pitch, ')
          ..write('hanViet: $hanViet, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('pos: $pos, ')
          ..write('audioPath: $audioPath, ')
          ..write('examplesJson: $examplesJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $KanjisTable extends Kanjis with TableInfo<$KanjisTable, KanjiRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $KanjisTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lessonUidMeta = const VerificationMeta(
    'lessonUid',
  );
  @override
  late final GeneratedColumn<String> lessonUid = GeneratedColumn<String>(
    'lesson_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _characterMeta = const VerificationMeta(
    'character',
  );
  @override
  late final GeneratedColumn<String> character = GeneratedColumn<String>(
    'character',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hanVietMeta = const VerificationMeta(
    'hanViet',
  );
  @override
  late final GeneratedColumn<String> hanViet = GeneratedColumn<String>(
    'han_viet',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _onyomiJsonMeta = const VerificationMeta(
    'onyomiJson',
  );
  @override
  late final GeneratedColumn<String> onyomiJson = GeneratedColumn<String>(
    'onyomi_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _kunyomiJsonMeta = const VerificationMeta(
    'kunyomiJson',
  );
  @override
  late final GeneratedColumn<String> kunyomiJson = GeneratedColumn<String>(
    'kunyomi_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _strokesMeta = const VerificationMeta(
    'strokes',
  );
  @override
  late final GeneratedColumn<int> strokes = GeneratedColumn<int>(
    'strokes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _radicalsJsonMeta = const VerificationMeta(
    'radicalsJson',
  );
  @override
  late final GeneratedColumn<String> radicalsJson = GeneratedColumn<String>(
    'radicals_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _meaningViMeta = const VerificationMeta(
    'meaningVi',
  );
  @override
  late final GeneratedColumn<String> meaningVi = GeneratedColumn<String>(
    'meaning_vi',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mnemonicViMeta = const VerificationMeta(
    'mnemonicVi',
  );
  @override
  late final GeneratedColumn<String> mnemonicVi = GeneratedColumn<String>(
    'mnemonic_vi',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _svgPathMeta = const VerificationMeta(
    'svgPath',
  );
  @override
  late final GeneratedColumn<String> svgPath = GeneratedColumn<String>(
    'svg_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    lessonUid,
    character,
    hanViet,
    onyomiJson,
    kunyomiJson,
    strokes,
    radicalsJson,
    meaningVi,
    mnemonicVi,
    svgPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'kanjis';
  @override
  VerificationContext validateIntegrity(
    Insertable<KanjiRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('lesson_uid')) {
      context.handle(
        _lessonUidMeta,
        lessonUid.isAcceptableOrUnknown(data['lesson_uid']!, _lessonUidMeta),
      );
    }
    if (data.containsKey('character')) {
      context.handle(
        _characterMeta,
        character.isAcceptableOrUnknown(data['character']!, _characterMeta),
      );
    } else if (isInserting) {
      context.missing(_characterMeta);
    }
    if (data.containsKey('han_viet')) {
      context.handle(
        _hanVietMeta,
        hanViet.isAcceptableOrUnknown(data['han_viet']!, _hanVietMeta),
      );
    }
    if (data.containsKey('onyomi_json')) {
      context.handle(
        _onyomiJsonMeta,
        onyomiJson.isAcceptableOrUnknown(data['onyomi_json']!, _onyomiJsonMeta),
      );
    }
    if (data.containsKey('kunyomi_json')) {
      context.handle(
        _kunyomiJsonMeta,
        kunyomiJson.isAcceptableOrUnknown(
          data['kunyomi_json']!,
          _kunyomiJsonMeta,
        ),
      );
    }
    if (data.containsKey('strokes')) {
      context.handle(
        _strokesMeta,
        strokes.isAcceptableOrUnknown(data['strokes']!, _strokesMeta),
      );
    }
    if (data.containsKey('radicals_json')) {
      context.handle(
        _radicalsJsonMeta,
        radicalsJson.isAcceptableOrUnknown(
          data['radicals_json']!,
          _radicalsJsonMeta,
        ),
      );
    }
    if (data.containsKey('meaning_vi')) {
      context.handle(
        _meaningViMeta,
        meaningVi.isAcceptableOrUnknown(data['meaning_vi']!, _meaningViMeta),
      );
    } else if (isInserting) {
      context.missing(_meaningViMeta);
    }
    if (data.containsKey('mnemonic_vi')) {
      context.handle(
        _mnemonicViMeta,
        mnemonicVi.isAcceptableOrUnknown(data['mnemonic_vi']!, _mnemonicViMeta),
      );
    }
    if (data.containsKey('svg_path')) {
      context.handle(
        _svgPathMeta,
        svgPath.isAcceptableOrUnknown(data['svg_path']!, _svgPathMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  KanjiRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return KanjiRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      lessonUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lesson_uid'],
      ),
      character: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}character'],
      )!,
      hanViet: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}han_viet'],
      ),
      onyomiJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}onyomi_json'],
      )!,
      kunyomiJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kunyomi_json'],
      )!,
      strokes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}strokes'],
      ),
      radicalsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}radicals_json'],
      )!,
      meaningVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meaning_vi'],
      )!,
      mnemonicVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mnemonic_vi'],
      ),
      svgPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}svg_path'],
      ),
    );
  }

  @override
  $KanjisTable createAlias(String alias) {
    return $KanjisTable(attachedDatabase, alias);
  }
}

class KanjiRow extends DataClass implements Insertable<KanjiRow> {
  final String uid;
  final String packId;
  final String? lessonUid;
  final String character;
  final String? hanViet;
  final String onyomiJson;
  final String kunyomiJson;
  final int? strokes;
  final String radicalsJson;
  final String meaningVi;
  final String? mnemonicVi;
  final String? svgPath;
  const KanjiRow({
    required this.uid,
    required this.packId,
    this.lessonUid,
    required this.character,
    this.hanViet,
    required this.onyomiJson,
    required this.kunyomiJson,
    this.strokes,
    required this.radicalsJson,
    required this.meaningVi,
    this.mnemonicVi,
    this.svgPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    if (!nullToAbsent || lessonUid != null) {
      map['lesson_uid'] = Variable<String>(lessonUid);
    }
    map['character'] = Variable<String>(character);
    if (!nullToAbsent || hanViet != null) {
      map['han_viet'] = Variable<String>(hanViet);
    }
    map['onyomi_json'] = Variable<String>(onyomiJson);
    map['kunyomi_json'] = Variable<String>(kunyomiJson);
    if (!nullToAbsent || strokes != null) {
      map['strokes'] = Variable<int>(strokes);
    }
    map['radicals_json'] = Variable<String>(radicalsJson);
    map['meaning_vi'] = Variable<String>(meaningVi);
    if (!nullToAbsent || mnemonicVi != null) {
      map['mnemonic_vi'] = Variable<String>(mnemonicVi);
    }
    if (!nullToAbsent || svgPath != null) {
      map['svg_path'] = Variable<String>(svgPath);
    }
    return map;
  }

  KanjisCompanion toCompanion(bool nullToAbsent) {
    return KanjisCompanion(
      uid: Value(uid),
      packId: Value(packId),
      lessonUid: lessonUid == null && nullToAbsent
          ? const Value.absent()
          : Value(lessonUid),
      character: Value(character),
      hanViet: hanViet == null && nullToAbsent
          ? const Value.absent()
          : Value(hanViet),
      onyomiJson: Value(onyomiJson),
      kunyomiJson: Value(kunyomiJson),
      strokes: strokes == null && nullToAbsent
          ? const Value.absent()
          : Value(strokes),
      radicalsJson: Value(radicalsJson),
      meaningVi: Value(meaningVi),
      mnemonicVi: mnemonicVi == null && nullToAbsent
          ? const Value.absent()
          : Value(mnemonicVi),
      svgPath: svgPath == null && nullToAbsent
          ? const Value.absent()
          : Value(svgPath),
    );
  }

  factory KanjiRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KanjiRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      lessonUid: serializer.fromJson<String?>(json['lessonUid']),
      character: serializer.fromJson<String>(json['character']),
      hanViet: serializer.fromJson<String?>(json['hanViet']),
      onyomiJson: serializer.fromJson<String>(json['onyomiJson']),
      kunyomiJson: serializer.fromJson<String>(json['kunyomiJson']),
      strokes: serializer.fromJson<int?>(json['strokes']),
      radicalsJson: serializer.fromJson<String>(json['radicalsJson']),
      meaningVi: serializer.fromJson<String>(json['meaningVi']),
      mnemonicVi: serializer.fromJson<String?>(json['mnemonicVi']),
      svgPath: serializer.fromJson<String?>(json['svgPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'lessonUid': serializer.toJson<String?>(lessonUid),
      'character': serializer.toJson<String>(character),
      'hanViet': serializer.toJson<String?>(hanViet),
      'onyomiJson': serializer.toJson<String>(onyomiJson),
      'kunyomiJson': serializer.toJson<String>(kunyomiJson),
      'strokes': serializer.toJson<int?>(strokes),
      'radicalsJson': serializer.toJson<String>(radicalsJson),
      'meaningVi': serializer.toJson<String>(meaningVi),
      'mnemonicVi': serializer.toJson<String?>(mnemonicVi),
      'svgPath': serializer.toJson<String?>(svgPath),
    };
  }

  KanjiRow copyWith({
    String? uid,
    String? packId,
    Value<String?> lessonUid = const Value.absent(),
    String? character,
    Value<String?> hanViet = const Value.absent(),
    String? onyomiJson,
    String? kunyomiJson,
    Value<int?> strokes = const Value.absent(),
    String? radicalsJson,
    String? meaningVi,
    Value<String?> mnemonicVi = const Value.absent(),
    Value<String?> svgPath = const Value.absent(),
  }) => KanjiRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    lessonUid: lessonUid.present ? lessonUid.value : this.lessonUid,
    character: character ?? this.character,
    hanViet: hanViet.present ? hanViet.value : this.hanViet,
    onyomiJson: onyomiJson ?? this.onyomiJson,
    kunyomiJson: kunyomiJson ?? this.kunyomiJson,
    strokes: strokes.present ? strokes.value : this.strokes,
    radicalsJson: radicalsJson ?? this.radicalsJson,
    meaningVi: meaningVi ?? this.meaningVi,
    mnemonicVi: mnemonicVi.present ? mnemonicVi.value : this.mnemonicVi,
    svgPath: svgPath.present ? svgPath.value : this.svgPath,
  );
  KanjiRow copyWithCompanion(KanjisCompanion data) {
    return KanjiRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      lessonUid: data.lessonUid.present ? data.lessonUid.value : this.lessonUid,
      character: data.character.present ? data.character.value : this.character,
      hanViet: data.hanViet.present ? data.hanViet.value : this.hanViet,
      onyomiJson: data.onyomiJson.present
          ? data.onyomiJson.value
          : this.onyomiJson,
      kunyomiJson: data.kunyomiJson.present
          ? data.kunyomiJson.value
          : this.kunyomiJson,
      strokes: data.strokes.present ? data.strokes.value : this.strokes,
      radicalsJson: data.radicalsJson.present
          ? data.radicalsJson.value
          : this.radicalsJson,
      meaningVi: data.meaningVi.present ? data.meaningVi.value : this.meaningVi,
      mnemonicVi: data.mnemonicVi.present
          ? data.mnemonicVi.value
          : this.mnemonicVi,
      svgPath: data.svgPath.present ? data.svgPath.value : this.svgPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KanjiRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('character: $character, ')
          ..write('hanViet: $hanViet, ')
          ..write('onyomiJson: $onyomiJson, ')
          ..write('kunyomiJson: $kunyomiJson, ')
          ..write('strokes: $strokes, ')
          ..write('radicalsJson: $radicalsJson, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('mnemonicVi: $mnemonicVi, ')
          ..write('svgPath: $svgPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uid,
    packId,
    lessonUid,
    character,
    hanViet,
    onyomiJson,
    kunyomiJson,
    strokes,
    radicalsJson,
    meaningVi,
    mnemonicVi,
    svgPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KanjiRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.lessonUid == this.lessonUid &&
          other.character == this.character &&
          other.hanViet == this.hanViet &&
          other.onyomiJson == this.onyomiJson &&
          other.kunyomiJson == this.kunyomiJson &&
          other.strokes == this.strokes &&
          other.radicalsJson == this.radicalsJson &&
          other.meaningVi == this.meaningVi &&
          other.mnemonicVi == this.mnemonicVi &&
          other.svgPath == this.svgPath);
}

class KanjisCompanion extends UpdateCompanion<KanjiRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String?> lessonUid;
  final Value<String> character;
  final Value<String?> hanViet;
  final Value<String> onyomiJson;
  final Value<String> kunyomiJson;
  final Value<int?> strokes;
  final Value<String> radicalsJson;
  final Value<String> meaningVi;
  final Value<String?> mnemonicVi;
  final Value<String?> svgPath;
  final Value<int> rowid;
  const KanjisCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.lessonUid = const Value.absent(),
    this.character = const Value.absent(),
    this.hanViet = const Value.absent(),
    this.onyomiJson = const Value.absent(),
    this.kunyomiJson = const Value.absent(),
    this.strokes = const Value.absent(),
    this.radicalsJson = const Value.absent(),
    this.meaningVi = const Value.absent(),
    this.mnemonicVi = const Value.absent(),
    this.svgPath = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KanjisCompanion.insert({
    required String uid,
    required String packId,
    this.lessonUid = const Value.absent(),
    required String character,
    this.hanViet = const Value.absent(),
    this.onyomiJson = const Value.absent(),
    this.kunyomiJson = const Value.absent(),
    this.strokes = const Value.absent(),
    this.radicalsJson = const Value.absent(),
    required String meaningVi,
    this.mnemonicVi = const Value.absent(),
    this.svgPath = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       character = Value(character),
       meaningVi = Value(meaningVi);
  static Insertable<KanjiRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? lessonUid,
    Expression<String>? character,
    Expression<String>? hanViet,
    Expression<String>? onyomiJson,
    Expression<String>? kunyomiJson,
    Expression<int>? strokes,
    Expression<String>? radicalsJson,
    Expression<String>? meaningVi,
    Expression<String>? mnemonicVi,
    Expression<String>? svgPath,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (lessonUid != null) 'lesson_uid': lessonUid,
      if (character != null) 'character': character,
      if (hanViet != null) 'han_viet': hanViet,
      if (onyomiJson != null) 'onyomi_json': onyomiJson,
      if (kunyomiJson != null) 'kunyomi_json': kunyomiJson,
      if (strokes != null) 'strokes': strokes,
      if (radicalsJson != null) 'radicals_json': radicalsJson,
      if (meaningVi != null) 'meaning_vi': meaningVi,
      if (mnemonicVi != null) 'mnemonic_vi': mnemonicVi,
      if (svgPath != null) 'svg_path': svgPath,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KanjisCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String?>? lessonUid,
    Value<String>? character,
    Value<String?>? hanViet,
    Value<String>? onyomiJson,
    Value<String>? kunyomiJson,
    Value<int?>? strokes,
    Value<String>? radicalsJson,
    Value<String>? meaningVi,
    Value<String?>? mnemonicVi,
    Value<String?>? svgPath,
    Value<int>? rowid,
  }) {
    return KanjisCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      lessonUid: lessonUid ?? this.lessonUid,
      character: character ?? this.character,
      hanViet: hanViet ?? this.hanViet,
      onyomiJson: onyomiJson ?? this.onyomiJson,
      kunyomiJson: kunyomiJson ?? this.kunyomiJson,
      strokes: strokes ?? this.strokes,
      radicalsJson: radicalsJson ?? this.radicalsJson,
      meaningVi: meaningVi ?? this.meaningVi,
      mnemonicVi: mnemonicVi ?? this.mnemonicVi,
      svgPath: svgPath ?? this.svgPath,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (lessonUid.present) {
      map['lesson_uid'] = Variable<String>(lessonUid.value);
    }
    if (character.present) {
      map['character'] = Variable<String>(character.value);
    }
    if (hanViet.present) {
      map['han_viet'] = Variable<String>(hanViet.value);
    }
    if (onyomiJson.present) {
      map['onyomi_json'] = Variable<String>(onyomiJson.value);
    }
    if (kunyomiJson.present) {
      map['kunyomi_json'] = Variable<String>(kunyomiJson.value);
    }
    if (strokes.present) {
      map['strokes'] = Variable<int>(strokes.value);
    }
    if (radicalsJson.present) {
      map['radicals_json'] = Variable<String>(radicalsJson.value);
    }
    if (meaningVi.present) {
      map['meaning_vi'] = Variable<String>(meaningVi.value);
    }
    if (mnemonicVi.present) {
      map['mnemonic_vi'] = Variable<String>(mnemonicVi.value);
    }
    if (svgPath.present) {
      map['svg_path'] = Variable<String>(svgPath.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KanjisCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('character: $character, ')
          ..write('hanViet: $hanViet, ')
          ..write('onyomiJson: $onyomiJson, ')
          ..write('kunyomiJson: $kunyomiJson, ')
          ..write('strokes: $strokes, ')
          ..write('radicalsJson: $radicalsJson, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('mnemonicVi: $mnemonicVi, ')
          ..write('svgPath: $svgPath, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GrammarsTable extends Grammars
    with TableInfo<$GrammarsTable, GrammarRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GrammarsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lessonUidMeta = const VerificationMeta(
    'lessonUid',
  );
  @override
  late final GeneratedColumn<String> lessonUid = GeneratedColumn<String>(
    'lesson_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _patternMeta = const VerificationMeta(
    'pattern',
  );
  @override
  late final GeneratedColumn<String> pattern = GeneratedColumn<String>(
    'pattern',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _structureMeta = const VerificationMeta(
    'structure',
  );
  @override
  late final GeneratedColumn<String> structure = GeneratedColumn<String>(
    'structure',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _meaningViMeta = const VerificationMeta(
    'meaningVi',
  );
  @override
  late final GeneratedColumn<String> meaningVi = GeneratedColumn<String>(
    'meaning_vi',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usageNotesMeta = const VerificationMeta(
    'usageNotes',
  );
  @override
  late final GeneratedColumn<String> usageNotes = GeneratedColumn<String>(
    'usage_notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _compareNotesMeta = const VerificationMeta(
    'compareNotes',
  );
  @override
  late final GeneratedColumn<String> compareNotes = GeneratedColumn<String>(
    'compare_notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _examplesJsonMeta = const VerificationMeta(
    'examplesJson',
  );
  @override
  late final GeneratedColumn<String> examplesJson = GeneratedColumn<String>(
    'examples_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _extrasJsonMeta = const VerificationMeta(
    'extrasJson',
  );
  @override
  late final GeneratedColumn<String> extrasJson = GeneratedColumn<String>(
    'extras_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    lessonUid,
    pattern,
    structure,
    meaningVi,
    usageNotes,
    compareNotes,
    examplesJson,
    extrasJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'grammars';
  @override
  VerificationContext validateIntegrity(
    Insertable<GrammarRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('lesson_uid')) {
      context.handle(
        _lessonUidMeta,
        lessonUid.isAcceptableOrUnknown(data['lesson_uid']!, _lessonUidMeta),
      );
    }
    if (data.containsKey('pattern')) {
      context.handle(
        _patternMeta,
        pattern.isAcceptableOrUnknown(data['pattern']!, _patternMeta),
      );
    } else if (isInserting) {
      context.missing(_patternMeta);
    }
    if (data.containsKey('structure')) {
      context.handle(
        _structureMeta,
        structure.isAcceptableOrUnknown(data['structure']!, _structureMeta),
      );
    }
    if (data.containsKey('meaning_vi')) {
      context.handle(
        _meaningViMeta,
        meaningVi.isAcceptableOrUnknown(data['meaning_vi']!, _meaningViMeta),
      );
    } else if (isInserting) {
      context.missing(_meaningViMeta);
    }
    if (data.containsKey('usage_notes')) {
      context.handle(
        _usageNotesMeta,
        usageNotes.isAcceptableOrUnknown(data['usage_notes']!, _usageNotesMeta),
      );
    }
    if (data.containsKey('compare_notes')) {
      context.handle(
        _compareNotesMeta,
        compareNotes.isAcceptableOrUnknown(
          data['compare_notes']!,
          _compareNotesMeta,
        ),
      );
    }
    if (data.containsKey('examples_json')) {
      context.handle(
        _examplesJsonMeta,
        examplesJson.isAcceptableOrUnknown(
          data['examples_json']!,
          _examplesJsonMeta,
        ),
      );
    }
    if (data.containsKey('extras_json')) {
      context.handle(
        _extrasJsonMeta,
        extrasJson.isAcceptableOrUnknown(data['extras_json']!, _extrasJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  GrammarRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GrammarRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      lessonUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lesson_uid'],
      ),
      pattern: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pattern'],
      )!,
      structure: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}structure'],
      ),
      meaningVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meaning_vi'],
      )!,
      usageNotes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}usage_notes'],
      ),
      compareNotes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}compare_notes'],
      ),
      examplesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}examples_json'],
      )!,
      extrasJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extras_json'],
      ),
    );
  }

  @override
  $GrammarsTable createAlias(String alias) {
    return $GrammarsTable(attachedDatabase, alias);
  }
}

class GrammarRow extends DataClass implements Insertable<GrammarRow> {
  final String uid;
  final String packId;
  final String? lessonUid;
  final String pattern;
  final String? structure;
  final String meaningVi;
  final String? usageNotes;
  final String? compareNotes;
  final String examplesJson;

  /// JSON các trường mở rộng M10 (dialogue, morph_steps, common_mistakes, mini_drills); NULL với gói cũ.
  final String? extrasJson;
  const GrammarRow({
    required this.uid,
    required this.packId,
    this.lessonUid,
    required this.pattern,
    this.structure,
    required this.meaningVi,
    this.usageNotes,
    this.compareNotes,
    required this.examplesJson,
    this.extrasJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    if (!nullToAbsent || lessonUid != null) {
      map['lesson_uid'] = Variable<String>(lessonUid);
    }
    map['pattern'] = Variable<String>(pattern);
    if (!nullToAbsent || structure != null) {
      map['structure'] = Variable<String>(structure);
    }
    map['meaning_vi'] = Variable<String>(meaningVi);
    if (!nullToAbsent || usageNotes != null) {
      map['usage_notes'] = Variable<String>(usageNotes);
    }
    if (!nullToAbsent || compareNotes != null) {
      map['compare_notes'] = Variable<String>(compareNotes);
    }
    map['examples_json'] = Variable<String>(examplesJson);
    if (!nullToAbsent || extrasJson != null) {
      map['extras_json'] = Variable<String>(extrasJson);
    }
    return map;
  }

  GrammarsCompanion toCompanion(bool nullToAbsent) {
    return GrammarsCompanion(
      uid: Value(uid),
      packId: Value(packId),
      lessonUid: lessonUid == null && nullToAbsent
          ? const Value.absent()
          : Value(lessonUid),
      pattern: Value(pattern),
      structure: structure == null && nullToAbsent
          ? const Value.absent()
          : Value(structure),
      meaningVi: Value(meaningVi),
      usageNotes: usageNotes == null && nullToAbsent
          ? const Value.absent()
          : Value(usageNotes),
      compareNotes: compareNotes == null && nullToAbsent
          ? const Value.absent()
          : Value(compareNotes),
      examplesJson: Value(examplesJson),
      extrasJson: extrasJson == null && nullToAbsent
          ? const Value.absent()
          : Value(extrasJson),
    );
  }

  factory GrammarRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GrammarRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      lessonUid: serializer.fromJson<String?>(json['lessonUid']),
      pattern: serializer.fromJson<String>(json['pattern']),
      structure: serializer.fromJson<String?>(json['structure']),
      meaningVi: serializer.fromJson<String>(json['meaningVi']),
      usageNotes: serializer.fromJson<String?>(json['usageNotes']),
      compareNotes: serializer.fromJson<String?>(json['compareNotes']),
      examplesJson: serializer.fromJson<String>(json['examplesJson']),
      extrasJson: serializer.fromJson<String?>(json['extrasJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'lessonUid': serializer.toJson<String?>(lessonUid),
      'pattern': serializer.toJson<String>(pattern),
      'structure': serializer.toJson<String?>(structure),
      'meaningVi': serializer.toJson<String>(meaningVi),
      'usageNotes': serializer.toJson<String?>(usageNotes),
      'compareNotes': serializer.toJson<String?>(compareNotes),
      'examplesJson': serializer.toJson<String>(examplesJson),
      'extrasJson': serializer.toJson<String?>(extrasJson),
    };
  }

  GrammarRow copyWith({
    String? uid,
    String? packId,
    Value<String?> lessonUid = const Value.absent(),
    String? pattern,
    Value<String?> structure = const Value.absent(),
    String? meaningVi,
    Value<String?> usageNotes = const Value.absent(),
    Value<String?> compareNotes = const Value.absent(),
    String? examplesJson,
    Value<String?> extrasJson = const Value.absent(),
  }) => GrammarRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    lessonUid: lessonUid.present ? lessonUid.value : this.lessonUid,
    pattern: pattern ?? this.pattern,
    structure: structure.present ? structure.value : this.structure,
    meaningVi: meaningVi ?? this.meaningVi,
    usageNotes: usageNotes.present ? usageNotes.value : this.usageNotes,
    compareNotes: compareNotes.present ? compareNotes.value : this.compareNotes,
    examplesJson: examplesJson ?? this.examplesJson,
    extrasJson: extrasJson.present ? extrasJson.value : this.extrasJson,
  );
  GrammarRow copyWithCompanion(GrammarsCompanion data) {
    return GrammarRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      lessonUid: data.lessonUid.present ? data.lessonUid.value : this.lessonUid,
      pattern: data.pattern.present ? data.pattern.value : this.pattern,
      structure: data.structure.present ? data.structure.value : this.structure,
      meaningVi: data.meaningVi.present ? data.meaningVi.value : this.meaningVi,
      usageNotes: data.usageNotes.present
          ? data.usageNotes.value
          : this.usageNotes,
      compareNotes: data.compareNotes.present
          ? data.compareNotes.value
          : this.compareNotes,
      examplesJson: data.examplesJson.present
          ? data.examplesJson.value
          : this.examplesJson,
      extrasJson: data.extrasJson.present
          ? data.extrasJson.value
          : this.extrasJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GrammarRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('pattern: $pattern, ')
          ..write('structure: $structure, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('usageNotes: $usageNotes, ')
          ..write('compareNotes: $compareNotes, ')
          ..write('examplesJson: $examplesJson, ')
          ..write('extrasJson: $extrasJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uid,
    packId,
    lessonUid,
    pattern,
    structure,
    meaningVi,
    usageNotes,
    compareNotes,
    examplesJson,
    extrasJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GrammarRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.lessonUid == this.lessonUid &&
          other.pattern == this.pattern &&
          other.structure == this.structure &&
          other.meaningVi == this.meaningVi &&
          other.usageNotes == this.usageNotes &&
          other.compareNotes == this.compareNotes &&
          other.examplesJson == this.examplesJson &&
          other.extrasJson == this.extrasJson);
}

class GrammarsCompanion extends UpdateCompanion<GrammarRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String?> lessonUid;
  final Value<String> pattern;
  final Value<String?> structure;
  final Value<String> meaningVi;
  final Value<String?> usageNotes;
  final Value<String?> compareNotes;
  final Value<String> examplesJson;
  final Value<String?> extrasJson;
  final Value<int> rowid;
  const GrammarsCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.lessonUid = const Value.absent(),
    this.pattern = const Value.absent(),
    this.structure = const Value.absent(),
    this.meaningVi = const Value.absent(),
    this.usageNotes = const Value.absent(),
    this.compareNotes = const Value.absent(),
    this.examplesJson = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GrammarsCompanion.insert({
    required String uid,
    required String packId,
    this.lessonUid = const Value.absent(),
    required String pattern,
    this.structure = const Value.absent(),
    required String meaningVi,
    this.usageNotes = const Value.absent(),
    this.compareNotes = const Value.absent(),
    this.examplesJson = const Value.absent(),
    this.extrasJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       pattern = Value(pattern),
       meaningVi = Value(meaningVi);
  static Insertable<GrammarRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? lessonUid,
    Expression<String>? pattern,
    Expression<String>? structure,
    Expression<String>? meaningVi,
    Expression<String>? usageNotes,
    Expression<String>? compareNotes,
    Expression<String>? examplesJson,
    Expression<String>? extrasJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (lessonUid != null) 'lesson_uid': lessonUid,
      if (pattern != null) 'pattern': pattern,
      if (structure != null) 'structure': structure,
      if (meaningVi != null) 'meaning_vi': meaningVi,
      if (usageNotes != null) 'usage_notes': usageNotes,
      if (compareNotes != null) 'compare_notes': compareNotes,
      if (examplesJson != null) 'examples_json': examplesJson,
      if (extrasJson != null) 'extras_json': extrasJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GrammarsCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String?>? lessonUid,
    Value<String>? pattern,
    Value<String?>? structure,
    Value<String>? meaningVi,
    Value<String?>? usageNotes,
    Value<String?>? compareNotes,
    Value<String>? examplesJson,
    Value<String?>? extrasJson,
    Value<int>? rowid,
  }) {
    return GrammarsCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      lessonUid: lessonUid ?? this.lessonUid,
      pattern: pattern ?? this.pattern,
      structure: structure ?? this.structure,
      meaningVi: meaningVi ?? this.meaningVi,
      usageNotes: usageNotes ?? this.usageNotes,
      compareNotes: compareNotes ?? this.compareNotes,
      examplesJson: examplesJson ?? this.examplesJson,
      extrasJson: extrasJson ?? this.extrasJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (lessonUid.present) {
      map['lesson_uid'] = Variable<String>(lessonUid.value);
    }
    if (pattern.present) {
      map['pattern'] = Variable<String>(pattern.value);
    }
    if (structure.present) {
      map['structure'] = Variable<String>(structure.value);
    }
    if (meaningVi.present) {
      map['meaning_vi'] = Variable<String>(meaningVi.value);
    }
    if (usageNotes.present) {
      map['usage_notes'] = Variable<String>(usageNotes.value);
    }
    if (compareNotes.present) {
      map['compare_notes'] = Variable<String>(compareNotes.value);
    }
    if (examplesJson.present) {
      map['examples_json'] = Variable<String>(examplesJson.value);
    }
    if (extrasJson.present) {
      map['extras_json'] = Variable<String>(extrasJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GrammarsCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('lessonUid: $lessonUid, ')
          ..write('pattern: $pattern, ')
          ..write('structure: $structure, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('usageNotes: $usageNotes, ')
          ..write('compareNotes: $compareNotes, ')
          ..write('examplesJson: $examplesJson, ')
          ..write('extrasJson: $extrasJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExamsTable extends Exams with TableInfo<$ExamsTable, ExamRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jlptLevelMeta = const VerificationMeta(
    'jlptLevel',
  );
  @override
  late final GeneratedColumn<String> jlptLevel = GeneratedColumn<String>(
    'jlpt_level',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _passTotalMeta = const VerificationMeta(
    'passTotal',
  );
  @override
  late final GeneratedColumn<int> passTotal = GeneratedColumn<int>(
    'pass_total',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scoreGroupsJsonMeta = const VerificationMeta(
    'scoreGroupsJson',
  );
  @override
  late final GeneratedColumn<String> scoreGroupsJson = GeneratedColumn<String>(
    'score_groups_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sectionsJsonMeta = const VerificationMeta(
    'sectionsJson',
  );
  @override
  late final GeneratedColumn<String> sectionsJson = GeneratedColumn<String>(
    'sections_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    title,
    jlptLevel,
    passTotal,
    scoreGroupsJson,
    sectionsJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exams';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExamRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('jlpt_level')) {
      context.handle(
        _jlptLevelMeta,
        jlptLevel.isAcceptableOrUnknown(data['jlpt_level']!, _jlptLevelMeta),
      );
    }
    if (data.containsKey('pass_total')) {
      context.handle(
        _passTotalMeta,
        passTotal.isAcceptableOrUnknown(data['pass_total']!, _passTotalMeta),
      );
    } else if (isInserting) {
      context.missing(_passTotalMeta);
    }
    if (data.containsKey('score_groups_json')) {
      context.handle(
        _scoreGroupsJsonMeta,
        scoreGroupsJson.isAcceptableOrUnknown(
          data['score_groups_json']!,
          _scoreGroupsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scoreGroupsJsonMeta);
    }
    if (data.containsKey('sections_json')) {
      context.handle(
        _sectionsJsonMeta,
        sectionsJson.isAcceptableOrUnknown(
          data['sections_json']!,
          _sectionsJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sectionsJsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  ExamRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExamRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      jlptLevel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}jlpt_level'],
      ),
      passTotal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pass_total'],
      )!,
      scoreGroupsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}score_groups_json'],
      )!,
      sectionsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sections_json'],
      )!,
    );
  }

  @override
  $ExamsTable createAlias(String alias) {
    return $ExamsTable(attachedDatabase, alias);
  }
}

class ExamRow extends DataClass implements Insertable<ExamRow> {
  final String uid;
  final String packId;
  final String title;
  final String? jlptLevel;
  final int passTotal;
  final String scoreGroupsJson;
  final String sectionsJson;
  const ExamRow({
    required this.uid,
    required this.packId,
    required this.title,
    this.jlptLevel,
    required this.passTotal,
    required this.scoreGroupsJson,
    required this.sectionsJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || jlptLevel != null) {
      map['jlpt_level'] = Variable<String>(jlptLevel);
    }
    map['pass_total'] = Variable<int>(passTotal);
    map['score_groups_json'] = Variable<String>(scoreGroupsJson);
    map['sections_json'] = Variable<String>(sectionsJson);
    return map;
  }

  ExamsCompanion toCompanion(bool nullToAbsent) {
    return ExamsCompanion(
      uid: Value(uid),
      packId: Value(packId),
      title: Value(title),
      jlptLevel: jlptLevel == null && nullToAbsent
          ? const Value.absent()
          : Value(jlptLevel),
      passTotal: Value(passTotal),
      scoreGroupsJson: Value(scoreGroupsJson),
      sectionsJson: Value(sectionsJson),
    );
  }

  factory ExamRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExamRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      title: serializer.fromJson<String>(json['title']),
      jlptLevel: serializer.fromJson<String?>(json['jlptLevel']),
      passTotal: serializer.fromJson<int>(json['passTotal']),
      scoreGroupsJson: serializer.fromJson<String>(json['scoreGroupsJson']),
      sectionsJson: serializer.fromJson<String>(json['sectionsJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'title': serializer.toJson<String>(title),
      'jlptLevel': serializer.toJson<String?>(jlptLevel),
      'passTotal': serializer.toJson<int>(passTotal),
      'scoreGroupsJson': serializer.toJson<String>(scoreGroupsJson),
      'sectionsJson': serializer.toJson<String>(sectionsJson),
    };
  }

  ExamRow copyWith({
    String? uid,
    String? packId,
    String? title,
    Value<String?> jlptLevel = const Value.absent(),
    int? passTotal,
    String? scoreGroupsJson,
    String? sectionsJson,
  }) => ExamRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    title: title ?? this.title,
    jlptLevel: jlptLevel.present ? jlptLevel.value : this.jlptLevel,
    passTotal: passTotal ?? this.passTotal,
    scoreGroupsJson: scoreGroupsJson ?? this.scoreGroupsJson,
    sectionsJson: sectionsJson ?? this.sectionsJson,
  );
  ExamRow copyWithCompanion(ExamsCompanion data) {
    return ExamRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      title: data.title.present ? data.title.value : this.title,
      jlptLevel: data.jlptLevel.present ? data.jlptLevel.value : this.jlptLevel,
      passTotal: data.passTotal.present ? data.passTotal.value : this.passTotal,
      scoreGroupsJson: data.scoreGroupsJson.present
          ? data.scoreGroupsJson.value
          : this.scoreGroupsJson,
      sectionsJson: data.sectionsJson.present
          ? data.sectionsJson.value
          : this.sectionsJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExamRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('title: $title, ')
          ..write('jlptLevel: $jlptLevel, ')
          ..write('passTotal: $passTotal, ')
          ..write('scoreGroupsJson: $scoreGroupsJson, ')
          ..write('sectionsJson: $sectionsJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uid,
    packId,
    title,
    jlptLevel,
    passTotal,
    scoreGroupsJson,
    sectionsJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExamRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.title == this.title &&
          other.jlptLevel == this.jlptLevel &&
          other.passTotal == this.passTotal &&
          other.scoreGroupsJson == this.scoreGroupsJson &&
          other.sectionsJson == this.sectionsJson);
}

class ExamsCompanion extends UpdateCompanion<ExamRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String> title;
  final Value<String?> jlptLevel;
  final Value<int> passTotal;
  final Value<String> scoreGroupsJson;
  final Value<String> sectionsJson;
  final Value<int> rowid;
  const ExamsCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.title = const Value.absent(),
    this.jlptLevel = const Value.absent(),
    this.passTotal = const Value.absent(),
    this.scoreGroupsJson = const Value.absent(),
    this.sectionsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExamsCompanion.insert({
    required String uid,
    required String packId,
    required String title,
    this.jlptLevel = const Value.absent(),
    required int passTotal,
    required String scoreGroupsJson,
    required String sectionsJson,
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       title = Value(title),
       passTotal = Value(passTotal),
       scoreGroupsJson = Value(scoreGroupsJson),
       sectionsJson = Value(sectionsJson);
  static Insertable<ExamRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? title,
    Expression<String>? jlptLevel,
    Expression<int>? passTotal,
    Expression<String>? scoreGroupsJson,
    Expression<String>? sectionsJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (title != null) 'title': title,
      if (jlptLevel != null) 'jlpt_level': jlptLevel,
      if (passTotal != null) 'pass_total': passTotal,
      if (scoreGroupsJson != null) 'score_groups_json': scoreGroupsJson,
      if (sectionsJson != null) 'sections_json': sectionsJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExamsCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String>? title,
    Value<String?>? jlptLevel,
    Value<int>? passTotal,
    Value<String>? scoreGroupsJson,
    Value<String>? sectionsJson,
    Value<int>? rowid,
  }) {
    return ExamsCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      title: title ?? this.title,
      jlptLevel: jlptLevel ?? this.jlptLevel,
      passTotal: passTotal ?? this.passTotal,
      scoreGroupsJson: scoreGroupsJson ?? this.scoreGroupsJson,
      sectionsJson: sectionsJson ?? this.sectionsJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (jlptLevel.present) {
      map['jlpt_level'] = Variable<String>(jlptLevel.value);
    }
    if (passTotal.present) {
      map['pass_total'] = Variable<int>(passTotal.value);
    }
    if (scoreGroupsJson.present) {
      map['score_groups_json'] = Variable<String>(scoreGroupsJson.value);
    }
    if (sectionsJson.present) {
      map['sections_json'] = Variable<String>(sectionsJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamsCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('title: $title, ')
          ..write('jlptLevel: $jlptLevel, ')
          ..write('passTotal: $passTotal, ')
          ..write('scoreGroupsJson: $scoreGroupsJson, ')
          ..write('sectionsJson: $sectionsJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PassagesTable extends Passages
    with TableInfo<$PassagesTable, PassageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PassagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _examUidMeta = const VerificationMeta(
    'examUid',
  );
  @override
  late final GeneratedColumn<String> examUid = GeneratedColumn<String>(
    'exam_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _textJpMeta = const VerificationMeta('textJp');
  @override
  late final GeneratedColumn<String> textJp = GeneratedColumn<String>(
    'text_jp',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _textViMeta = const VerificationMeta('textVi');
  @override
  late final GeneratedColumn<String> textVi = GeneratedColumn<String>(
    'text_vi',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [uid, packId, examUid, textJp, textVi];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'passages';
  @override
  VerificationContext validateIntegrity(
    Insertable<PassageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('exam_uid')) {
      context.handle(
        _examUidMeta,
        examUid.isAcceptableOrUnknown(data['exam_uid']!, _examUidMeta),
      );
    }
    if (data.containsKey('text_jp')) {
      context.handle(
        _textJpMeta,
        textJp.isAcceptableOrUnknown(data['text_jp']!, _textJpMeta),
      );
    } else if (isInserting) {
      context.missing(_textJpMeta);
    }
    if (data.containsKey('text_vi')) {
      context.handle(
        _textViMeta,
        textVi.isAcceptableOrUnknown(data['text_vi']!, _textViMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  PassageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PassageRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      examUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exam_uid'],
      ),
      textJp: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text_jp'],
      )!,
      textVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text_vi'],
      ),
    );
  }

  @override
  $PassagesTable createAlias(String alias) {
    return $PassagesTable(attachedDatabase, alias);
  }
}

class PassageRow extends DataClass implements Insertable<PassageRow> {
  final String uid;
  final String packId;
  final String? examUid;
  final String textJp;
  final String? textVi;
  const PassageRow({
    required this.uid,
    required this.packId,
    this.examUid,
    required this.textJp,
    this.textVi,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    if (!nullToAbsent || examUid != null) {
      map['exam_uid'] = Variable<String>(examUid);
    }
    map['text_jp'] = Variable<String>(textJp);
    if (!nullToAbsent || textVi != null) {
      map['text_vi'] = Variable<String>(textVi);
    }
    return map;
  }

  PassagesCompanion toCompanion(bool nullToAbsent) {
    return PassagesCompanion(
      uid: Value(uid),
      packId: Value(packId),
      examUid: examUid == null && nullToAbsent
          ? const Value.absent()
          : Value(examUid),
      textJp: Value(textJp),
      textVi: textVi == null && nullToAbsent
          ? const Value.absent()
          : Value(textVi),
    );
  }

  factory PassageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PassageRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      examUid: serializer.fromJson<String?>(json['examUid']),
      textJp: serializer.fromJson<String>(json['textJp']),
      textVi: serializer.fromJson<String?>(json['textVi']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'examUid': serializer.toJson<String?>(examUid),
      'textJp': serializer.toJson<String>(textJp),
      'textVi': serializer.toJson<String?>(textVi),
    };
  }

  PassageRow copyWith({
    String? uid,
    String? packId,
    Value<String?> examUid = const Value.absent(),
    String? textJp,
    Value<String?> textVi = const Value.absent(),
  }) => PassageRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    examUid: examUid.present ? examUid.value : this.examUid,
    textJp: textJp ?? this.textJp,
    textVi: textVi.present ? textVi.value : this.textVi,
  );
  PassageRow copyWithCompanion(PassagesCompanion data) {
    return PassageRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      examUid: data.examUid.present ? data.examUid.value : this.examUid,
      textJp: data.textJp.present ? data.textJp.value : this.textJp,
      textVi: data.textVi.present ? data.textVi.value : this.textVi,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PassageRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('examUid: $examUid, ')
          ..write('textJp: $textJp, ')
          ..write('textVi: $textVi')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uid, packId, examUid, textJp, textVi);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PassageRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.examUid == this.examUid &&
          other.textJp == this.textJp &&
          other.textVi == this.textVi);
}

class PassagesCompanion extends UpdateCompanion<PassageRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String?> examUid;
  final Value<String> textJp;
  final Value<String?> textVi;
  final Value<int> rowid;
  const PassagesCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.examUid = const Value.absent(),
    this.textJp = const Value.absent(),
    this.textVi = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PassagesCompanion.insert({
    required String uid,
    required String packId,
    this.examUid = const Value.absent(),
    required String textJp,
    this.textVi = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       textJp = Value(textJp);
  static Insertable<PassageRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? examUid,
    Expression<String>? textJp,
    Expression<String>? textVi,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (examUid != null) 'exam_uid': examUid,
      if (textJp != null) 'text_jp': textJp,
      if (textVi != null) 'text_vi': textVi,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PassagesCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String?>? examUid,
    Value<String>? textJp,
    Value<String?>? textVi,
    Value<int>? rowid,
  }) {
    return PassagesCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      examUid: examUid ?? this.examUid,
      textJp: textJp ?? this.textJp,
      textVi: textVi ?? this.textVi,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (examUid.present) {
      map['exam_uid'] = Variable<String>(examUid.value);
    }
    if (textJp.present) {
      map['text_jp'] = Variable<String>(textJp.value);
    }
    if (textVi.present) {
      map['text_vi'] = Variable<String>(textVi.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PassagesCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('examUid: $examUid, ')
          ..write('textJp: $textJp, ')
          ..write('textVi: $textVi, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $QuestionsTable extends Questions
    with TableInfo<$QuestionsTable, QuestionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuestionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _examUidMeta = const VerificationMeta(
    'examUid',
  );
  @override
  late final GeneratedColumn<String> examUid = GeneratedColumn<String>(
    'exam_uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sectionIdMeta = const VerificationMeta(
    'sectionId',
  );
  @override
  late final GeneratedColumn<String> sectionId = GeneratedColumn<String>(
    'section_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _mondaiIndexMeta = const VerificationMeta(
    'mondaiIndex',
  );
  @override
  late final GeneratedColumn<int> mondaiIndex = GeneratedColumn<int>(
    'mondai_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _orderIndexMeta = const VerificationMeta(
    'orderIndex',
  );
  @override
  late final GeneratedColumn<int> orderIndex = GeneratedColumn<int>(
    'order_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionTypeMeta = const VerificationMeta(
    'questionType',
  );
  @override
  late final GeneratedColumn<String> questionType = GeneratedColumn<String>(
    'question_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scoreGroupMeta = const VerificationMeta(
    'scoreGroup',
  );
  @override
  late final GeneratedColumn<String> scoreGroup = GeneratedColumn<String>(
    'score_group',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pointsMeta = const VerificationMeta('points');
  @override
  late final GeneratedColumn<int> points = GeneratedColumn<int>(
    'points',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _explanationViMeta = const VerificationMeta(
    'explanationVi',
  );
  @override
  late final GeneratedColumn<String> explanationVi = GeneratedColumn<String>(
    'explanation_vi',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _linkedUidsJsonMeta = const VerificationMeta(
    'linkedUidsJson',
  );
  @override
  late final GeneratedColumn<String> linkedUidsJson = GeneratedColumn<String>(
    'linked_uids_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    examUid,
    sectionId,
    mondaiIndex,
    orderIndex,
    questionType,
    scoreGroup,
    points,
    payloadJson,
    explanationVi,
    linkedUidsJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'questions';
  @override
  VerificationContext validateIntegrity(
    Insertable<QuestionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('exam_uid')) {
      context.handle(
        _examUidMeta,
        examUid.isAcceptableOrUnknown(data['exam_uid']!, _examUidMeta),
      );
    }
    if (data.containsKey('section_id')) {
      context.handle(
        _sectionIdMeta,
        sectionId.isAcceptableOrUnknown(data['section_id']!, _sectionIdMeta),
      );
    }
    if (data.containsKey('mondai_index')) {
      context.handle(
        _mondaiIndexMeta,
        mondaiIndex.isAcceptableOrUnknown(
          data['mondai_index']!,
          _mondaiIndexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mondaiIndexMeta);
    }
    if (data.containsKey('order_index')) {
      context.handle(
        _orderIndexMeta,
        orderIndex.isAcceptableOrUnknown(data['order_index']!, _orderIndexMeta),
      );
    } else if (isInserting) {
      context.missing(_orderIndexMeta);
    }
    if (data.containsKey('question_type')) {
      context.handle(
        _questionTypeMeta,
        questionType.isAcceptableOrUnknown(
          data['question_type']!,
          _questionTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionTypeMeta);
    }
    if (data.containsKey('score_group')) {
      context.handle(
        _scoreGroupMeta,
        scoreGroup.isAcceptableOrUnknown(data['score_group']!, _scoreGroupMeta),
      );
    }
    if (data.containsKey('points')) {
      context.handle(
        _pointsMeta,
        points.isAcceptableOrUnknown(data['points']!, _pointsMeta),
      );
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('explanation_vi')) {
      context.handle(
        _explanationViMeta,
        explanationVi.isAcceptableOrUnknown(
          data['explanation_vi']!,
          _explanationViMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_explanationViMeta);
    }
    if (data.containsKey('linked_uids_json')) {
      context.handle(
        _linkedUidsJsonMeta,
        linkedUidsJson.isAcceptableOrUnknown(
          data['linked_uids_json']!,
          _linkedUidsJsonMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  QuestionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QuestionRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      examUid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exam_uid'],
      ),
      sectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}section_id'],
      ),
      mondaiIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}mondai_index'],
      )!,
      orderIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order_index'],
      )!,
      questionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_type'],
      )!,
      scoreGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}score_group'],
      ),
      points: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}points'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      explanationVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}explanation_vi'],
      )!,
      linkedUidsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}linked_uids_json'],
      )!,
    );
  }

  @override
  $QuestionsTable createAlias(String alias) {
    return $QuestionsTable(attachedDatabase, alias);
  }
}

class QuestionRow extends DataClass implements Insertable<QuestionRow> {
  final String uid;
  final String packId;
  final String? examUid;
  final String? sectionId;
  final int mondaiIndex;
  final int orderIndex;
  final String questionType;
  final String? scoreGroup;
  final int points;

  /// JSON đầy đủ của câu hỏi (kể cả đáp án) — dựng lại bằng `Question.fromJson` của jpack_core.
  final String payloadJson;
  final String explanationVi;
  final String linkedUidsJson;
  const QuestionRow({
    required this.uid,
    required this.packId,
    this.examUid,
    this.sectionId,
    required this.mondaiIndex,
    required this.orderIndex,
    required this.questionType,
    this.scoreGroup,
    required this.points,
    required this.payloadJson,
    required this.explanationVi,
    required this.linkedUidsJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    if (!nullToAbsent || examUid != null) {
      map['exam_uid'] = Variable<String>(examUid);
    }
    if (!nullToAbsent || sectionId != null) {
      map['section_id'] = Variable<String>(sectionId);
    }
    map['mondai_index'] = Variable<int>(mondaiIndex);
    map['order_index'] = Variable<int>(orderIndex);
    map['question_type'] = Variable<String>(questionType);
    if (!nullToAbsent || scoreGroup != null) {
      map['score_group'] = Variable<String>(scoreGroup);
    }
    map['points'] = Variable<int>(points);
    map['payload_json'] = Variable<String>(payloadJson);
    map['explanation_vi'] = Variable<String>(explanationVi);
    map['linked_uids_json'] = Variable<String>(linkedUidsJson);
    return map;
  }

  QuestionsCompanion toCompanion(bool nullToAbsent) {
    return QuestionsCompanion(
      uid: Value(uid),
      packId: Value(packId),
      examUid: examUid == null && nullToAbsent
          ? const Value.absent()
          : Value(examUid),
      sectionId: sectionId == null && nullToAbsent
          ? const Value.absent()
          : Value(sectionId),
      mondaiIndex: Value(mondaiIndex),
      orderIndex: Value(orderIndex),
      questionType: Value(questionType),
      scoreGroup: scoreGroup == null && nullToAbsent
          ? const Value.absent()
          : Value(scoreGroup),
      points: Value(points),
      payloadJson: Value(payloadJson),
      explanationVi: Value(explanationVi),
      linkedUidsJson: Value(linkedUidsJson),
    );
  }

  factory QuestionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QuestionRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      examUid: serializer.fromJson<String?>(json['examUid']),
      sectionId: serializer.fromJson<String?>(json['sectionId']),
      mondaiIndex: serializer.fromJson<int>(json['mondaiIndex']),
      orderIndex: serializer.fromJson<int>(json['orderIndex']),
      questionType: serializer.fromJson<String>(json['questionType']),
      scoreGroup: serializer.fromJson<String?>(json['scoreGroup']),
      points: serializer.fromJson<int>(json['points']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      explanationVi: serializer.fromJson<String>(json['explanationVi']),
      linkedUidsJson: serializer.fromJson<String>(json['linkedUidsJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'examUid': serializer.toJson<String?>(examUid),
      'sectionId': serializer.toJson<String?>(sectionId),
      'mondaiIndex': serializer.toJson<int>(mondaiIndex),
      'orderIndex': serializer.toJson<int>(orderIndex),
      'questionType': serializer.toJson<String>(questionType),
      'scoreGroup': serializer.toJson<String?>(scoreGroup),
      'points': serializer.toJson<int>(points),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'explanationVi': serializer.toJson<String>(explanationVi),
      'linkedUidsJson': serializer.toJson<String>(linkedUidsJson),
    };
  }

  QuestionRow copyWith({
    String? uid,
    String? packId,
    Value<String?> examUid = const Value.absent(),
    Value<String?> sectionId = const Value.absent(),
    int? mondaiIndex,
    int? orderIndex,
    String? questionType,
    Value<String?> scoreGroup = const Value.absent(),
    int? points,
    String? payloadJson,
    String? explanationVi,
    String? linkedUidsJson,
  }) => QuestionRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    examUid: examUid.present ? examUid.value : this.examUid,
    sectionId: sectionId.present ? sectionId.value : this.sectionId,
    mondaiIndex: mondaiIndex ?? this.mondaiIndex,
    orderIndex: orderIndex ?? this.orderIndex,
    questionType: questionType ?? this.questionType,
    scoreGroup: scoreGroup.present ? scoreGroup.value : this.scoreGroup,
    points: points ?? this.points,
    payloadJson: payloadJson ?? this.payloadJson,
    explanationVi: explanationVi ?? this.explanationVi,
    linkedUidsJson: linkedUidsJson ?? this.linkedUidsJson,
  );
  QuestionRow copyWithCompanion(QuestionsCompanion data) {
    return QuestionRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      examUid: data.examUid.present ? data.examUid.value : this.examUid,
      sectionId: data.sectionId.present ? data.sectionId.value : this.sectionId,
      mondaiIndex: data.mondaiIndex.present
          ? data.mondaiIndex.value
          : this.mondaiIndex,
      orderIndex: data.orderIndex.present
          ? data.orderIndex.value
          : this.orderIndex,
      questionType: data.questionType.present
          ? data.questionType.value
          : this.questionType,
      scoreGroup: data.scoreGroup.present
          ? data.scoreGroup.value
          : this.scoreGroup,
      points: data.points.present ? data.points.value : this.points,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      explanationVi: data.explanationVi.present
          ? data.explanationVi.value
          : this.explanationVi,
      linkedUidsJson: data.linkedUidsJson.present
          ? data.linkedUidsJson.value
          : this.linkedUidsJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QuestionRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('examUid: $examUid, ')
          ..write('sectionId: $sectionId, ')
          ..write('mondaiIndex: $mondaiIndex, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('questionType: $questionType, ')
          ..write('scoreGroup: $scoreGroup, ')
          ..write('points: $points, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('explanationVi: $explanationVi, ')
          ..write('linkedUidsJson: $linkedUidsJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    uid,
    packId,
    examUid,
    sectionId,
    mondaiIndex,
    orderIndex,
    questionType,
    scoreGroup,
    points,
    payloadJson,
    explanationVi,
    linkedUidsJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QuestionRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.examUid == this.examUid &&
          other.sectionId == this.sectionId &&
          other.mondaiIndex == this.mondaiIndex &&
          other.orderIndex == this.orderIndex &&
          other.questionType == this.questionType &&
          other.scoreGroup == this.scoreGroup &&
          other.points == this.points &&
          other.payloadJson == this.payloadJson &&
          other.explanationVi == this.explanationVi &&
          other.linkedUidsJson == this.linkedUidsJson);
}

class QuestionsCompanion extends UpdateCompanion<QuestionRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String?> examUid;
  final Value<String?> sectionId;
  final Value<int> mondaiIndex;
  final Value<int> orderIndex;
  final Value<String> questionType;
  final Value<String?> scoreGroup;
  final Value<int> points;
  final Value<String> payloadJson;
  final Value<String> explanationVi;
  final Value<String> linkedUidsJson;
  final Value<int> rowid;
  const QuestionsCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.examUid = const Value.absent(),
    this.sectionId = const Value.absent(),
    this.mondaiIndex = const Value.absent(),
    this.orderIndex = const Value.absent(),
    this.questionType = const Value.absent(),
    this.scoreGroup = const Value.absent(),
    this.points = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.explanationVi = const Value.absent(),
    this.linkedUidsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  QuestionsCompanion.insert({
    required String uid,
    required String packId,
    this.examUid = const Value.absent(),
    this.sectionId = const Value.absent(),
    required int mondaiIndex,
    required int orderIndex,
    required String questionType,
    this.scoreGroup = const Value.absent(),
    this.points = const Value.absent(),
    required String payloadJson,
    required String explanationVi,
    this.linkedUidsJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       mondaiIndex = Value(mondaiIndex),
       orderIndex = Value(orderIndex),
       questionType = Value(questionType),
       payloadJson = Value(payloadJson),
       explanationVi = Value(explanationVi);
  static Insertable<QuestionRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? examUid,
    Expression<String>? sectionId,
    Expression<int>? mondaiIndex,
    Expression<int>? orderIndex,
    Expression<String>? questionType,
    Expression<String>? scoreGroup,
    Expression<int>? points,
    Expression<String>? payloadJson,
    Expression<String>? explanationVi,
    Expression<String>? linkedUidsJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (examUid != null) 'exam_uid': examUid,
      if (sectionId != null) 'section_id': sectionId,
      if (mondaiIndex != null) 'mondai_index': mondaiIndex,
      if (orderIndex != null) 'order_index': orderIndex,
      if (questionType != null) 'question_type': questionType,
      if (scoreGroup != null) 'score_group': scoreGroup,
      if (points != null) 'points': points,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (explanationVi != null) 'explanation_vi': explanationVi,
      if (linkedUidsJson != null) 'linked_uids_json': linkedUidsJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  QuestionsCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String?>? examUid,
    Value<String?>? sectionId,
    Value<int>? mondaiIndex,
    Value<int>? orderIndex,
    Value<String>? questionType,
    Value<String?>? scoreGroup,
    Value<int>? points,
    Value<String>? payloadJson,
    Value<String>? explanationVi,
    Value<String>? linkedUidsJson,
    Value<int>? rowid,
  }) {
    return QuestionsCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      examUid: examUid ?? this.examUid,
      sectionId: sectionId ?? this.sectionId,
      mondaiIndex: mondaiIndex ?? this.mondaiIndex,
      orderIndex: orderIndex ?? this.orderIndex,
      questionType: questionType ?? this.questionType,
      scoreGroup: scoreGroup ?? this.scoreGroup,
      points: points ?? this.points,
      payloadJson: payloadJson ?? this.payloadJson,
      explanationVi: explanationVi ?? this.explanationVi,
      linkedUidsJson: linkedUidsJson ?? this.linkedUidsJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (examUid.present) {
      map['exam_uid'] = Variable<String>(examUid.value);
    }
    if (sectionId.present) {
      map['section_id'] = Variable<String>(sectionId.value);
    }
    if (mondaiIndex.present) {
      map['mondai_index'] = Variable<int>(mondaiIndex.value);
    }
    if (orderIndex.present) {
      map['order_index'] = Variable<int>(orderIndex.value);
    }
    if (questionType.present) {
      map['question_type'] = Variable<String>(questionType.value);
    }
    if (scoreGroup.present) {
      map['score_group'] = Variable<String>(scoreGroup.value);
    }
    if (points.present) {
      map['points'] = Variable<int>(points.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (explanationVi.present) {
      map['explanation_vi'] = Variable<String>(explanationVi.value);
    }
    if (linkedUidsJson.present) {
      map['linked_uids_json'] = Variable<String>(linkedUidsJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuestionsCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('examUid: $examUid, ')
          ..write('sectionId: $sectionId, ')
          ..write('mondaiIndex: $mondaiIndex, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('questionType: $questionType, ')
          ..write('scoreGroup: $scoreGroup, ')
          ..write('points: $points, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('explanationVi: $explanationVi, ')
          ..write('linkedUidsJson: $linkedUidsJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DictEntriesTable extends DictEntries
    with TableInfo<$DictEntriesTable, DictEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DictEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _packIdMeta = const VerificationMeta('packId');
  @override
  late final GeneratedColumn<String> packId = GeneratedColumn<String>(
    'pack_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'word',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readingMeta = const VerificationMeta(
    'reading',
  );
  @override
  late final GeneratedColumn<String> reading = GeneratedColumn<String>(
    'reading',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _meaningViMeta = const VerificationMeta(
    'meaningVi',
  );
  @override
  late final GeneratedColumn<String> meaningVi = GeneratedColumn<String>(
    'meaning_vi',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _posMeta = const VerificationMeta('pos');
  @override
  late final GeneratedColumn<String> pos = GeneratedColumn<String>(
    'pos',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    uid,
    packId,
    word,
    reading,
    meaningVi,
    pos,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dict_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<DictEntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('pack_id')) {
      context.handle(
        _packIdMeta,
        packId.isAcceptableOrUnknown(data['pack_id']!, _packIdMeta),
      );
    } else if (isInserting) {
      context.missing(_packIdMeta);
    }
    if (data.containsKey('word')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['word']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('reading')) {
      context.handle(
        _readingMeta,
        reading.isAcceptableOrUnknown(data['reading']!, _readingMeta),
      );
    } else if (isInserting) {
      context.missing(_readingMeta);
    }
    if (data.containsKey('meaning_vi')) {
      context.handle(
        _meaningViMeta,
        meaningVi.isAcceptableOrUnknown(data['meaning_vi']!, _meaningViMeta),
      );
    } else if (isInserting) {
      context.missing(_meaningViMeta);
    }
    if (data.containsKey('pos')) {
      context.handle(
        _posMeta,
        pos.isAcceptableOrUnknown(data['pos']!, _posMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {uid};
  @override
  DictEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DictEntryRow(
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      )!,
      packId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pack_id'],
      )!,
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word'],
      )!,
      reading: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading'],
      )!,
      meaningVi: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}meaning_vi'],
      )!,
      pos: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pos'],
      ),
    );
  }

  @override
  $DictEntriesTable createAlias(String alias) {
    return $DictEntriesTable(attachedDatabase, alias);
  }
}

class DictEntryRow extends DataClass implements Insertable<DictEntryRow> {
  final String uid;
  final String packId;
  final String word;
  final String reading;
  final String meaningVi;
  final String? pos;
  const DictEntryRow({
    required this.uid,
    required this.packId,
    required this.word,
    required this.reading,
    required this.meaningVi,
    this.pos,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['uid'] = Variable<String>(uid);
    map['pack_id'] = Variable<String>(packId);
    map['word'] = Variable<String>(word);
    map['reading'] = Variable<String>(reading);
    map['meaning_vi'] = Variable<String>(meaningVi);
    if (!nullToAbsent || pos != null) {
      map['pos'] = Variable<String>(pos);
    }
    return map;
  }

  DictEntriesCompanion toCompanion(bool nullToAbsent) {
    return DictEntriesCompanion(
      uid: Value(uid),
      packId: Value(packId),
      word: Value(word),
      reading: Value(reading),
      meaningVi: Value(meaningVi),
      pos: pos == null && nullToAbsent ? const Value.absent() : Value(pos),
    );
  }

  factory DictEntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DictEntryRow(
      uid: serializer.fromJson<String>(json['uid']),
      packId: serializer.fromJson<String>(json['packId']),
      word: serializer.fromJson<String>(json['word']),
      reading: serializer.fromJson<String>(json['reading']),
      meaningVi: serializer.fromJson<String>(json['meaningVi']),
      pos: serializer.fromJson<String?>(json['pos']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'uid': serializer.toJson<String>(uid),
      'packId': serializer.toJson<String>(packId),
      'word': serializer.toJson<String>(word),
      'reading': serializer.toJson<String>(reading),
      'meaningVi': serializer.toJson<String>(meaningVi),
      'pos': serializer.toJson<String?>(pos),
    };
  }

  DictEntryRow copyWith({
    String? uid,
    String? packId,
    String? word,
    String? reading,
    String? meaningVi,
    Value<String?> pos = const Value.absent(),
  }) => DictEntryRow(
    uid: uid ?? this.uid,
    packId: packId ?? this.packId,
    word: word ?? this.word,
    reading: reading ?? this.reading,
    meaningVi: meaningVi ?? this.meaningVi,
    pos: pos.present ? pos.value : this.pos,
  );
  DictEntryRow copyWithCompanion(DictEntriesCompanion data) {
    return DictEntryRow(
      uid: data.uid.present ? data.uid.value : this.uid,
      packId: data.packId.present ? data.packId.value : this.packId,
      word: data.word.present ? data.word.value : this.word,
      reading: data.reading.present ? data.reading.value : this.reading,
      meaningVi: data.meaningVi.present ? data.meaningVi.value : this.meaningVi,
      pos: data.pos.present ? data.pos.value : this.pos,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DictEntryRow(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('word: $word, ')
          ..write('reading: $reading, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('pos: $pos')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(uid, packId, word, reading, meaningVi, pos);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DictEntryRow &&
          other.uid == this.uid &&
          other.packId == this.packId &&
          other.word == this.word &&
          other.reading == this.reading &&
          other.meaningVi == this.meaningVi &&
          other.pos == this.pos);
}

class DictEntriesCompanion extends UpdateCompanion<DictEntryRow> {
  final Value<String> uid;
  final Value<String> packId;
  final Value<String> word;
  final Value<String> reading;
  final Value<String> meaningVi;
  final Value<String?> pos;
  final Value<int> rowid;
  const DictEntriesCompanion({
    this.uid = const Value.absent(),
    this.packId = const Value.absent(),
    this.word = const Value.absent(),
    this.reading = const Value.absent(),
    this.meaningVi = const Value.absent(),
    this.pos = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DictEntriesCompanion.insert({
    required String uid,
    required String packId,
    required String word,
    required String reading,
    required String meaningVi,
    this.pos = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : uid = Value(uid),
       packId = Value(packId),
       word = Value(word),
       reading = Value(reading),
       meaningVi = Value(meaningVi);
  static Insertable<DictEntryRow> custom({
    Expression<String>? uid,
    Expression<String>? packId,
    Expression<String>? word,
    Expression<String>? reading,
    Expression<String>? meaningVi,
    Expression<String>? pos,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (uid != null) 'uid': uid,
      if (packId != null) 'pack_id': packId,
      if (word != null) 'word': word,
      if (reading != null) 'reading': reading,
      if (meaningVi != null) 'meaning_vi': meaningVi,
      if (pos != null) 'pos': pos,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DictEntriesCompanion copyWith({
    Value<String>? uid,
    Value<String>? packId,
    Value<String>? word,
    Value<String>? reading,
    Value<String>? meaningVi,
    Value<String?>? pos,
    Value<int>? rowid,
  }) {
    return DictEntriesCompanion(
      uid: uid ?? this.uid,
      packId: packId ?? this.packId,
      word: word ?? this.word,
      reading: reading ?? this.reading,
      meaningVi: meaningVi ?? this.meaningVi,
      pos: pos ?? this.pos,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    if (packId.present) {
      map['pack_id'] = Variable<String>(packId.value);
    }
    if (word.present) {
      map['word'] = Variable<String>(word.value);
    }
    if (reading.present) {
      map['reading'] = Variable<String>(reading.value);
    }
    if (meaningVi.present) {
      map['meaning_vi'] = Variable<String>(meaningVi.value);
    }
    if (pos.present) {
      map['pos'] = Variable<String>(pos.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DictEntriesCompanion(')
          ..write('uid: $uid, ')
          ..write('packId: $packId, ')
          ..write('word: $word, ')
          ..write('reading: $reading, ')
          ..write('meaningVi: $meaningVi, ')
          ..write('pos: $pos, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ContentDatabase extends GeneratedDatabase {
  _$ContentDatabase(QueryExecutor e) : super(e);
  $ContentDatabaseManager get managers => $ContentDatabaseManager(this);
  late final $PacksTable packs = $PacksTable(this);
  late final $LessonsTable lessons = $LessonsTable(this);
  late final $VocabsTable vocabs = $VocabsTable(this);
  late final $KanjisTable kanjis = $KanjisTable(this);
  late final $GrammarsTable grammars = $GrammarsTable(this);
  late final $ExamsTable exams = $ExamsTable(this);
  late final $PassagesTable passages = $PassagesTable(this);
  late final $QuestionsTable questions = $QuestionsTable(this);
  late final $DictEntriesTable dictEntries = $DictEntriesTable(this);
  late final Index idxVocabsPackLesson = Index(
    'idx_vocabs_pack_lesson',
    'CREATE INDEX idx_vocabs_pack_lesson ON vocabs (pack_id, lesson_uid)',
  );
  late final Index idxKanjisCharacter = Index(
    'idx_kanjis_character',
    'CREATE INDEX idx_kanjis_character ON kanjis (character)',
  );
  late final Index idxKanjisPackLesson = Index(
    'idx_kanjis_pack_lesson',
    'CREATE INDEX idx_kanjis_pack_lesson ON kanjis (pack_id, lesson_uid)',
  );
  late final Index idxGrammarsPackLesson = Index(
    'idx_grammars_pack_lesson',
    'CREATE INDEX idx_grammars_pack_lesson ON grammars (pack_id, lesson_uid)',
  );
  late final Index idxQuestionsExamSection = Index(
    'idx_questions_exam_section',
    'CREATE INDEX idx_questions_exam_section ON questions (exam_uid, section_id, order_index)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    packs,
    lessons,
    vocabs,
    kanjis,
    grammars,
    exams,
    passages,
    questions,
    dictEntries,
    idxVocabsPackLesson,
    idxKanjisCharacter,
    idxKanjisPackLesson,
    idxGrammarsPackLesson,
    idxQuestionsExamSection,
  ];
}

typedef $$PacksTableCreateCompanionBuilder =
    PacksCompanion Function({
      required String packId,
      required String name,
      required String version,
      required String packType,
      Value<String?> jlptLevel,
      required String source,
      Value<String?> driveFileId,
      Value<String?> md5,
      Value<bool> isEnabled,
      required int sizeBytes,
      required String mediaDir,
      required int installedAt,
      Value<int> rowid,
    });
typedef $$PacksTableUpdateCompanionBuilder =
    PacksCompanion Function({
      Value<String> packId,
      Value<String> name,
      Value<String> version,
      Value<String> packType,
      Value<String?> jlptLevel,
      Value<String> source,
      Value<String?> driveFileId,
      Value<String?> md5,
      Value<bool> isEnabled,
      Value<int> sizeBytes,
      Value<String> mediaDir,
      Value<int> installedAt,
      Value<int> rowid,
    });

class $$PacksTableFilterComposer
    extends Composer<_$ContentDatabase, $PacksTable> {
  $$PacksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packType => $composableBuilder(
    column: $table.packType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get jlptLevel => $composableBuilder(
    column: $table.jlptLevel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get driveFileId => $composableBuilder(
    column: $table.driveFileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get md5 => $composableBuilder(
    column: $table.md5,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaDir => $composableBuilder(
    column: $table.mediaDir,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PacksTableOrderingComposer
    extends Composer<_$ContentDatabase, $PacksTable> {
  $$PacksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packType => $composableBuilder(
    column: $table.packType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get jlptLevel => $composableBuilder(
    column: $table.jlptLevel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get driveFileId => $composableBuilder(
    column: $table.driveFileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get md5 => $composableBuilder(
    column: $table.md5,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEnabled => $composableBuilder(
    column: $table.isEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaDir => $composableBuilder(
    column: $table.mediaDir,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PacksTableAnnotationComposer
    extends Composer<_$ContentDatabase, $PacksTable> {
  $$PacksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get packType =>
      $composableBuilder(column: $table.packType, builder: (column) => column);

  GeneratedColumn<String> get jlptLevel =>
      $composableBuilder(column: $table.jlptLevel, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get driveFileId => $composableBuilder(
    column: $table.driveFileId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get md5 =>
      $composableBuilder(column: $table.md5, builder: (column) => column);

  GeneratedColumn<bool> get isEnabled =>
      $composableBuilder(column: $table.isEnabled, builder: (column) => column);

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<String> get mediaDir =>
      $composableBuilder(column: $table.mediaDir, builder: (column) => column);

  GeneratedColumn<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => column,
  );
}

class $$PacksTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $PacksTable,
          PackRow,
          $$PacksTableFilterComposer,
          $$PacksTableOrderingComposer,
          $$PacksTableAnnotationComposer,
          $$PacksTableCreateCompanionBuilder,
          $$PacksTableUpdateCompanionBuilder,
          (PackRow, BaseReferences<_$ContentDatabase, $PacksTable, PackRow>),
          PackRow,
          PrefetchHooks Function()
        > {
  $$PacksTableTableManager(_$ContentDatabase db, $PacksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PacksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PacksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PacksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> packId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> version = const Value.absent(),
                Value<String> packType = const Value.absent(),
                Value<String?> jlptLevel = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> driveFileId = const Value.absent(),
                Value<String?> md5 = const Value.absent(),
                Value<bool> isEnabled = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<String> mediaDir = const Value.absent(),
                Value<int> installedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PacksCompanion(
                packId: packId,
                name: name,
                version: version,
                packType: packType,
                jlptLevel: jlptLevel,
                source: source,
                driveFileId: driveFileId,
                md5: md5,
                isEnabled: isEnabled,
                sizeBytes: sizeBytes,
                mediaDir: mediaDir,
                installedAt: installedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String packId,
                required String name,
                required String version,
                required String packType,
                Value<String?> jlptLevel = const Value.absent(),
                required String source,
                Value<String?> driveFileId = const Value.absent(),
                Value<String?> md5 = const Value.absent(),
                Value<bool> isEnabled = const Value.absent(),
                required int sizeBytes,
                required String mediaDir,
                required int installedAt,
                Value<int> rowid = const Value.absent(),
              }) => PacksCompanion.insert(
                packId: packId,
                name: name,
                version: version,
                packType: packType,
                jlptLevel: jlptLevel,
                source: source,
                driveFileId: driveFileId,
                md5: md5,
                isEnabled: isEnabled,
                sizeBytes: sizeBytes,
                mediaDir: mediaDir,
                installedAt: installedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PacksTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $PacksTable,
      PackRow,
      $$PacksTableFilterComposer,
      $$PacksTableOrderingComposer,
      $$PacksTableAnnotationComposer,
      $$PacksTableCreateCompanionBuilder,
      $$PacksTableUpdateCompanionBuilder,
      (PackRow, BaseReferences<_$ContentDatabase, $PacksTable, PackRow>),
      PackRow,
      PrefetchHooks Function()
    >;
typedef $$LessonsTableCreateCompanionBuilder =
    LessonsCompanion Function({
      required String uid,
      required String packId,
      required String title,
      required int orderIndex,
      Value<int> rowid,
    });
typedef $$LessonsTableUpdateCompanionBuilder =
    LessonsCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String> title,
      Value<int> orderIndex,
      Value<int> rowid,
    });

class $$LessonsTableFilterComposer
    extends Composer<_$ContentDatabase, $LessonsTable> {
  $$LessonsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LessonsTableOrderingComposer
    extends Composer<_$ContentDatabase, $LessonsTable> {
  $$LessonsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LessonsTableAnnotationComposer
    extends Composer<_$ContentDatabase, $LessonsTable> {
  $$LessonsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => column,
  );
}

class $$LessonsTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $LessonsTable,
          LessonRow,
          $$LessonsTableFilterComposer,
          $$LessonsTableOrderingComposer,
          $$LessonsTableAnnotationComposer,
          $$LessonsTableCreateCompanionBuilder,
          $$LessonsTableUpdateCompanionBuilder,
          (
            LessonRow,
            BaseReferences<_$ContentDatabase, $LessonsTable, LessonRow>,
          ),
          LessonRow,
          PrefetchHooks Function()
        > {
  $$LessonsTableTableManager(_$ContentDatabase db, $LessonsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LessonsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LessonsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LessonsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LessonsCompanion(
                uid: uid,
                packId: packId,
                title: title,
                orderIndex: orderIndex,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                required String title,
                required int orderIndex,
                Value<int> rowid = const Value.absent(),
              }) => LessonsCompanion.insert(
                uid: uid,
                packId: packId,
                title: title,
                orderIndex: orderIndex,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LessonsTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $LessonsTable,
      LessonRow,
      $$LessonsTableFilterComposer,
      $$LessonsTableOrderingComposer,
      $$LessonsTableAnnotationComposer,
      $$LessonsTableCreateCompanionBuilder,
      $$LessonsTableUpdateCompanionBuilder,
      (LessonRow, BaseReferences<_$ContentDatabase, $LessonsTable, LessonRow>),
      LessonRow,
      PrefetchHooks Function()
    >;
typedef $$VocabsTableCreateCompanionBuilder =
    VocabsCompanion Function({
      required String uid,
      required String packId,
      Value<String?> lessonUid,
      required String word,
      required String reading,
      Value<int?> pitch,
      Value<String?> hanViet,
      required String meaningVi,
      Value<String?> pos,
      Value<String?> audioPath,
      Value<String> examplesJson,
      Value<int> rowid,
    });
typedef $$VocabsTableUpdateCompanionBuilder =
    VocabsCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String?> lessonUid,
      Value<String> word,
      Value<String> reading,
      Value<int?> pitch,
      Value<String?> hanViet,
      Value<String> meaningVi,
      Value<String?> pos,
      Value<String?> audioPath,
      Value<String> examplesJson,
      Value<int> rowid,
    });

class $$VocabsTableFilterComposer
    extends Composer<_$ContentDatabase, $VocabsTable> {
  $$VocabsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pitch => $composableBuilder(
    column: $table.pitch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hanViet => $composableBuilder(
    column: $table.hanViet,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pos => $composableBuilder(
    column: $table.pos,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get audioPath => $composableBuilder(
    column: $table.audioPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VocabsTableOrderingComposer
    extends Composer<_$ContentDatabase, $VocabsTable> {
  $$VocabsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pitch => $composableBuilder(
    column: $table.pitch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hanViet => $composableBuilder(
    column: $table.hanViet,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pos => $composableBuilder(
    column: $table.pos,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get audioPath => $composableBuilder(
    column: $table.audioPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VocabsTableAnnotationComposer
    extends Composer<_$ContentDatabase, $VocabsTable> {
  $$VocabsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get lessonUid =>
      $composableBuilder(column: $table.lessonUid, builder: (column) => column);

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get reading =>
      $composableBuilder(column: $table.reading, builder: (column) => column);

  GeneratedColumn<int> get pitch =>
      $composableBuilder(column: $table.pitch, builder: (column) => column);

  GeneratedColumn<String> get hanViet =>
      $composableBuilder(column: $table.hanViet, builder: (column) => column);

  GeneratedColumn<String> get meaningVi =>
      $composableBuilder(column: $table.meaningVi, builder: (column) => column);

  GeneratedColumn<String> get pos =>
      $composableBuilder(column: $table.pos, builder: (column) => column);

  GeneratedColumn<String> get audioPath =>
      $composableBuilder(column: $table.audioPath, builder: (column) => column);

  GeneratedColumn<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => column,
  );
}

class $$VocabsTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $VocabsTable,
          VocabRow,
          $$VocabsTableFilterComposer,
          $$VocabsTableOrderingComposer,
          $$VocabsTableAnnotationComposer,
          $$VocabsTableCreateCompanionBuilder,
          $$VocabsTableUpdateCompanionBuilder,
          (VocabRow, BaseReferences<_$ContentDatabase, $VocabsTable, VocabRow>),
          VocabRow,
          PrefetchHooks Function()
        > {
  $$VocabsTableTableManager(_$ContentDatabase db, $VocabsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VocabsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VocabsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VocabsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String?> lessonUid = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> reading = const Value.absent(),
                Value<int?> pitch = const Value.absent(),
                Value<String?> hanViet = const Value.absent(),
                Value<String> meaningVi = const Value.absent(),
                Value<String?> pos = const Value.absent(),
                Value<String?> audioPath = const Value.absent(),
                Value<String> examplesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabsCompanion(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                word: word,
                reading: reading,
                pitch: pitch,
                hanViet: hanViet,
                meaningVi: meaningVi,
                pos: pos,
                audioPath: audioPath,
                examplesJson: examplesJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                Value<String?> lessonUid = const Value.absent(),
                required String word,
                required String reading,
                Value<int?> pitch = const Value.absent(),
                Value<String?> hanViet = const Value.absent(),
                required String meaningVi,
                Value<String?> pos = const Value.absent(),
                Value<String?> audioPath = const Value.absent(),
                Value<String> examplesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabsCompanion.insert(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                word: word,
                reading: reading,
                pitch: pitch,
                hanViet: hanViet,
                meaningVi: meaningVi,
                pos: pos,
                audioPath: audioPath,
                examplesJson: examplesJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VocabsTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $VocabsTable,
      VocabRow,
      $$VocabsTableFilterComposer,
      $$VocabsTableOrderingComposer,
      $$VocabsTableAnnotationComposer,
      $$VocabsTableCreateCompanionBuilder,
      $$VocabsTableUpdateCompanionBuilder,
      (VocabRow, BaseReferences<_$ContentDatabase, $VocabsTable, VocabRow>),
      VocabRow,
      PrefetchHooks Function()
    >;
typedef $$KanjisTableCreateCompanionBuilder =
    KanjisCompanion Function({
      required String uid,
      required String packId,
      Value<String?> lessonUid,
      required String character,
      Value<String?> hanViet,
      Value<String> onyomiJson,
      Value<String> kunyomiJson,
      Value<int?> strokes,
      Value<String> radicalsJson,
      required String meaningVi,
      Value<String?> mnemonicVi,
      Value<String?> svgPath,
      Value<int> rowid,
    });
typedef $$KanjisTableUpdateCompanionBuilder =
    KanjisCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String?> lessonUid,
      Value<String> character,
      Value<String?> hanViet,
      Value<String> onyomiJson,
      Value<String> kunyomiJson,
      Value<int?> strokes,
      Value<String> radicalsJson,
      Value<String> meaningVi,
      Value<String?> mnemonicVi,
      Value<String?> svgPath,
      Value<int> rowid,
    });

class $$KanjisTableFilterComposer
    extends Composer<_$ContentDatabase, $KanjisTable> {
  $$KanjisTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get character => $composableBuilder(
    column: $table.character,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hanViet => $composableBuilder(
    column: $table.hanViet,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get onyomiJson => $composableBuilder(
    column: $table.onyomiJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kunyomiJson => $composableBuilder(
    column: $table.kunyomiJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get strokes => $composableBuilder(
    column: $table.strokes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get radicalsJson => $composableBuilder(
    column: $table.radicalsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mnemonicVi => $composableBuilder(
    column: $table.mnemonicVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get svgPath => $composableBuilder(
    column: $table.svgPath,
    builder: (column) => ColumnFilters(column),
  );
}

class $$KanjisTableOrderingComposer
    extends Composer<_$ContentDatabase, $KanjisTable> {
  $$KanjisTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get character => $composableBuilder(
    column: $table.character,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hanViet => $composableBuilder(
    column: $table.hanViet,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get onyomiJson => $composableBuilder(
    column: $table.onyomiJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kunyomiJson => $composableBuilder(
    column: $table.kunyomiJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get strokes => $composableBuilder(
    column: $table.strokes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get radicalsJson => $composableBuilder(
    column: $table.radicalsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mnemonicVi => $composableBuilder(
    column: $table.mnemonicVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get svgPath => $composableBuilder(
    column: $table.svgPath,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$KanjisTableAnnotationComposer
    extends Composer<_$ContentDatabase, $KanjisTable> {
  $$KanjisTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get lessonUid =>
      $composableBuilder(column: $table.lessonUid, builder: (column) => column);

  GeneratedColumn<String> get character =>
      $composableBuilder(column: $table.character, builder: (column) => column);

  GeneratedColumn<String> get hanViet =>
      $composableBuilder(column: $table.hanViet, builder: (column) => column);

  GeneratedColumn<String> get onyomiJson => $composableBuilder(
    column: $table.onyomiJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kunyomiJson => $composableBuilder(
    column: $table.kunyomiJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get strokes =>
      $composableBuilder(column: $table.strokes, builder: (column) => column);

  GeneratedColumn<String> get radicalsJson => $composableBuilder(
    column: $table.radicalsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get meaningVi =>
      $composableBuilder(column: $table.meaningVi, builder: (column) => column);

  GeneratedColumn<String> get mnemonicVi => $composableBuilder(
    column: $table.mnemonicVi,
    builder: (column) => column,
  );

  GeneratedColumn<String> get svgPath =>
      $composableBuilder(column: $table.svgPath, builder: (column) => column);
}

class $$KanjisTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $KanjisTable,
          KanjiRow,
          $$KanjisTableFilterComposer,
          $$KanjisTableOrderingComposer,
          $$KanjisTableAnnotationComposer,
          $$KanjisTableCreateCompanionBuilder,
          $$KanjisTableUpdateCompanionBuilder,
          (KanjiRow, BaseReferences<_$ContentDatabase, $KanjisTable, KanjiRow>),
          KanjiRow,
          PrefetchHooks Function()
        > {
  $$KanjisTableTableManager(_$ContentDatabase db, $KanjisTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$KanjisTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$KanjisTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$KanjisTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String?> lessonUid = const Value.absent(),
                Value<String> character = const Value.absent(),
                Value<String?> hanViet = const Value.absent(),
                Value<String> onyomiJson = const Value.absent(),
                Value<String> kunyomiJson = const Value.absent(),
                Value<int?> strokes = const Value.absent(),
                Value<String> radicalsJson = const Value.absent(),
                Value<String> meaningVi = const Value.absent(),
                Value<String?> mnemonicVi = const Value.absent(),
                Value<String?> svgPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => KanjisCompanion(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                character: character,
                hanViet: hanViet,
                onyomiJson: onyomiJson,
                kunyomiJson: kunyomiJson,
                strokes: strokes,
                radicalsJson: radicalsJson,
                meaningVi: meaningVi,
                mnemonicVi: mnemonicVi,
                svgPath: svgPath,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                Value<String?> lessonUid = const Value.absent(),
                required String character,
                Value<String?> hanViet = const Value.absent(),
                Value<String> onyomiJson = const Value.absent(),
                Value<String> kunyomiJson = const Value.absent(),
                Value<int?> strokes = const Value.absent(),
                Value<String> radicalsJson = const Value.absent(),
                required String meaningVi,
                Value<String?> mnemonicVi = const Value.absent(),
                Value<String?> svgPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => KanjisCompanion.insert(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                character: character,
                hanViet: hanViet,
                onyomiJson: onyomiJson,
                kunyomiJson: kunyomiJson,
                strokes: strokes,
                radicalsJson: radicalsJson,
                meaningVi: meaningVi,
                mnemonicVi: mnemonicVi,
                svgPath: svgPath,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$KanjisTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $KanjisTable,
      KanjiRow,
      $$KanjisTableFilterComposer,
      $$KanjisTableOrderingComposer,
      $$KanjisTableAnnotationComposer,
      $$KanjisTableCreateCompanionBuilder,
      $$KanjisTableUpdateCompanionBuilder,
      (KanjiRow, BaseReferences<_$ContentDatabase, $KanjisTable, KanjiRow>),
      KanjiRow,
      PrefetchHooks Function()
    >;
typedef $$GrammarsTableCreateCompanionBuilder =
    GrammarsCompanion Function({
      required String uid,
      required String packId,
      Value<String?> lessonUid,
      required String pattern,
      Value<String?> structure,
      required String meaningVi,
      Value<String?> usageNotes,
      Value<String?> compareNotes,
      Value<String> examplesJson,
      Value<String?> extrasJson,
      Value<int> rowid,
    });
typedef $$GrammarsTableUpdateCompanionBuilder =
    GrammarsCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String?> lessonUid,
      Value<String> pattern,
      Value<String?> structure,
      Value<String> meaningVi,
      Value<String?> usageNotes,
      Value<String?> compareNotes,
      Value<String> examplesJson,
      Value<String?> extrasJson,
      Value<int> rowid,
    });

class $$GrammarsTableFilterComposer
    extends Composer<_$ContentDatabase, $GrammarsTable> {
  $$GrammarsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pattern => $composableBuilder(
    column: $table.pattern,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get structure => $composableBuilder(
    column: $table.structure,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get usageNotes => $composableBuilder(
    column: $table.usageNotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get compareNotes => $composableBuilder(
    column: $table.compareNotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GrammarsTableOrderingComposer
    extends Composer<_$ContentDatabase, $GrammarsTable> {
  $$GrammarsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lessonUid => $composableBuilder(
    column: $table.lessonUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pattern => $composableBuilder(
    column: $table.pattern,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get structure => $composableBuilder(
    column: $table.structure,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get usageNotes => $composableBuilder(
    column: $table.usageNotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get compareNotes => $composableBuilder(
    column: $table.compareNotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GrammarsTableAnnotationComposer
    extends Composer<_$ContentDatabase, $GrammarsTable> {
  $$GrammarsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get lessonUid =>
      $composableBuilder(column: $table.lessonUid, builder: (column) => column);

  GeneratedColumn<String> get pattern =>
      $composableBuilder(column: $table.pattern, builder: (column) => column);

  GeneratedColumn<String> get structure =>
      $composableBuilder(column: $table.structure, builder: (column) => column);

  GeneratedColumn<String> get meaningVi =>
      $composableBuilder(column: $table.meaningVi, builder: (column) => column);

  GeneratedColumn<String> get usageNotes => $composableBuilder(
    column: $table.usageNotes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get compareNotes => $composableBuilder(
    column: $table.compareNotes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get examplesJson => $composableBuilder(
    column: $table.examplesJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get extrasJson => $composableBuilder(
    column: $table.extrasJson,
    builder: (column) => column,
  );
}

class $$GrammarsTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $GrammarsTable,
          GrammarRow,
          $$GrammarsTableFilterComposer,
          $$GrammarsTableOrderingComposer,
          $$GrammarsTableAnnotationComposer,
          $$GrammarsTableCreateCompanionBuilder,
          $$GrammarsTableUpdateCompanionBuilder,
          (
            GrammarRow,
            BaseReferences<_$ContentDatabase, $GrammarsTable, GrammarRow>,
          ),
          GrammarRow,
          PrefetchHooks Function()
        > {
  $$GrammarsTableTableManager(_$ContentDatabase db, $GrammarsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GrammarsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GrammarsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GrammarsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String?> lessonUid = const Value.absent(),
                Value<String> pattern = const Value.absent(),
                Value<String?> structure = const Value.absent(),
                Value<String> meaningVi = const Value.absent(),
                Value<String?> usageNotes = const Value.absent(),
                Value<String?> compareNotes = const Value.absent(),
                Value<String> examplesJson = const Value.absent(),
                Value<String?> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GrammarsCompanion(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                pattern: pattern,
                structure: structure,
                meaningVi: meaningVi,
                usageNotes: usageNotes,
                compareNotes: compareNotes,
                examplesJson: examplesJson,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                Value<String?> lessonUid = const Value.absent(),
                required String pattern,
                Value<String?> structure = const Value.absent(),
                required String meaningVi,
                Value<String?> usageNotes = const Value.absent(),
                Value<String?> compareNotes = const Value.absent(),
                Value<String> examplesJson = const Value.absent(),
                Value<String?> extrasJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GrammarsCompanion.insert(
                uid: uid,
                packId: packId,
                lessonUid: lessonUid,
                pattern: pattern,
                structure: structure,
                meaningVi: meaningVi,
                usageNotes: usageNotes,
                compareNotes: compareNotes,
                examplesJson: examplesJson,
                extrasJson: extrasJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GrammarsTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $GrammarsTable,
      GrammarRow,
      $$GrammarsTableFilterComposer,
      $$GrammarsTableOrderingComposer,
      $$GrammarsTableAnnotationComposer,
      $$GrammarsTableCreateCompanionBuilder,
      $$GrammarsTableUpdateCompanionBuilder,
      (
        GrammarRow,
        BaseReferences<_$ContentDatabase, $GrammarsTable, GrammarRow>,
      ),
      GrammarRow,
      PrefetchHooks Function()
    >;
typedef $$ExamsTableCreateCompanionBuilder =
    ExamsCompanion Function({
      required String uid,
      required String packId,
      required String title,
      Value<String?> jlptLevel,
      required int passTotal,
      required String scoreGroupsJson,
      required String sectionsJson,
      Value<int> rowid,
    });
typedef $$ExamsTableUpdateCompanionBuilder =
    ExamsCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String> title,
      Value<String?> jlptLevel,
      Value<int> passTotal,
      Value<String> scoreGroupsJson,
      Value<String> sectionsJson,
      Value<int> rowid,
    });

class $$ExamsTableFilterComposer
    extends Composer<_$ContentDatabase, $ExamsTable> {
  $$ExamsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get jlptLevel => $composableBuilder(
    column: $table.jlptLevel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get passTotal => $composableBuilder(
    column: $table.passTotal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scoreGroupsJson => $composableBuilder(
    column: $table.scoreGroupsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sectionsJson => $composableBuilder(
    column: $table.sectionsJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ExamsTableOrderingComposer
    extends Composer<_$ContentDatabase, $ExamsTable> {
  $$ExamsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get jlptLevel => $composableBuilder(
    column: $table.jlptLevel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get passTotal => $composableBuilder(
    column: $table.passTotal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scoreGroupsJson => $composableBuilder(
    column: $table.scoreGroupsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sectionsJson => $composableBuilder(
    column: $table.sectionsJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ExamsTableAnnotationComposer
    extends Composer<_$ContentDatabase, $ExamsTable> {
  $$ExamsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get jlptLevel =>
      $composableBuilder(column: $table.jlptLevel, builder: (column) => column);

  GeneratedColumn<int> get passTotal =>
      $composableBuilder(column: $table.passTotal, builder: (column) => column);

  GeneratedColumn<String> get scoreGroupsJson => $composableBuilder(
    column: $table.scoreGroupsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sectionsJson => $composableBuilder(
    column: $table.sectionsJson,
    builder: (column) => column,
  );
}

class $$ExamsTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $ExamsTable,
          ExamRow,
          $$ExamsTableFilterComposer,
          $$ExamsTableOrderingComposer,
          $$ExamsTableAnnotationComposer,
          $$ExamsTableCreateCompanionBuilder,
          $$ExamsTableUpdateCompanionBuilder,
          (ExamRow, BaseReferences<_$ContentDatabase, $ExamsTable, ExamRow>),
          ExamRow,
          PrefetchHooks Function()
        > {
  $$ExamsTableTableManager(_$ContentDatabase db, $ExamsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExamsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExamsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExamsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> jlptLevel = const Value.absent(),
                Value<int> passTotal = const Value.absent(),
                Value<String> scoreGroupsJson = const Value.absent(),
                Value<String> sectionsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExamsCompanion(
                uid: uid,
                packId: packId,
                title: title,
                jlptLevel: jlptLevel,
                passTotal: passTotal,
                scoreGroupsJson: scoreGroupsJson,
                sectionsJson: sectionsJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                required String title,
                Value<String?> jlptLevel = const Value.absent(),
                required int passTotal,
                required String scoreGroupsJson,
                required String sectionsJson,
                Value<int> rowid = const Value.absent(),
              }) => ExamsCompanion.insert(
                uid: uid,
                packId: packId,
                title: title,
                jlptLevel: jlptLevel,
                passTotal: passTotal,
                scoreGroupsJson: scoreGroupsJson,
                sectionsJson: sectionsJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ExamsTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $ExamsTable,
      ExamRow,
      $$ExamsTableFilterComposer,
      $$ExamsTableOrderingComposer,
      $$ExamsTableAnnotationComposer,
      $$ExamsTableCreateCompanionBuilder,
      $$ExamsTableUpdateCompanionBuilder,
      (ExamRow, BaseReferences<_$ContentDatabase, $ExamsTable, ExamRow>),
      ExamRow,
      PrefetchHooks Function()
    >;
typedef $$PassagesTableCreateCompanionBuilder =
    PassagesCompanion Function({
      required String uid,
      required String packId,
      Value<String?> examUid,
      required String textJp,
      Value<String?> textVi,
      Value<int> rowid,
    });
typedef $$PassagesTableUpdateCompanionBuilder =
    PassagesCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String?> examUid,
      Value<String> textJp,
      Value<String?> textVi,
      Value<int> rowid,
    });

class $$PassagesTableFilterComposer
    extends Composer<_$ContentDatabase, $PassagesTable> {
  $$PassagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examUid => $composableBuilder(
    column: $table.examUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get textJp => $composableBuilder(
    column: $table.textJp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get textVi => $composableBuilder(
    column: $table.textVi,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PassagesTableOrderingComposer
    extends Composer<_$ContentDatabase, $PassagesTable> {
  $$PassagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examUid => $composableBuilder(
    column: $table.examUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get textJp => $composableBuilder(
    column: $table.textJp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get textVi => $composableBuilder(
    column: $table.textVi,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PassagesTableAnnotationComposer
    extends Composer<_$ContentDatabase, $PassagesTable> {
  $$PassagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get examUid =>
      $composableBuilder(column: $table.examUid, builder: (column) => column);

  GeneratedColumn<String> get textJp =>
      $composableBuilder(column: $table.textJp, builder: (column) => column);

  GeneratedColumn<String> get textVi =>
      $composableBuilder(column: $table.textVi, builder: (column) => column);
}

class $$PassagesTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $PassagesTable,
          PassageRow,
          $$PassagesTableFilterComposer,
          $$PassagesTableOrderingComposer,
          $$PassagesTableAnnotationComposer,
          $$PassagesTableCreateCompanionBuilder,
          $$PassagesTableUpdateCompanionBuilder,
          (
            PassageRow,
            BaseReferences<_$ContentDatabase, $PassagesTable, PassageRow>,
          ),
          PassageRow,
          PrefetchHooks Function()
        > {
  $$PassagesTableTableManager(_$ContentDatabase db, $PassagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PassagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PassagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PassagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String?> examUid = const Value.absent(),
                Value<String> textJp = const Value.absent(),
                Value<String?> textVi = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PassagesCompanion(
                uid: uid,
                packId: packId,
                examUid: examUid,
                textJp: textJp,
                textVi: textVi,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                Value<String?> examUid = const Value.absent(),
                required String textJp,
                Value<String?> textVi = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PassagesCompanion.insert(
                uid: uid,
                packId: packId,
                examUid: examUid,
                textJp: textJp,
                textVi: textVi,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PassagesTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $PassagesTable,
      PassageRow,
      $$PassagesTableFilterComposer,
      $$PassagesTableOrderingComposer,
      $$PassagesTableAnnotationComposer,
      $$PassagesTableCreateCompanionBuilder,
      $$PassagesTableUpdateCompanionBuilder,
      (
        PassageRow,
        BaseReferences<_$ContentDatabase, $PassagesTable, PassageRow>,
      ),
      PassageRow,
      PrefetchHooks Function()
    >;
typedef $$QuestionsTableCreateCompanionBuilder =
    QuestionsCompanion Function({
      required String uid,
      required String packId,
      Value<String?> examUid,
      Value<String?> sectionId,
      required int mondaiIndex,
      required int orderIndex,
      required String questionType,
      Value<String?> scoreGroup,
      Value<int> points,
      required String payloadJson,
      required String explanationVi,
      Value<String> linkedUidsJson,
      Value<int> rowid,
    });
typedef $$QuestionsTableUpdateCompanionBuilder =
    QuestionsCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String?> examUid,
      Value<String?> sectionId,
      Value<int> mondaiIndex,
      Value<int> orderIndex,
      Value<String> questionType,
      Value<String?> scoreGroup,
      Value<int> points,
      Value<String> payloadJson,
      Value<String> explanationVi,
      Value<String> linkedUidsJson,
      Value<int> rowid,
    });

class $$QuestionsTableFilterComposer
    extends Composer<_$ContentDatabase, $QuestionsTable> {
  $$QuestionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get examUid => $composableBuilder(
    column: $table.examUid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sectionId => $composableBuilder(
    column: $table.sectionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get mondaiIndex => $composableBuilder(
    column: $table.mondaiIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scoreGroup => $composableBuilder(
    column: $table.scoreGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get explanationVi => $composableBuilder(
    column: $table.explanationVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get linkedUidsJson => $composableBuilder(
    column: $table.linkedUidsJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$QuestionsTableOrderingComposer
    extends Composer<_$ContentDatabase, $QuestionsTable> {
  $$QuestionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get examUid => $composableBuilder(
    column: $table.examUid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sectionId => $composableBuilder(
    column: $table.sectionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get mondaiIndex => $composableBuilder(
    column: $table.mondaiIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scoreGroup => $composableBuilder(
    column: $table.scoreGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get explanationVi => $composableBuilder(
    column: $table.explanationVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get linkedUidsJson => $composableBuilder(
    column: $table.linkedUidsJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$QuestionsTableAnnotationComposer
    extends Composer<_$ContentDatabase, $QuestionsTable> {
  $$QuestionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get examUid =>
      $composableBuilder(column: $table.examUid, builder: (column) => column);

  GeneratedColumn<String> get sectionId =>
      $composableBuilder(column: $table.sectionId, builder: (column) => column);

  GeneratedColumn<int> get mondaiIndex => $composableBuilder(
    column: $table.mondaiIndex,
    builder: (column) => column,
  );

  GeneratedColumn<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get questionType => $composableBuilder(
    column: $table.questionType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scoreGroup => $composableBuilder(
    column: $table.scoreGroup,
    builder: (column) => column,
  );

  GeneratedColumn<int> get points =>
      $composableBuilder(column: $table.points, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get explanationVi => $composableBuilder(
    column: $table.explanationVi,
    builder: (column) => column,
  );

  GeneratedColumn<String> get linkedUidsJson => $composableBuilder(
    column: $table.linkedUidsJson,
    builder: (column) => column,
  );
}

class $$QuestionsTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $QuestionsTable,
          QuestionRow,
          $$QuestionsTableFilterComposer,
          $$QuestionsTableOrderingComposer,
          $$QuestionsTableAnnotationComposer,
          $$QuestionsTableCreateCompanionBuilder,
          $$QuestionsTableUpdateCompanionBuilder,
          (
            QuestionRow,
            BaseReferences<_$ContentDatabase, $QuestionsTable, QuestionRow>,
          ),
          QuestionRow,
          PrefetchHooks Function()
        > {
  $$QuestionsTableTableManager(_$ContentDatabase db, $QuestionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuestionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuestionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuestionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String?> examUid = const Value.absent(),
                Value<String?> sectionId = const Value.absent(),
                Value<int> mondaiIndex = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                Value<String> questionType = const Value.absent(),
                Value<String?> scoreGroup = const Value.absent(),
                Value<int> points = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> explanationVi = const Value.absent(),
                Value<String> linkedUidsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => QuestionsCompanion(
                uid: uid,
                packId: packId,
                examUid: examUid,
                sectionId: sectionId,
                mondaiIndex: mondaiIndex,
                orderIndex: orderIndex,
                questionType: questionType,
                scoreGroup: scoreGroup,
                points: points,
                payloadJson: payloadJson,
                explanationVi: explanationVi,
                linkedUidsJson: linkedUidsJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                Value<String?> examUid = const Value.absent(),
                Value<String?> sectionId = const Value.absent(),
                required int mondaiIndex,
                required int orderIndex,
                required String questionType,
                Value<String?> scoreGroup = const Value.absent(),
                Value<int> points = const Value.absent(),
                required String payloadJson,
                required String explanationVi,
                Value<String> linkedUidsJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => QuestionsCompanion.insert(
                uid: uid,
                packId: packId,
                examUid: examUid,
                sectionId: sectionId,
                mondaiIndex: mondaiIndex,
                orderIndex: orderIndex,
                questionType: questionType,
                scoreGroup: scoreGroup,
                points: points,
                payloadJson: payloadJson,
                explanationVi: explanationVi,
                linkedUidsJson: linkedUidsJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$QuestionsTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $QuestionsTable,
      QuestionRow,
      $$QuestionsTableFilterComposer,
      $$QuestionsTableOrderingComposer,
      $$QuestionsTableAnnotationComposer,
      $$QuestionsTableCreateCompanionBuilder,
      $$QuestionsTableUpdateCompanionBuilder,
      (
        QuestionRow,
        BaseReferences<_$ContentDatabase, $QuestionsTable, QuestionRow>,
      ),
      QuestionRow,
      PrefetchHooks Function()
    >;
typedef $$DictEntriesTableCreateCompanionBuilder =
    DictEntriesCompanion Function({
      required String uid,
      required String packId,
      required String word,
      required String reading,
      required String meaningVi,
      Value<String?> pos,
      Value<int> rowid,
    });
typedef $$DictEntriesTableUpdateCompanionBuilder =
    DictEntriesCompanion Function({
      Value<String> uid,
      Value<String> packId,
      Value<String> word,
      Value<String> reading,
      Value<String> meaningVi,
      Value<String?> pos,
      Value<int> rowid,
    });

class $$DictEntriesTableFilterComposer
    extends Composer<_$ContentDatabase, $DictEntriesTable> {
  $$DictEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pos => $composableBuilder(
    column: $table.pos,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DictEntriesTableOrderingComposer
    extends Composer<_$ContentDatabase, $DictEntriesTable> {
  $$DictEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get packId => $composableBuilder(
    column: $table.packId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get meaningVi => $composableBuilder(
    column: $table.meaningVi,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pos => $composableBuilder(
    column: $table.pos,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DictEntriesTableAnnotationComposer
    extends Composer<_$ContentDatabase, $DictEntriesTable> {
  $$DictEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get packId =>
      $composableBuilder(column: $table.packId, builder: (column) => column);

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get reading =>
      $composableBuilder(column: $table.reading, builder: (column) => column);

  GeneratedColumn<String> get meaningVi =>
      $composableBuilder(column: $table.meaningVi, builder: (column) => column);

  GeneratedColumn<String> get pos =>
      $composableBuilder(column: $table.pos, builder: (column) => column);
}

class $$DictEntriesTableTableManager
    extends
        RootTableManager<
          _$ContentDatabase,
          $DictEntriesTable,
          DictEntryRow,
          $$DictEntriesTableFilterComposer,
          $$DictEntriesTableOrderingComposer,
          $$DictEntriesTableAnnotationComposer,
          $$DictEntriesTableCreateCompanionBuilder,
          $$DictEntriesTableUpdateCompanionBuilder,
          (
            DictEntryRow,
            BaseReferences<_$ContentDatabase, $DictEntriesTable, DictEntryRow>,
          ),
          DictEntryRow,
          PrefetchHooks Function()
        > {
  $$DictEntriesTableTableManager(_$ContentDatabase db, $DictEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DictEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DictEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DictEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> uid = const Value.absent(),
                Value<String> packId = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> reading = const Value.absent(),
                Value<String> meaningVi = const Value.absent(),
                Value<String?> pos = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DictEntriesCompanion(
                uid: uid,
                packId: packId,
                word: word,
                reading: reading,
                meaningVi: meaningVi,
                pos: pos,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String uid,
                required String packId,
                required String word,
                required String reading,
                required String meaningVi,
                Value<String?> pos = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DictEntriesCompanion.insert(
                uid: uid,
                packId: packId,
                word: word,
                reading: reading,
                meaningVi: meaningVi,
                pos: pos,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DictEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$ContentDatabase,
      $DictEntriesTable,
      DictEntryRow,
      $$DictEntriesTableFilterComposer,
      $$DictEntriesTableOrderingComposer,
      $$DictEntriesTableAnnotationComposer,
      $$DictEntriesTableCreateCompanionBuilder,
      $$DictEntriesTableUpdateCompanionBuilder,
      (
        DictEntryRow,
        BaseReferences<_$ContentDatabase, $DictEntriesTable, DictEntryRow>,
      ),
      DictEntryRow,
      PrefetchHooks Function()
    >;

class $ContentDatabaseManager {
  final _$ContentDatabase _db;
  $ContentDatabaseManager(this._db);
  $$PacksTableTableManager get packs =>
      $$PacksTableTableManager(_db, _db.packs);
  $$LessonsTableTableManager get lessons =>
      $$LessonsTableTableManager(_db, _db.lessons);
  $$VocabsTableTableManager get vocabs =>
      $$VocabsTableTableManager(_db, _db.vocabs);
  $$KanjisTableTableManager get kanjis =>
      $$KanjisTableTableManager(_db, _db.kanjis);
  $$GrammarsTableTableManager get grammars =>
      $$GrammarsTableTableManager(_db, _db.grammars);
  $$ExamsTableTableManager get exams =>
      $$ExamsTableTableManager(_db, _db.exams);
  $$PassagesTableTableManager get passages =>
      $$PassagesTableTableManager(_db, _db.passages);
  $$QuestionsTableTableManager get questions =>
      $$QuestionsTableTableManager(_db, _db.questions);
  $$DictEntriesTableTableManager get dictEntries =>
      $$DictEntriesTableTableManager(_db, _db.dictEntries);
}
