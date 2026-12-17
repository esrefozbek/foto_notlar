import 'dart:convert';

// ─── AudioItem ────────────────────────────────────────────────────────────────
class AudioItem {
  final String id;
  String name;
  String filePath;
  final int durationSeconds;
  final bool isExternalFile;

  AudioItem({
    required this.id,
    required this.name,
    this.filePath = '',
    required this.durationSeconds,
    this.isExternalFile = false,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'filePath': filePath,
    'durationSeconds': durationSeconds,
    'isExternalFile': isExternalFile,
  };

  factory AudioItem.fromMap(Map<String, dynamic> map) => AudioItem(
    id: map['id'] ?? '',
    name: map['name'] ?? 'Ses Kaydı',
    filePath: map['filePath'] ?? '',
    durationSeconds: map['durationSeconds'] ?? 0,
    isExternalFile: map['isExternalFile'] ?? false,
  );

  AudioItem copyWith({
    String? id,
    String? name,
    String? filePath,
    int? durationSeconds,
    bool? isExternalFile,
  }) => AudioItem(
    id: id ?? this.id,
    name: name ?? this.name,
    filePath: filePath ?? this.filePath,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    isExternalFile: isExternalFile ?? this.isExternalFile,
  );
}

// ─── DocumentItem ─────────────────────────────────────────────────────────────
class DocumentItem {
  final String id;
  String name;
  final String extension;
  final int sizeBytes;
  String filePath;

  DocumentItem({
    required this.id,
    required this.name,
    required this.extension,
    required this.sizeBytes,
    this.filePath = '',
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'extension': extension,
    'sizeBytes': sizeBytes,
    'filePath': filePath,
  };

  factory DocumentItem.fromMap(Map<String, dynamic> map) => DocumentItem(
    id: map['id'] ?? '',
    name: map['name'] ?? 'Belge',
    extension: map['extension'] ?? 'file',
    sizeBytes: map['sizeBytes'] ?? 0,
    filePath: map['filePath'] ?? '',
  );

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  DocumentItem copyWith({
    String? id,
    String? name,
    String? extension,
    int? sizeBytes,
    String? filePath,
  }) => DocumentItem(
    id: id ?? this.id,
    name: name ?? this.name,
    extension: extension ?? this.extension,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    filePath: filePath ?? this.filePath,
  );
}

// ─── VideoItem ────────────────────────────────────────────────────────────────
class VideoItem {
  final String id;
  String name;
  final int sizeBytes;
  final int durationSeconds;
  String filePath;
  String thumbnailFilePath;

  VideoItem({
    required this.id,
    required this.name,
    this.filePath = '',
    this.thumbnailFilePath = '',
    required this.sizeBytes,
    this.durationSeconds = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'filePath': filePath,
    'thumbnailFilePath': thumbnailFilePath,
    'sizeBytes': sizeBytes,
    'durationSeconds': durationSeconds,
  };

  factory VideoItem.fromMap(Map<String, dynamic> map) => VideoItem(
    id: map['id'] ?? '',
    name: map['name'] ?? 'Video',
    filePath: map['filePath'] ?? '',
    thumbnailFilePath: map['thumbnailFilePath'] ?? '',
    sizeBytes: map['sizeBytes'] ?? 0,
    durationSeconds: map['durationSeconds'] ?? 0,
  );

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  VideoItem copyWith({
    String? id,
    String? name,
    String? filePath,
    String? thumbnailFilePath,
    int? sizeBytes,
    int? durationSeconds,
  }) => VideoItem(
    id: id ?? this.id,
    name: name ?? this.name,
    filePath: filePath ?? this.filePath,
    thumbnailFilePath: thumbnailFilePath ?? this.thumbnailFilePath,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    durationSeconds: durationSeconds ?? this.durationSeconds,
  );
}

// ─── LocationItem ─────────────────────────────────────────────────────────────
class LocationItem {
  final double latitude;
  final double longitude;

  /// GPS doğruluğu (metre). Manuel girişte null olabilir.
  final double? accuracy;

  /// Deniz seviyesinden yükseklik (metre).
  final double? altitude;

  /// Hareket yönü (derece, 0-360).
  final double? heading;

