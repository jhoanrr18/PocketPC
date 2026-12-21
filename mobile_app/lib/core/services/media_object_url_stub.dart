import 'dart:typed_data';

Future<String> createMediaObjectUrl(Uint8List bytes, String mimeType) {
  throw UnsupportedError(
    'Los object URLs solo están disponibles en Flutter Web.',
  );
}

void revokeMediaObjectUrl(String url) {}
