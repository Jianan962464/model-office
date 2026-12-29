import 'package:shared_preferences/shared_preferences.dart';

/// Stored JSON could not be parsed. The raw bytes are preserved under
/// `<key>.corrupt_backup` and every write is refused, so a parse
/// failure can never turn into "empty list written back over history".
class CorruptStorageException implements Exception {
  CorruptStorageException(this.storageKey, this.cause);
  final String storageKey;
  final Object cause;
  @override
  String toString() => '本地数据损坏（$storageKey），原始数据已保留备份，未覆盖。请导出备份或联系修复后再操作。';
}

/// Encoded payload grew past the safe SharedPreferences budget.
class StorageTooLargeException implements Exception {
  StorageTooLargeException(this.storageKey, this.bytes);
  final String storageKey;
  final int bytes;
  @override
  String toString() =>
      '本地数据过大（${(bytes / 1024 / 1024).toStringAsFixed(1)} MB），已停止写入以防损坏。请先导出备份并清理旧记录。';
}

/// Soft ceiling for one SharedPreferences value. SharedPreferences is
/// a whole-file rewrite store; multi-MB values make every append
/// rewrite everything and raise corruption risk. Full migration to a
/// file/SQLite store is the long-term fix; until then writes past
/// this size fail loudly instead of silently degrading.
const storageSoftLimitBytes = 8 * 1024 * 1024;

/// Parse [raw] with [parse]; on any failure, preserve the raw string
/// under a backup key (first corrupt copy wins) and throw
/// [CorruptStorageException] so callers cannot proceed to overwrite.
Future<T> decodeGuarded<T>(
  SharedPreferences prefs,
  String storageKey,
  String raw,
  T Function(String raw) parse,
) async {
  try {
    return parse(raw);
  } catch (error) {
    final backupKey = '$storageKey.corrupt_backup';
    if (prefs.getString(backupKey) == null) {
      await prefs.setString(backupKey, raw);
    }
    throw CorruptStorageException(storageKey, error);
  }
}

/// Write [encoded] refusing payloads past the soft limit.
Future<void> persistGuarded(
    SharedPreferences prefs, String storageKey, String encoded) async {
  final bytes = encoded.length * 2; // UTF-16 upper bound estimate.
  if (bytes > storageSoftLimitBytes) {
    throw StorageTooLargeException(storageKey, bytes);
  }
  await prefs.setString(storageKey, encoded);
}