  /// Anlık hız (m/s).
  final double? speed;

  /// Konumun alındığı an.
  final DateTime? capturedAt;

  final String? placeName;
  final String? address;

  LocationItem({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.altitude,
    this.heading,
    this.speed,
    this.capturedAt,
    this.placeName,
    this.address,
  });

  Map<String, dynamic> toMap() => {
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'altitude': altitude,
    'heading': heading,
    'speed': speed,
    'capturedAt': capturedAt?.toIso8601String(),
    'placeName': placeName,
    'address': address,
  };

  factory LocationItem.fromMap(Map<String, dynamic> map) => LocationItem(
    latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
    longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
    accuracy: (map['accuracy'] as num?)?.toDouble(),
    altitude: (map['altitude'] as num?)?.toDouble(),
    heading: (map['heading'] as num?)?.toDouble(),
    speed: (map['speed'] as num?)?.toDouble(),
    capturedAt: DateTime.tryParse(map['capturedAt'] as String? ?? ''),
    placeName: map['placeName'] as String?,
    address: map['address'] as String?,
  );

  LocationItem copyWith({
    double? latitude,
    double? longitude,
    double? accuracy,
    double? altitude,
    double? heading,
    double? speed,
    DateTime? capturedAt,
    String? placeName,
    String? address,
  }) => LocationItem(
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    accuracy: accuracy ?? this.accuracy,
    altitude: altitude ?? this.altitude,
    heading: heading ?? this.heading,
    speed: speed ?? this.speed,
    capturedAt: capturedAt ?? this.capturedAt,
    placeName: placeName ?? this.placeName,
    address: address ?? this.address,
  );

  /// Konumu Google Maps uygulamasında/sitesinde açar.
  Uri get googleMapsUri => Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
  );

  String get displayName => placeName ?? address ?? '$latitude, $longitude';
}

// ─── ChangeLogEntry ───────────────────────────────────────────────────────────
class ChangeLogEntry {
  final DateTime timestamp;
  final String description;

  ChangeLogEntry({required this.timestamp, required this.description});

  Map<String, dynamic> toMap() => {
    'timestamp': timestamp.toIso8601String(),
    'description': description,
  };

  factory ChangeLogEntry.fromMap(Map<String, dynamic> map) => ChangeLogEntry(
    timestamp: DateTime.tryParse(map['timestamp'] ?? '') ?? DateTime.now(),
    description: map['description'] ?? '',
  );
}

class NoteTextBlock {
  final String id;
  String title;
  String content;
  int titleColorValue;
  int textColorValue;
  String fontFamily;
  String titleFontFamily;
  String textFontFamily;
  double titleFontSize;
  double fontSize;

  NoteTextBlock({
    required this.id,
    required this.title,
    required this.content,
    this.titleColorValue = 0xFF512DA8,
    this.textColorValue = 0xFF29252E,
    this.fontFamily = 'default',
    String? titleFontFamily,
    String? textFontFamily,
    this.titleFontSize = 18,
    this.fontSize = 16,
  }) : titleFontFamily = titleFontFamily ?? fontFamily,
       textFontFamily = textFontFamily ?? fontFamily;

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'content': content,
    'titleColorValue': titleColorValue,
    'textColorValue': textColorValue,
    'fontFamily': fontFamily,
    'titleFontFamily': titleFontFamily,
    'textFontFamily': textFontFamily,
    'titleFontSize': titleFontSize,
    'fontSize': fontSize,
  };

  factory NoteTextBlock.fromMap(Map<String, dynamic> map) => NoteTextBlock(
    id: map['id'] ?? '',
    title: map['title'] ?? '',
    content: map['content'] ?? '',
    titleColorValue: map['titleColorValue'] ?? 0xFF512DA8,
    textColorValue: map['textColorValue'] ?? 0xFF29252E,
    fontFamily: map['fontFamily'] ?? 'default',
    titleFontFamily:
        (map['titleFontFamily'] ?? map['fontFamily'] ?? 'default') as String,
    textFontFamily:
        (map['textFontFamily'] ?? map['fontFamily'] ?? 'default') as String,
    titleFontSize: (map['titleFontSize'] as num?)?.toDouble() ?? 18,
    fontSize: (map['fontSize'] as num?)?.toDouble() ?? 16,
  );

