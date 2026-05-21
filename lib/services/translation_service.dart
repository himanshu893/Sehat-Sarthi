import 'dart:convert';
import 'package:http/http.dart' as http;

/// Cloud-based translation service using the Groq API (llama-3.3-70b-versatile).
/// Translates user input ↔ English via LLM prompting.
class TranslationService {
  // ──────────────────────────────────────────────────────────────
  // ⚠️  PASTE YOUR GROQ API KEY HERE
  // Get one free at: https://console.groq.com/keys
  // ──────────────────────────────────────────────────────────────
  static const String _groqApiKey = 'YOUR_GROQ_API_KEY_HERE'; // Get one free at: https://console.groq.com/keys

  static const String _groqBaseUrl = 'https://api.groq.com/openai/v1/chat/completions';
  static const String _model = 'llama-3.3-70b-versatile';

  // Currently selected language label (e.g. "Hindi", "Tamil")
  String _currentLanguage = 'English';

  /// Supported languages the user can pick from.
  static const List<String> supportedLanguages = [
    'English',
    'Hindi',
    'Bengali',
    'Tamil',
    'Telugu',
    'Marathi',
    'Gujarati',
    'Kannada',
    'Malayalam',
    'Punjabi',
    'Urdu',
    'Spanish',
    'French',
    'German',
    'Chinese',
    'Arabic',
    'Japanese',
    'Korean',
    'Portuguese',
    'Russian',
  ];

  /// Whether translation is currently active (non-English language selected).
  bool get isActive => _currentLanguage != 'English';

  /// The currently selected language label.
  String get currentLanguage => _currentLanguage;

  /// Whether the API key has been configured.
  static bool get isConfigured => _groqApiKey != 'YOUR_GROQ_API_KEY_HERE';

  // ---------------------------------------------------------------------------
  // Language Selection
  // ---------------------------------------------------------------------------

  /// Set the active user language.
  void setLanguage(String language) {
    _currentLanguage = language;
    print('🌐 Translation language set to: $language');
  }

  // ---------------------------------------------------------------------------
  // Language Detection
  // ---------------------------------------------------------------------------

  /// Auto-detect the language of [text] using Groq.
  /// Returns a language name (e.g. "Hindi") or null if English/undetermined.
  Future<String?> detectLanguage(String text) async {
    if (text.trim().isEmpty || !isConfigured) return null;

    try {
      final response = await http.post(
        Uri.parse(_groqBaseUrl),
        headers: _headers(),
        body: jsonEncode({
          'model': _model,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a language detection tool. Respond with ONLY the language name in English (e.g. "Hindi", "Spanish", "English"). No explanation.',
            },
            {
              'role': 'user',
              'content': 'What language is this text written in?\n\n"$text"',
            },
          ],
          'temperature': 0,
          'max_tokens': 20,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final detected = (data['choices'][0]['message']['content'] as String).trim();
        print('🔍 Detected language: $detected');

        // Normalise and check if it's in our supported list
        final match = supportedLanguages.firstWhere(
          (l) => l.toLowerCase() == detected.toLowerCase(),
          orElse: () => '',
        );
        if (match.isNotEmpty && match != 'English') return match;
      }
    } catch (e) {
      print('⚠ Language detection error: $e');
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Translation
  // ---------------------------------------------------------------------------

  /// Translate [text] from the user's language → English.
  Future<String> translateToEnglish(String text) async {
    if (!isActive || text.trim().isEmpty || !isConfigured) return text;
    return _translate(text, _currentLanguage, 'English');
  }

  /// Translate [text] from English → user's language.
  Future<String> translateFromEnglish(String text) async {
    if (!isActive || text.trim().isEmpty || !isConfigured) return text;
    return _translate(text, 'English', _currentLanguage);
  }

  /// Core translation via Groq LLM.
  Future<String> _translate(String text, String from, String to) async {
    try {
      final response = await http.post(
        Uri.parse(_groqBaseUrl),
        headers: _headers(),
        body: jsonEncode({
          'model': _model,
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a medical translator. Translate the following text from $from to $to. '
                  'Preserve medical terminology accurately. '
                  'Return ONLY the translated text, no explanations or quotes.',
            },
            {
              'role': 'user',
              'content': text,
            },
          ],
          'temperature': 0.1,
          'max_tokens': 1024,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final translated = (data['choices'][0]['message']['content'] as String).trim();
        print('🌐 [$from → $to]: "$text" → "$translated"');
        return translated;
      } else {
        print('⚠ Groq API error ${response.statusCode}: ${response.body}');
        return text;
      }
    } catch (e) {
      print('⚠ Translation error: $e');
      return text; // Fallback to original
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  Map<String, String> _headers() => {
        'Authorization': 'Bearer $_groqApiKey',
        'Content-Type': 'application/json',
      };


  void close() {}
}
