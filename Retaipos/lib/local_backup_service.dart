import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class LocalBackupService {
  LocalBackupService._();

  static const _format = 'retail-pos-local-backup';
  static const _schemaVersion = 1;
  static const _pendingFileName = 'retail_pos_restore_pending.bin';
  static const _maxCompressedBytes = 20 * 1024 * 1024;
  static const _maxExpandedBytes = 80 * 1024 * 1024;
  static const _maxSingleFileBytes = 20 * 1024 * 1024;

  static String? startupRestoreMessage;

  static Future<Uint8List> createBackupBytes() async {
    final directory = await getApplicationDocumentsDirectory();
    final files = <String, Object?>{};
    var totalBytes = 0;

    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (!_isRestorableFileName(name)) continue;
      final bytes = await entity.readAsBytes();
      if (bytes.length > _maxSingleFileBytes) {
        throw StateError('Local file exceeds the backup size limit: $name');
      }
      totalBytes += bytes.length;
      if (totalBytes > _maxExpandedBytes) {
        throw StateError('Local data exceeds the backup size limit.');
      }
      files[name] = {
        'length': bytes.length,
        'base64': base64Encode(bytes),
      };
    }

    if (files.isEmpty) {
      throw StateError('There are no local POS files to back up yet.');
    }

    final envelope = <String, Object?>{
      'format': _format,
      'schemaVersion': _schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'files': files,
    };
    final compressed = gzip.encode(utf8.encode(jsonEncode(envelope)));
    if (compressed.length > _maxCompressedBytes) {
      throw StateError('The backup file exceeds the supported size limit.');
    }
    return Uint8List.fromList(compressed);
  }

  static Future<void> stageRestore(Uint8List compressedBackup) async {
    _decode(compressedBackup);
    final directory = await getApplicationDocumentsDirectory();
    final pending = File('${directory.path}/$_pendingFileName');
    final temporary = File('${pending.path}.tmp');
    await temporary.writeAsBytes(compressedBackup, flush: true);
    if (await pending.exists()) await pending.delete();
    await temporary.rename(pending.path);
  }

  /// Applies a previously validated backup before AppState starts loading files.
  static Future<bool> applyPendingRestore() async {
    final directory = await getApplicationDocumentsDirectory();
    final pending = File('${directory.path}/$_pendingFileName');
    if (!await pending.exists()) return true;

    final changedNames = <String>[];
    final oldContents = <String, Uint8List?>{};
    try {
      final compressed = await pending.readAsBytes();
      final files = _decode(compressed);
      try {
        final rollback = await createBackupBytes();
        final rollbackName =
            'retail_pos_pre_restore_${DateTime.now().millisecondsSinceEpoch}.rpbackup';
        await File('${directory.path}/$rollbackName').writeAsBytes(
          rollback,
          flush: true,
        );
      } on StateError {
        // A fresh install may have no existing files to back up before restore.
      }

      for (final entry in files.entries) {
        final name = entry.key;
        final target = File('${directory.path}/$name');
        oldContents[name] = await target.exists() ? await target.readAsBytes() : null;
      }

      for (final entry in files.entries) {
        final name = entry.key;
        final target = File('${directory.path}/$name');
        final temporary = File('${target.path}.restore.tmp');
        changedNames.add(name);
        await temporary.writeAsBytes(entry.value, flush: true);
        if (await target.exists()) await target.delete();
        await temporary.rename(target.path);
      }

      await pending.delete();
      startupRestoreMessage = 'Local POS backup restored.';
      return true;
    } catch (_) {
      for (final name in changedNames.reversed) {
        try {
          final target = File('${directory.path}/$name');
          final previous = oldContents[name];
          if (previous == null) {
            if (await target.exists()) await target.delete();
          } else {
            final temporary = File('${target.path}.rollback.tmp');
            await temporary.writeAsBytes(previous, flush: true);
            if (await target.exists()) await target.delete();
            await temporary.rename(target.path);
          }
        } catch (_) {
          // Keep trying to restore the remaining files.
        }
      }
      startupRestoreMessage =
          'Local restore did not finish. Existing app data was retained where possible.';
      return false;
    }
  }

  static Map<String, Uint8List> _decode(Uint8List compressed) {
    if (compressed.isEmpty || compressed.length > _maxCompressedBytes) {
      throw const FormatException('Unsupported backup file size.');
    }

    final sink = _BoundedBytesSink(_maxExpandedBytes);
    final decoder = gzip.decoder.startChunkedConversion(sink);
    decoder.add(compressed);
    decoder.close();
    final jsonText = utf8.decode(sink.takeBytes());
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map ||
        decoded['format'] != _format ||
        decoded['schemaVersion'] != _schemaVersion ||
        decoded['files'] is! Map) {
      throw const FormatException('Not a supported Retail POS backup.');
    }

    final result = <String, Uint8List>{};
    var totalBytes = 0;
    final rawFiles = decoded['files'] as Map;
    for (final rawEntry in rawFiles.entries) {
      final name = rawEntry.key?.toString() ?? '';
      if (!_isRestorableFileName(name) || rawEntry.value is! Map) {
        throw const FormatException('Backup contains an unsupported filename.');
      }
      final rawFile = Map<String, dynamic>.from(rawEntry.value as Map);
      final encoded = rawFile['base64'];
      final expectedLength = rawFile['length'];
      if (encoded is! String || expectedLength is! int || expectedLength < 0) {
        throw const FormatException('Backup file metadata is invalid.');
      }
      final bytes = base64Decode(encoded);
      if (bytes.length != expectedLength || bytes.length > _maxSingleFileBytes) {
        throw const FormatException('Backup file size does not match.');
      }
      totalBytes += bytes.length;
      if (totalBytes > _maxExpandedBytes) {
        throw const FormatException('Backup exceeds the supported size limit.');
      }
      result[name] = bytes;
    }
    if (result.isEmpty) {
      throw const FormatException('Backup contains no POS data files.');
    }
    return result;
  }

  static bool _isRestorableFileName(String name) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$').hasMatch(name)) {
      return false;
    }
    if (name.endsWith('.tmp') || name.endsWith('.restore.tmp')) return false;
    return name.endsWith('.json') || name.endsWith('.jsonl');
  }
}

class _BoundedBytesSink implements Sink<List<int>> {
  _BoundedBytesSink(this.maxBytes);

  final int maxBytes;
  final BytesBuilder _builder = BytesBuilder(copy: false);
  int _length = 0;

  @override
  void add(List<int> chunk) {
    _length += chunk.length;
    if (_length > maxBytes) {
      throw const FormatException('Expanded backup exceeds the size limit.');
    }
    _builder.add(chunk);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _builder.takeBytes();
}
