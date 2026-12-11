import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/selected_book_file.dart';

class BookFilePickerService {
  static const supportedExtensions = [
    'pdf',
    'epub',
    'docx',
    'txt',
    'mp3',
    'm4b',
    'm4a',
  ];

  Future<SelectedBookFile?> pickBookFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: supportedExtensions,
        allowMultiple: false,
        // Enable streaming across platforms so large audiobooks (e.g. 600MB+) don't overload RAM.
        withData: kIsWeb,
        withReadStream: true,
      );

      if (result == null || result.files.isEmpty) {
        return null;
      }

      final file = result.files.single;
      final extension = file.extension?.toLowerCase();

      if (extension == null || !supportedExtensions.contains(extension)) {
        throw Exception(
          'Unsupported format. Please select PDF, EPUB, DOCX, TXT, MP3, M4B, or M4A.',
        );
      }

      if (kIsWeb && file.bytes == null && file.readStream == null) {
        throw Exception(
          'Unable to read the selected file. Please try again.',
        );
      }

      // Native platforms must provide at least one readable source.
      if (!kIsWeb &&
          file.path == null &&
          file.readStream == null &&
          file.bytes == null) {
        throw Exception(
          'Unable to access the selected file.',
        );
      }

      if (file.size <= 0) {
        throw Exception('The selected file is empty.');
      }

      return SelectedBookFile.fromPlatformFile(file);
    } on PlatformException catch (e) {
      throw Exception(
        'File picker error: ${e.message ?? 'Unknown error'}',
      );
    } catch (e) {
      throw Exception(
        'Failed to select book: ${e.toString()}',
      );
    }
  }
}
