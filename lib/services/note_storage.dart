import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/note.dart';

/// Notların yerel depolama servisi.
/// Android & Masaüstü: Doğrudan JSON dosyasına yazar (Video/Ses boyut kısıtlamalarını ve SharedPreferences 1MB Binder limitini aşar).
/// Web: SharedPreferences fallback kullanılır.
class NoteStorage {
  static const String _storageKey = 'saved_photo_notes';
  static File? _cachedFile;
  static List<Note> _memoryCache = []; // Bellek koruma önbelleği
  static Future<void> _writeQueue = Future<void>.value();

  static Future<T> _synchronized<T>(Future<T> Function() action) {
    final completer = _writeQueue.then((_) => action());
    _writeQueue = completer.then<void>((_) {}, onError: (_) {});
    return completer;
  }

  /// Cihazdaki yerel veritabanı dosyasını döndürür (Web harici)
  static Future<File?> _getDatabaseFile() async {
    if (kIsWeb) return null;
    try {
      if (_cachedFile != null) return _cachedFile;
      final dir = await getApplicationDocumentsDirectory();
      _cachedFile = File('${dir.path}/fotonotlar_database.json');
      return _cachedFile;
    } catch (e) {
      debugPrint('NoteStorage _getDatabaseFile hatası: $e');
      return null;
    }
  }

  /// Tüm notları diskten yükler (Her bir not tek tek korunarak parse edilir)
  static Future<List<Note>> loadNotes() async {
    final List<Note> loaded = [];

    // 1. Öncelik: Doğrudan JSON dosyasından oku (Mobil & Masaüstü)
    if (!kIsWeb) {
      try {
        final file = await _getDatabaseFile();
        if (file != null && await file.exists()) {
          final jsonString = await file.readAsString();
          if (jsonString.trim().isNotEmpty) {
            final List<dynamic> decodedList = jsonDecode(jsonString);
            for (final item in decodedList) {
              try {
                if (item is Map<String, dynamic>) {
                  loaded.add(Note.fromMap(item));
                }
              } catch (e) {
                debugPrint('⚠️ Tekil not parse hatası (atlandı): $e');
              }
            }
            if (loaded.isNotEmpty) {
              _memoryCache = List.from(loaded);
              return List.from(loaded);
            }
          }
        }
      } catch (e, stack) {
        debugPrint('❌ Dosyadan okuma hatası: $e\n$stack');
      }
    }

    // 2. Yedek/Geçiş: SharedPreferences'a bak (Eski verileri otomatik taşıma)
    try {
      final prefs = await SharedPreferences.getInstance();
      final notesJsonString = prefs.getString(_storageKey);
      if (notesJsonString != null && notesJsonString.trim().isNotEmpty) {
        final List<dynamic> decodedList = jsonDecode(notesJsonString);
        for (final item in decodedList) {
          try {
            if (item is Map<String, dynamic>) {
              loaded.add(Note.fromMap(item));
            }
          } catch (e) {
            debugPrint('⚠️ SP tekil not parse hatası: $e');
          }
        }

        // Mobilde/Masaüstündeysek SharedPreferences'taki veriyi JSON dosyasına taşı
        if (!kIsWeb && loaded.isNotEmpty) {
          final file = await _getDatabaseFile();
          if (file != null) {
            await file.writeAsString(notesJsonString, flush: true);
            debugPrint(
              '✅ Eski SharedPreferences notları fotonotlar_database.json dosyasına başarıyla taşındı.',
            );
          }
        }
      }
    } catch (e, stack) {
      debugPrint('❌ SharedPreferences okuma hatası: $e\n$stack');
    }

    // 3. Eğer diskten başarıyla notlar yüklendiyse önbelleği güncelle ve döndür
    if (loaded.isNotEmpty) {
      _memoryCache = List.from(loaded);
      return List.from(loaded);
    }

    // 4. Güvenlik koruması: Disk boş veya bozulmuşsa ama bellekte notlar varsa, belleği koru!
    if (_memoryCache.isNotEmpty) {
      debugPrint(
        'ℹ️ Disk boş/hatalı döndü; bellekteki ${_memoryCache.length} not korundu.',
      );
      return List.from(_memoryCache);
    }

    return [];
  }

  /// Tüm notları diske yazar (ardışık yazma çakışmalarını önlemek için sıraya alınır)
  static Future<bool> saveNotes(List<Note> notes) {
    return _synchronized(() => _saveNotesInternal(notes));
  }

  /// Belirli bir notu atomik olarak günceller ve diske yazar
  static Future<bool> updateNoteById(
    String noteId,
    void Function(Note note) updater,
  ) {
    return _synchronized(() async {
      final notes = await loadNotes();
      final idx = notes.indexWhere((n) => n.id == noteId);
      if (idx == -1) return false;
      updater(notes[idx]);
      return _saveNotesInternal(notes);
    });
  }

  static Future<bool> _saveNotesInternal(List<Note> notes) async {
    // Güvenlik kilidi: Dolu bir veritabanının üzerine kazara boş liste yazılmasını engelle!
    if (notes.isEmpty && _memoryCache.isNotEmpty) {
      debugPrint(
        '⚠️ UYARI: ${_memoryCache.length} kayıtlı notun üzerine boş liste yazılmaya çalışıldı, engellendi.',
      );
      return false;
    }

    // Bellek önbelleğini hemen güncelle (Böylece UI asla boşalmaz)
    _memoryCache = List.from(notes);

    try {
      final mappedList = notes.map((note) => note.toMap()).toList();
      final jsonString = jsonEncode(mappedList);

      // 1. Mobil & Masaüstü: Doğrudan dosyaya yaz (Sınırsız boyut, 1MB Binder limiti yok!)
      if (!kIsWeb) {
        final file = await _getDatabaseFile();
        if (file != null) {
          await file.writeAsString(jsonString, flush: true);
          return true;
        }
      }

      // 2. Web ortamı: SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(_storageKey, jsonString);
      if (!ok) {
        debugPrint(
          '⚠️ SharedPreferences.setString false döndü (Tarayıcı depolama kotası dolmuş olabilir).',
        );
      }
      return ok;
    } catch (e, stack) {
      debugPrint('❌ NoteStorage.saveNotes hatası: $e\n$stack');
      return false;
    }
  }
}
