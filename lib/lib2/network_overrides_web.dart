class NetworkOverrides {
  // No-op on web; certificate handling differs and dart:io is unavailable.
  static void enableBadCert() {}
}
