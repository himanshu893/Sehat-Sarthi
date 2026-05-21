import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Singleton service for Supabase initialization and storage operations.
class SupabaseService {
  static final SupabaseService _instance = SupabaseService._();
  factory SupabaseService() => _instance;
  SupabaseService._();

  static const String _supabaseUrl = 'https://zaqtovepyvjpvxcsjyby.supabase.co';
  static const String _supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InphcXRvdmVweXZqcHZ4Y3NqeWJ5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzA1MzcwMDYsImV4cCI6MjA4NjExMzAwNn0.MSyVsCidjhCKLhUidbZr2sRP32SKYNsPbvq-K33oxq8';

  static const String _bucketName = 'health-locker';

  SupabaseClient get _client => Supabase.instance.client;

  /// Initialize Supabase. Call once in main().
  static Future<void> initialize() async {
    await Supabase.initialize(
      url: _supabaseUrl,
      anonKey: _supabaseAnonKey,
    );
  }

  /// Upload AES-encrypted bytes to the health-locker bucket.
  /// [fileName] — the name to store in the bucket (e.g. "doc_1708123456.enc")
  /// Returns the storage path on success.
  Future<String> uploadEncryptedFile(String fileName, Uint8List encryptedBytes) async {
    final storagePath = 'encrypted/$fileName';
    await _client.storage.from(_bucketName).uploadBinary(
      storagePath,
      encryptedBytes,
      fileOptions: const FileOptions(
        contentType: 'application/octet-stream',
        upsert: true,
      ),
    );
    return storagePath;
  }

  /// Download encrypted bytes from the bucket.
  Future<Uint8List> downloadEncryptedFile(String storagePath) async {
    final bytes = await _client.storage.from(_bucketName).download(storagePath);
    return bytes;
  }

  /// Delete a file from the bucket.
  Future<void> deleteFile(String storagePath) async {
    await _client.storage.from(_bucketName).remove([storagePath]);
  }
}
