import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Fingerprint of a photo's bytes. Same file gives the same value.
String photoHash(Uint8List bytes) => sha256.convert(bytes).toString();
