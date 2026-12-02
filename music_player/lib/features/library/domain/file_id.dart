/// Id cho file chọn tay. Bản ghi mới có tiền tố `file:` để không đụng id MediaStore
/// (số nguyên); bản ghi cũ dùng hash trần nên phải xét cả hai khi kiểm tra trùng.
String manualFileId(String path) => 'file:${path.hashCode.abs()}';

String legacyManualFileId(String path) => path.hashCode.abs().toString();

bool manualFileExists(String path, bool Function(String id) hasId) =>
    hasId(manualFileId(path)) || hasId(legacyManualFileId(path));
