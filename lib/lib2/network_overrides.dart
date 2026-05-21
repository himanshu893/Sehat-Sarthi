// Conditionally import platform-specific overrides.
import 'network_overrides_io.dart' if (dart.library.html) 'network_overrides_web.dart';

export 'network_overrides_io.dart' if (dart.library.html) 'network_overrides_web.dart';
