import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Primary Colors
  static const Color primaryTeal = Color(0xFF009688); 
  static const Color lightTeal = Color(0xFF80CBC4);
  static const Color darkTeal = Color(0xFF00695C);
  static const Color mint = Color(0xFFB2DFDB); 
  
  // Accent Colors
  static const Color coral = Color(0xFFFF8A65); 
  static const Color salmon = Color(0xFFFF7043);
  
  // Background Colors
  static const Color backgroundWhite = Color(0xFFFAFAFA); 
  static const Color cream = Color(0xFFFFFDE7);
  
  // Glassmorphism
  static const Color glassWhite = Color(0xCCFFFFFF); // 80% opacity
  static const Color glassBorder = Color(0x4DFFFFFF); // 30% opacity
  
  // Shadows
  static const Color tealShadow = Color(0x40009688); // Faint teal shadow

  static ThemeData get lightTheme {
    return ThemeData(
      primaryColor: primaryTeal,
      scaffoldBackgroundColor: backgroundWhite,
      textTheme: GoogleFonts.nunitoTextTheme(),
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryTeal,
        primary: primaryTeal,
        secondary: coral,
        surface: backgroundWhite,
        background: backgroundWhite,
      ),
    );
  }
  
  // Custom Gradients
  static const LinearGradient tealGradient = LinearGradient(
    colors: [primaryTeal, Color(0xFF4DB6AC)], // Teal to Lighter Aqua
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
  
  static const LinearGradient coralGradient = LinearGradient(
    colors: [coral, salmon],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