  NoteTextBlock copyWith({
    String? id,
    String? title,
    String? content,
    int? titleColorValue,
    int? textColorValue,
    String? fontFamily,
    String? titleFontFamily,
    String? textFontFamily,
    double? titleFontSize,
    double? fontSize,
  }) => NoteTextBlock(
    id: id ?? this.id,
    title: title ?? this.title,
    content: content ?? this.content,
    titleColorValue: titleColorValue ?? this.titleColorValue,
    textColorValue: textColorValue ?? this.textColorValue,
    fontFamily: fontFamily ?? this.fontFamily,
    titleFontFamily: titleFontFamily ?? this.titleFontFamily,
    textFontFamily: textFontFamily ?? this.textFontFamily,
    titleFontSize: titleFontSize ?? this.titleFontSize,
    fontSize: fontSize ?? this.fontSize,
  );
}

String combineNoteTextBlocks(Iterable<NoteTextBlock> blocks) => blocks
    .expand((block) => [block.title.trim(), block.content.trim()])
    .where((text) => text.isNotEmpty)
    .join('\n\n');

// ─── Note ─────────────────────────────────────────────────────────────────────
String aiItemAnalysisKey(String itemType, String itemId) => '$itemType:$itemId';

class AiItemReference {
  const AiItemReference({
    required this.itemType,
    required this.itemId,
    required this.itemName,
  });

  final String itemType;
  final String itemId;
  final String itemName;

  Map<String, dynamic> toMap() => {
    'itemType': itemType,
    'itemId': itemId,
    'itemName': itemName,
  };

  factory AiItemReference.fromMap(Map<String, dynamic> map) => AiItemReference(
    itemType: map['itemType'] as String? ?? 'file',
    itemId: map['itemId'] as String? ?? '',
    itemName: map['itemName'] as String? ?? 'Öğe',
  );
}

class AiAnalysisChatMessage {
  const AiAnalysisChatMessage({
    required this.role,
    required this.text,
    required this.createdAt,
  });

  final String role;
  final String text;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
    'role': role,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
  };

