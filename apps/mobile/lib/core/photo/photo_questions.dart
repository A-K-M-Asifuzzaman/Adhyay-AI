import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/auth.dart';

/// Why a photo could not be taken. Each has its own message.
enum PhotoProblem {
  /// Camera access refused. iOS does not ask twice, so this also covers "denied for good".
  denied,

  /// No camera (e.g. a simulator) or it is in use.
  unavailable,

  /// Larger than [PhotoStore.maxBytes] even after downscaling.
  tooLarge,

  /// Could not be read or saved.
  failed,
}

class PhotoException implements Exception {
  const PhotoException(this.problem);

  final PhotoProblem problem;
}

/// Where a photo comes from. The real one is the platform camera / library through
/// image_picker; tests substitute their own.
abstract interface class PhotoSource {
  /// A captured or chosen image file, or null when the learner cancelled.
  Future<File?> take({required bool camera});

  /// A photo the OS kept after it ended the app while the camera was open (Android).
  Future<File?> recover();
}

class ImagePickerSource implements PhotoSource {
  final _picker = ImagePicker();

  @override
  Future<File?> take({required bool camera}) async {
    try {
      // Downscaled and re-encoded by the platform: bounds memory and size, and applies
      // the EXIF orientation to the pixels.
      final picked = await _picker.pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      return picked == null ? null : File(picked.path);
    } on PlatformException catch (e) {
      throw PhotoException(switch (e.code) {
        'camera_access_denied' || 'photo_access_denied' => PhotoProblem.denied,
        'no_available_camera' => PhotoProblem.unavailable,
        _ => PhotoProblem.failed,
      });
    }
  }

  @override
  Future<File?> recover() async {
    if (!Platform.isAndroid) return null;
    final lost = await _picker.retrieveLostData();
    final file = lost.file;
    return lost.isEmpty || file == null ? null : File(file.path);
  }
}

final photoSourceProvider = Provider<PhotoSource>((ref) => ImagePickerSource());

/// A saved photo question. Never uploaded: Adhyay cannot read images yet.
@immutable
class PhotoQuestion {
  const PhotoQuestion(this.id, this.image, this.note, this.savedAt);

  final String id;
  final File image;
  final String note;
  final DateTime savedAt;
}

/// One learner's saved photo questions, in persistent app storage:
/// `root/ID.jpg` and `root/ID.json` (note, time). The JSON is written last, so a
/// half-saved photo is never listed. Nothing here leaves the device.
class PhotoStore {
  PhotoStore(this.root);

  final Directory root;
  static const maxBytes = 8 * 1024 * 1024;
  static final _id = RegExp(r'^photo-[a-f0-9]{32}$');
  static final _random = Random.secure();

  Future<List<PhotoQuestion>> list() async {
    if (!await root.exists()) return const [];
    final out = <PhotoQuestion>[];
    await for (final entity in root.list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is! File || !name.endsWith('.json')) continue;
      final id = name.substring(0, name.length - 5);
      final image = File('${root.path}/$id.jpg');
      try {
        final json = jsonDecode(await entity.readAsString()) as Map;
        if (!_id.hasMatch(id) || !await image.exists()) continue;
        out.add(
          PhotoQuestion(
            id,
            image,
            json['note'] as String? ?? '',
            DateTime.parse(json['saved_at']! as String),
          ),
        );
      } on Object {
        continue; // unreadable record: not listed
      }
    }
    return out..sort((a, z) => z.savedAt.compareTo(a.savedAt));
  }

  /// Copies [picked] into the store with [note]. The caller deletes [picked].
  Future<PhotoQuestion> save(File picked, String note) async {
    final int size;
    try {
      size = await picked.length();
    } on FileSystemException {
      throw const PhotoException(PhotoProblem.failed);
    }
    if (size > maxBytes) throw const PhotoException(PhotoProblem.tooLarge);
    final id =
        'photo-${List.generate(32, (_) => _random.nextInt(16).toRadixString(16)).join()}';
    final at = DateTime.now().toUtc();
    final image = File('${root.path}/$id.jpg');
    try {
      await root.create(recursive: true);
      await picked.copy(image.path);
      final part = File('${root.path}/$id.json.part');
      await part.writeAsString(
        jsonEncode({'note': note, 'saved_at': at.toIso8601String()}),
        flush: true,
      );
      await part.rename('${root.path}/$id.json');
    } on FileSystemException {
      await _delete(image);
      throw const PhotoException(PhotoProblem.failed);
    }
    return PhotoQuestion(id, image, note, at);
  }

  Future<void> remove(String id) async {
    if (!_id.hasMatch(id)) return;
    await _delete(File('${root.path}/$id.json'));
    await _delete(File('${root.path}/$id.jpg'));
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone.
    }
  }
}

/// Persistent storage for photo questions, set in `main`. Null: the feature is hidden.
final photoStorageProvider = Provider<Directory?>((ref) => null);

/// The signed-in learner's photos. Separate folder per learner; another account's folder
/// (left by an interrupted sign-out) is deleted, never shown.
final photoStoreProvider = Provider<PhotoStore?>((ref) {
  final base = ref.watch(photoStorageProvider);
  final owner = ref.watch(sessionOwnerProvider);
  if (base == null || owner == null) return null;
  final name = crypto.sha256
      .convert(utf8.encode(owner))
      .toString()
      .substring(0, 32);
  final parent = Directory('${base.path}/photos');
  unawaited(
    () async {
      if (!await parent.exists()) return;
      await for (final dir in parent.list()) {
        if (dir is Directory && dir.path.split('/').last != name) {
          await dir.delete(recursive: true);
        }
      }
    }().catchError((Object _) {}),
  );
  return PhotoStore(Directory('${parent.path}/$name'));
});

final photoQuestionsProvider = FutureProvider<List<PhotoQuestion>>(
  (ref) async => await ref.watch(photoStoreProvider)?.list() ?? const [],
);

/// Deletes the learner's photos; part of signing out.
Future<void> forgetPhotos(PhotoStore? store) async {
  if (store == null) return;
  try {
    await store.root.delete(recursive: true);
  } on FileSystemException {
    // Nothing saved.
  }
}
