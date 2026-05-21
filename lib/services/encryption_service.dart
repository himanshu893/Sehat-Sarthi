import 'dart:typed_data';
import 'dart:io';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:crypto/crypto.dart';
import 'dart:convert';

/// AES-256-CBC encryption service for health documents.
/// Uses a SHA-256 derived key from a passphrase.
/// The IV (16 bytes) is prepended to the encrypted output.
class EncryptionService {
  static final EncryptionService _instance = EncryptionService._();
  factory EncryptionService() => _instance;
  EncryptionService._();

  // Passphrase used to derive the AES-256 key via SHA-256
  static const String _passphrase = 'DeepBlue_HealthLocker_AES256_SecureKey_2026';

  /// Derive a 256-bit key from the passphrase using SHA-256
  enc.Key _deriveKey() {
    final keyBytes = sha256.convert(utf8.encode(_passphrase)).bytes;
    return enc.Key(Uint8List.fromList(keyBytes));
  }

  /// Encrypt file bytes. Returns IV (16 bytes) + encrypted data.
  Future<Uint8List> encryptBytes(Uint8List plainBytes) async {
    final key = _deriveKey();
    final iv = enc.IV.fromSecureRandom(16); // random IV each time
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));

    final encrypted = encrypter.encryptBytes(plainBytes, iv: iv);

    // Prepend IV to encrypted data so we can retrieve it on decryption
    final result = Uint8List(16 + encrypted.bytes.length);
    result.setRange(0, 16, iv.bytes);
    result.setRange(16, result.length, encrypted.bytes);
    return result;
  }

  /// Decrypt bytes that were encrypted with [encryptBytes].
  /// Expects first 16 bytes = IV, remainder = ciphertext.
  Future<Uint8List> decryptBytes(Uint8List encryptedData) async {
    final key = _deriveKey();
    final iv = enc.IV(Uint8List.fromList(encryptedData.sublist(0, 16)));
    final cipherBytes = encryptedData.sublist(16);

    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final decrypted = encrypter.decryptBytes(enc.Encrypted(Uint8List.fromList(cipherBytes)), iv: iv);

    return Uint8List.fromList(decrypted);
  }

  /// Convenience: encrypt a File, return encrypted bytes.
  Future<Uint8List> encryptFile(File file) async {
    final bytes = await file.readAsBytes();
    return encryptBytes(bytes);
  }
}
