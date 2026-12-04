import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

class ProfileImageRepository {
  const ProfileImageRepository({this.storage});

  final FirebaseStorage? storage;

  bool get cloudConfigured => storage != null;

  String storagePathForOwner(String ownerId) =>
      'users/$ownerId/profile/avatar.jpg';

  Future<String?> uploadProfileImage({
    required String ownerId,
    required String localPath,
  }) async {
    final storageInstance = storage;
    if (storageInstance == null) return null;

    final image = File(localPath);
    final reference = storageInstance.ref().child(storagePathForOwner(ownerId));
    final upload = await reference.putFile(
      image,
      SettableMetadata(contentType: 'image/jpeg'),
    );
    return upload.ref.getDownloadURL();
  }

  Future<String?> getProfileImageUrl(
    String ownerId, {
    String? storagePath,
  }) async {
    final storageInstance = storage;
    if (storageInstance == null) return null;
    final expectedPath = storagePathForOwner(ownerId);
    if (storagePath != null && storagePath != expectedPath) {
      throw const FormatException(
        'La ruta de la foto no corresponde al perfil de esta cuenta.',
      );
    }

    try {
      return await storageInstance.ref().child(expectedPath).getDownloadURL();
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found') return null;
      rethrow;
    }
  }
}
