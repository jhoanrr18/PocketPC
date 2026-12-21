import 'dart:typed_data';

import 'media_object_url_stub.dart'
    if (dart.library.html) 'media_object_url_web.dart'
    as implementation;

Future<String> createMediaObjectUrl(Uint8List bytes, String mimeType) =>
    implementation.createMediaObjectUrl(bytes, mimeType);

void revokeMediaObjectUrl(String url) =>
    implementation.revokeMediaObjectUrl(url);
