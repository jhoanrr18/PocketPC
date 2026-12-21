import 'dart:typed_data';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<String> createMediaObjectUrl(Uint8List bytes, String mimeType) async {
  final exactBytes = Uint8List.fromList(bytes);
  final blob = web.Blob(
    [exactBytes.buffer.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  return web.URL.createObjectURL(blob);
}

void revokeMediaObjectUrl(String url) {
  web.URL.revokeObjectURL(url);
}
