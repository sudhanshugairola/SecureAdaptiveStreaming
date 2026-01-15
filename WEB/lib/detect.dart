// By default (Android/iOS), use the stub
export 'detect_stub.dart'
// If running on Web (dart.library.html exists), use the web version
if (dart.library.html) 'detect_web.dart';