class NoticeDocumentEntity {
  final String name;
  final String url;

  NoticeDocumentEntity({required this.name, required this.url});
}

const _imageExtensions = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

extension NoticeDocumentEntityX on NoticeDocumentEntity {
  /// Whether the attachment is a picture that can be shown in the app, such
  /// as a poster attached to a crawled academic notice.
  bool get isImage {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return false;
    return _imageExtensions.contains(name.substring(dot + 1).toLowerCase());
  }
}