  factory AiAnalysisChatMessage.fromMap(Map<String, dynamic> map) =>
      AiAnalysisChatMessage(
        role: (map['role'] as String?) == 'assistant' ? 'assistant' : 'user',
        text: map['text'] as String? ?? '',
        createdAt:
            DateTime.tryParse(map['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

class AiItemAnalysis {
  const AiItemAnalysis({
    required this.itemType,
    required this.itemId,
    required this.itemName,
    required this.summary,
    required this.keywords,
    required this.engine,
    this.engineModel,
    this.previewPath,
    required this.analyzedAt,
    this.members = const [],
    this.chatMessages = const [],
  });

  final String itemType;
  final String itemId;
  final String itemName;
  final String summary;
  final List<String> keywords;
  final String engine;
  final String? engineModel;
  final String? previewPath;
  final DateTime analyzedAt;
  final List<AiItemReference> members;
  final List<AiAnalysisChatMessage> chatMessages;

  Map<String, dynamic> toMap() => {
    'itemType': itemType,
    'itemId': itemId,
    'itemName': itemName,
    'summary': summary,
    'keywords': keywords,
    'engine': engine,
    'engineModel': engineModel,
    'previewPath': previewPath,
    'analyzedAt': analyzedAt.toIso8601String(),
    'members': members.map((member) => member.toMap()).toList(),
    'chatMessages': chatMessages.map((message) => message.toMap()).toList(),
  };

  factory AiItemAnalysis.fromMap(Map<String, dynamic> map) => AiItemAnalysis(
    itemType: map['itemType'] as String? ?? 'file',
    itemId: map['itemId'] as String? ?? '',
    itemName: map['itemName'] as String? ?? 'Öğe',
    summary: map['summary'] as String? ?? '',
    keywords: List<String>.from(map['keywords'] as List? ?? const []),
    engine: map['engine'] as String? ?? 'offline',
    engineModel: map['engineModel'] as String?,
    previewPath: map['previewPath'] as String?,
    analyzedAt:
        DateTime.tryParse(map['analyzedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    members: (map['members'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (member) =>
              AiItemReference.fromMap(Map<String, dynamic>.from(member)),
        )
        .toList(),
    chatMessages: (map['chatMessages'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (message) =>
              AiAnalysisChatMessage.fromMap(Map<String, dynamic>.from(message)),
        )
        .toList(),
  );

  AiItemAnalysis copyWith({List<AiAnalysisChatMessage>? chatMessages}) =>
      AiItemAnalysis(
        itemType: itemType,
        itemId: itemId,
        itemName: itemName,
        summary: summary,
        keywords: keywords,
        engine: engine,
        engineModel: engineModel,
        previewPath: previewPath,
        analyzedAt: analyzedAt,
        members: members,
        chatMessages: chatMessages ?? this.chatMessages,
      );
}

/// Fotoğrafa bağlı not metninin biçimi.
enum PhotoNoteFormat {
  /// Düz metin: biçimlendirme yorumlanmaz.
  plain,

  /// Markdown: başlık, liste, kalın/italik/kod ve bağlantı desteklenir.
  markdown,

  /// Zengin: ilk satır başlık olur; kalın, italik, vurgu ve kod desteklenir.
  rich,
}

/// Tek bir fotoğrafın altında gösterilen metin ve biçimi.
class PhotoNote {
  const PhotoNote({
    required this.text,
    this.format = PhotoNoteFormat.plain,
    this.titleColorValue,
    this.textColorValue,
  });

  final String text;
  final PhotoNoteFormat format;

  /// Başlık ve `#` başlıklarının rengi. `null` ise temanın vurgu rengi
  /// kullanılır.
  final int? titleColorValue;

  /// Gövde metninin rengi. `null` ise notun kendi metin rengi kullanılır.
  final int? textColorValue;

  bool get isEmpty => text.trim().isEmpty;

  PhotoNote copyWith({
    String? text,
    PhotoNoteFormat? format,
    int? titleColorValue,
    int? textColorValue,
  }) => PhotoNote(
    text: text ?? this.text,
    format: format ?? this.format,
    titleColorValue: titleColorValue ?? this.titleColorValue,
    textColorValue: textColorValue ?? this.textColorValue,
  );

  Map<String, dynamic> toMap() => {
    'text': text,
    'format': format.name,
    if (titleColorValue != null) 'titleColorValue': titleColorValue,
    if (textColorValue != null) 'textColorValue': textColorValue,
  };

  factory PhotoNote.fromMap(Map<String, dynamic> map) => PhotoNote(
    text: map['text'] as String? ?? '',
    format: PhotoNoteFormat.values.firstWhere(
      (value) => value.name == map['format'],
      orElse: () => PhotoNoteFormat.plain,
    ),
    titleColorValue: (map['titleColorValue'] as num?)?.toInt(),
    textColorValue: (map['textColorValue'] as num?)?.toInt(),
  );

  @override
  bool operator ==(Object other) =>
      other is PhotoNote &&
      other.text == text &&
      other.format == format &&
      other.titleColorValue == titleColorValue &&
      other.textColorValue == textColorValue;

  @override
  int get hashCode =>
      Object.hash(text, format, titleColorValue, textColorValue);
}

/// A note and its local file references.
class Note {
  final String id;
  String title;
  String content;
  String contentFilePath;
  DateTime createdAt;
  DateTime updatedAt;
  List<String> imagesFilePaths;
  Map<String, String> imageDisplayNames;

  /// Fotoğraf yoluna göre saklanan fotoğraf altı metinleri.
  Map<String, PhotoNote> imageNotes;
  String? coverThumbnailPath;
  String? backgroundImagePath;
  bool hideAppBackground;
  double backgroundImageOpacity;
  String backgroundImageFit;
  String backgroundImageAlignment;
  Map<String, dynamic> backgroundImageDisplaySettings;
  bool hasCustomBackgroundAppearance;
  double bottomBarOpacity;
  double bottomBarShadow;
  int? bottomBarColorValue;

  /// Nota özel fotoğraf ölçüsü (px). `null` ise genel tercih kullanılır.
  ///
  /// Böylece "tüm notlar" varsayılanı bozulmadan tek bir notta farklı ölçü
  /// kullanılabilir.
  int? photoWidth;
  int? photoHeight;

  /// Nota özel video kartı ölçüsü (px). `null` ise video kartları fotoğraf
  /// ölçüsünü izler; böylece eski notlarda görünüm değişmez.
  int? videoWidth;
  int? videoHeight;

  /// Video bölümünün düzeni: `list` (dikey) veya `strip` (yatay şerit).
  String videoLayout;

  /// Fotoğraf bölümünün düzeni: `list` (dikey) veya `strip` (yatay şerit).
  String photoLayout;

  /// Not içindeki bölümlerin (yazı, fotoğraf, ses, belge, video, konum,
  /// alarm) görünüm sırası. Boş liste varsayılan sırayı ifade eder.
  List<String> sectionOrder;

  List<AudioItem> audios;
  List<DocumentItem> documents;
  List<VideoItem> videos;
  int colorValue;
  String fontFamily;
  int? pageTextColorValue;
  int? textSectionsHeaderColorValue;
  double textSectionsHeaderFontSize;
  bool isPinned;
  bool isArchived;
  int orderIndex;
  List<LocationItem> locations;
  List<ChangeLogEntry> changeLogs;
  List<NoteTextBlock> textBlocks;
  DateTime? reminderDateTime;
  String? aiVisualSummary;
  String? aiAudioTranscript;
  List<String> aiKeywords;
  Map<String, AiItemAnalysis> aiItemAnalyses;

  /// Notu en son indeksleyen sağlayıcı (`gemini`, `openrouter`, `offline`).
  String? aiEngine;

  Note({
    required this.id,
    required this.title,
    required this.content,
    this.contentFilePath = '',
    required this.createdAt,
    required this.updatedAt,
    List<String>? imagesFilePaths,
    Map<String, String>? imageDisplayNames,
    Map<String, PhotoNote>? imageNotes,
    this.coverThumbnailPath,
    this.backgroundImagePath,
    this.hideAppBackground = false,
    this.backgroundImageOpacity = 0.18,
    this.backgroundImageFit = 'cover',
    this.backgroundImageAlignment = 'center',
    Map<String, dynamic>? backgroundImageDisplaySettings,
    this.hasCustomBackgroundAppearance = false,
    this.bottomBarOpacity = 0.94,
    this.bottomBarShadow = 0.18,
    this.bottomBarColorValue,
    this.photoWidth,
    this.photoHeight,
    this.videoWidth,
    this.videoHeight,
    this.videoLayout = 'list',
    this.photoLayout = 'strip',
    List<String>? sectionOrder,
    List<AudioItem>? audios,
    List<DocumentItem>? documents,
    List<VideoItem>? videos,
    this.colorValue = 0xFFFFFFFF,
    this.fontFamily = 'default',
    this.pageTextColorValue,
    this.textSectionsHeaderColorValue,
    this.textSectionsHeaderFontSize = 16,
    this.isPinned = false,
    this.isArchived = false,
    this.orderIndex = 0,
    List<LocationItem>? locations,
    List<ChangeLogEntry>? changeLogs,
    List<NoteTextBlock>? textBlocks,
    this.reminderDateTime,
    this.aiVisualSummary,
    this.aiAudioTranscript,
    List<String>? aiKeywords,
    Map<String, AiItemAnalysis>? aiItemAnalyses,
    this.aiEngine,
  }) : imagesFilePaths = imagesFilePaths ?? [],
       imageDisplayNames = imageDisplayNames ?? {},
       imageNotes = imageNotes ?? {},
       backgroundImageDisplaySettings = backgroundImageDisplaySettings ?? {},
       sectionOrder = sectionOrder ?? [],
       audios = audios ?? [],
       documents = documents ?? [],
       videos = videos ?? [],
       changeLogs = changeLogs ?? [],
       textBlocks = textBlocks ?? [],
       locations = locations ?? [],
       aiKeywords = aiKeywords ?? [],
       aiItemAnalyses = aiItemAnalyses ?? {};

  bool get hasImages => imagesFilePaths.isNotEmpty;
  String? get firstImagePath =>
      imagesFilePaths.isNotEmpty ? imagesFilePaths.first : null;
  String? get coverPath {
    final selected = coverThumbnailPath;
    if (selected != null &&
        selected.isNotEmpty &&
        _availableThumbnailPaths.contains(selected)) {
      return selected;
    }
    if (firstImagePath != null) return firstImagePath;
    for (final video in videos) {
      if (video.thumbnailFilePath.isNotEmpty) return video.thumbnailFilePath;
    }
    return null;
  }

  Set<String> get _availableThumbnailPaths => {
    ...imagesFilePaths,
    ...videos
        .map((video) => video.thumbnailFilePath)
        .where((path) => path.isNotEmpty),
  };
  bool get hasAudio => audios.isNotEmpty;
  bool get hasDocuments => documents.isNotEmpty;
  bool get hasVideos => videos.isNotEmpty;
  bool get hasLocation => locations.isNotEmpty;
  bool get hasReminder => reminderDateTime != null;
  bool get isReminderExpired =>
      reminderDateTime != null && reminderDateTime!.isBefore(DateTime.now());
  bool get hasAiIndex =>
      (aiVisualSummary != null && aiVisualSummary!.isNotEmpty) ||
      (aiAudioTranscript != null && aiAudioTranscript!.isNotEmpty) ||
      aiKeywords.isNotEmpty ||
      aiItemAnalyses.isNotEmpty;
  String get searchableAiText =>
      '${aiVisualSummary ?? ''} ${aiAudioTranscript ?? ''} ${aiKeywords.join(' ')} '
              '${aiItemAnalyses.values.map((item) => '${item.itemName} ${item.members.map((member) => member.itemName).join(' ')} ${item.summary} ${item.keywords.join(' ')}').join(' ')}'
          .toLowerCase();

  void ensureLegacyTextBlock() {
    if (textBlocks.isEmpty && content.trim().isNotEmpty) {
      textBlocks.add(
        NoteTextBlock(
          id: 'legacy-$id',
          title: '',
          content: content,
          fontFamily: fontFamily,
        ),
      );
    }
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'contentFilePath': contentFilePath,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'imagesFilePaths': imagesFilePaths,
    'imageDisplayNames': imageDisplayNames,
    'imageNotes': imageNotes.map((key, note) => MapEntry(key, note.toMap())),
    'coverThumbnailPath': coverThumbnailPath,
    'backgroundImagePath': backgroundImagePath,
    'hideAppBackground': hideAppBackground,
    'backgroundImageOpacity': backgroundImageOpacity,
    'backgroundImageFit': backgroundImageFit,
    'backgroundImageAlignment': backgroundImageAlignment,
    'backgroundImageDisplaySettings': backgroundImageDisplaySettings,
    'hasCustomBackgroundAppearance': hasCustomBackgroundAppearance,
    'bottomBarOpacity': bottomBarOpacity,
    'bottomBarShadow': bottomBarShadow,
    'bottomBarColorValue': bottomBarColorValue,
    'photoWidth': photoWidth,
    'photoHeight': photoHeight,
    'videoWidth': videoWidth,
    'videoHeight': videoHeight,
    'videoLayout': videoLayout,
    'photoLayout': photoLayout,
    'sectionOrder': sectionOrder,
    'audios': audios.map((a) => a.toMap()).toList(),
    'documents': documents.map((d) => d.toMap()).toList(),
    'videos': videos.map((v) => v.toMap()).toList(),
    'textBlocks': textBlocks.map((block) => block.toMap()).toList(),
    'colorValue': colorValue,
    'fontFamily': fontFamily,
    'pageTextColorValue': pageTextColorValue,
    'textSectionsHeaderColorValue': textSectionsHeaderColorValue,
    'textSectionsHeaderFontSize': textSectionsHeaderFontSize,
    'isPinned': isPinned,
    'isArchived': isArchived,
    'orderIndex': orderIndex,
    'locations': locations.map((l) => l.toMap()).toList(),
    'changeLogs': changeLogs.map((c) => c.toMap()).toList(),
    'reminderDateTime': reminderDateTime?.toIso8601String(),
    'aiVisualSummary': aiVisualSummary,
    'aiAudioTranscript': aiAudioTranscript,
    'aiKeywords': aiKeywords,
    'aiItemAnalyses': aiItemAnalyses.map(
      (key, analysis) => MapEntry(key, analysis.toMap()),
    ),
    'aiEngine': aiEngine,
  };

  factory Note.fromMap(Map<String, dynamic> map) {
    final noteId = map['id'] ?? '';
    final noteFontFamily = map['fontFamily'] as String? ?? 'default';
    final imagePaths = map['imagesFilePaths'] != null
        ? List<String>.from(map['imagesFilePaths'])
        : <String>[];
    final rawImageDisplayNames = map['imageDisplayNames'];
    final imageDisplayNames = rawImageDisplayNames is Map
        ? rawImageDisplayNames.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
        : <String, String>{};
    final rawImageNotes = map['imageNotes'];
    final imageNotes = <String, PhotoNote>{};
    if (rawImageNotes is Map) {
      for (final entry in rawImageNotes.entries) {
        final value = entry.value;
        if (value is Map) {
          final note = PhotoNote.fromMap(Map<String, dynamic>.from(value));
          if (!note.isEmpty) imageNotes[entry.key.toString()] = note;
        }
      }
    }
    final rawTextBlocks = map['textBlocks'];
    final textBlocks = rawTextBlocks is List
        ? rawTextBlocks.whereType<Map<String, dynamic>>().map((rawBlock) {
            final block = NoteTextBlock.fromMap(rawBlock);
            if (!rawBlock.containsKey('titleFontFamily') &&
                !rawBlock.containsKey('textFontFamily')) {
              final legacyFont = block.fontFamily == 'default'
                  ? noteFontFamily
                  : block.fontFamily;
              block.titleFontFamily = legacyFont;
              block.textFontFamily = legacyFont;
            }
            return block;
          }).toList()
        : <NoteTextBlock>[];
    if (rawTextBlocks is! List &&
        map['content'] is String &&
        (map['content'] as String).trim().isNotEmpty) {
      textBlocks.add(
        NoteTextBlock(
          id: 'legacy-$noteId',
          title: '',
          content: map['content'] as String,
          fontFamily: noteFontFamily,
        ),
      );
    }

    final audios = (map['audios'] as List<dynamic>? ?? [])
        .map((item) => AudioItem.fromMap(item as Map<String, dynamic>))
        .toList();

    final docs = (map['documents'] as List<dynamic>? ?? [])
        .map((item) => DocumentItem.fromMap(item as Map<String, dynamic>))
        .toList();

    final videos = (map['videos'] as List<dynamic>? ?? [])
        .map((item) => VideoItem.fromMap(item as Map<String, dynamic>))
        .toList();

    final rawAiItemAnalyses = map['aiItemAnalyses'];
    final aiItemAnalyses = rawAiItemAnalyses is Map
        ? rawAiItemAnalyses.map(
            (key, value) => MapEntry(
              key.toString(),
              AiItemAnalysis.fromMap(Map<String, dynamic>.from(value as Map)),
            ),
          )
        : <String, AiItemAnalysis>{};

    // Nota özel fotoğraf ölçüsü: aralık dışı ya da eksik kayıt genel tercihe
    // düşsün diye burada doğrulanır (72–512 px).
    final rawPhotoWidth = (map['photoWidth'] as num?)?.toInt();
    final rawPhotoHeight = (map['photoHeight'] as num?)?.toInt();
    final hasPhotoSize =
        rawPhotoWidth != null &&
        rawPhotoHeight != null &&
        rawPhotoWidth >= 72 &&
        rawPhotoWidth <= 512 &&
        rawPhotoHeight >= 72 &&
        rawPhotoHeight <= 512;

    // Video kartı ölçüsü de aynı aralıkta doğrulanır; eksik/bozuk kayıt
    // fotoğraf ölçüsünü izlemeye devam eder.
    final rawVideoWidth = (map['videoWidth'] as num?)?.toInt();
    final rawVideoHeight = (map['videoHeight'] as num?)?.toInt();
    final hasVideoSize =
        rawVideoWidth != null &&
        rawVideoHeight != null &&
        rawVideoWidth >= 72 &&
        rawVideoWidth <= 512 &&
        rawVideoHeight >= 72 &&
        rawVideoHeight <= 512;

    // Konumlar
    final locations = (map['locations'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(LocationItem.fromMap)
        .toList();

    // Değişiklik geçmişi
    List<ChangeLogEntry> changeLogs = [];
    if (map['changeLogs'] != null) {
      final list = map['changeLogs'] as List<dynamic>;
      changeLogs = list
          .map((c) => ChangeLogEntry.fromMap(c as Map<String, dynamic>))
          .toList();
    }

    return Note(
      id: noteId,
      title: map['title'] ?? '',
      content: '',
      contentFilePath: map['contentFilePath'] ?? '',
      createdAt: DateTime.tryParse(map['createdAt'] ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updatedAt'] ?? '') ?? DateTime.now(),
      imagesFilePaths: imagePaths,
      imageDisplayNames: imageDisplayNames,
      imageNotes: imageNotes,
      coverThumbnailPath: map['coverThumbnailPath'] as String?,
      backgroundImagePath: map['backgroundImagePath'] as String?,
      hideAppBackground: map['hideAppBackground'] as bool? ?? false,
      backgroundImageOpacity:
          (map['backgroundImageOpacity'] as num?)?.toDouble() ?? 0.18,
      backgroundImageFit: map['backgroundImageFit'] as String? ?? 'cover',
      backgroundImageAlignment:
          map['backgroundImageAlignment'] as String? ?? 'center',
      backgroundImageDisplaySettings:
          map['backgroundImageDisplaySettings'] is Map
          ? Map<String, dynamic>.from(
              map['backgroundImageDisplaySettings'] as Map,
            )
          : <String, dynamic>{},
      hasCustomBackgroundAppearance:
          map['hasCustomBackgroundAppearance'] as bool? ?? false,
      bottomBarOpacity: (map['bottomBarOpacity'] as num?)?.toDouble() ?? 0.94,
      bottomBarShadow: (map['bottomBarShadow'] as num?)?.toDouble() ?? 0.18,
      bottomBarColorValue: (map['bottomBarColorValue'] as num?)?.toInt(),
      photoWidth: hasPhotoSize ? rawPhotoWidth : null,
      photoHeight: hasPhotoSize ? rawPhotoHeight : null,
      videoWidth: hasVideoSize ? rawVideoWidth : null,
      videoHeight: hasVideoSize ? rawVideoHeight : null,
      videoLayout: map['videoLayout'] == 'strip' ? 'strip' : 'list',
      photoLayout: map['photoLayout'] == 'list' ? 'list' : 'strip',
      sectionOrder: map['sectionOrder'] is List
          ? (map['sectionOrder'] as List).whereType<String>().toList()
          : <String>[],
      audios: audios,
      documents: docs,
      videos: videos,
      textBlocks: textBlocks,
      colorValue: map['colorValue'] ?? 0xFFFFFFFF,
      fontFamily: noteFontFamily,
      pageTextColorValue: (map['pageTextColorValue'] as num?)?.toInt(),
      textSectionsHeaderColorValue:
          (map['textSectionsHeaderColorValue'] as num?)?.toInt(),
      textSectionsHeaderFontSize:
          (map['textSectionsHeaderFontSize'] as num?)?.toDouble() ?? 16,
      isPinned: map['isPinned'] ?? false,
      isArchived: map['isArchived'] ?? false,
      orderIndex: map['orderIndex'] ?? 0,
      locations: locations,
      changeLogs: changeLogs,
      reminderDateTime: map['reminderDateTime'] != null
          ? DateTime.tryParse(map['reminderDateTime'])
          : null,
      aiVisualSummary: map['aiVisualSummary'] as String?,
      aiAudioTranscript: map['aiAudioTranscript'] as String?,
      aiEngine: map['aiEngine'] as String?,
      aiKeywords: map['aiKeywords'] != null
          ? List<String>.from(map['aiKeywords'])
          : [],
      aiItemAnalyses: aiItemAnalyses,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory Note.fromJson(String source) => Note.fromMap(jsonDecode(source));
}
