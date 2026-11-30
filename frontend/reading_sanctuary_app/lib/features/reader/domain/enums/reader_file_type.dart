enum ReaderFileType {
  pdf,
  epub,
  docx,
  txt;

  static ReaderFileType fromFormat(String format) {
    switch (format.toUpperCase()) {
      case 'PDF':
        return ReaderFileType.pdf;
      case 'EPUB':
        return ReaderFileType.epub;
      case 'TXT':
        return ReaderFileType.txt;
      case 'DOCX':
        return ReaderFileType.docx;
      default:
        throw UnsupportedError(
          'Unsupported reading format: $format',
        );
    }
  }
}
