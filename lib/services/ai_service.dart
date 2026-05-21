import 'dart:convert';
import 'package:http/http.dart' as http;

class AIService {
  // ⚠️ WARNING: For hackathon/testing only! 
  // In production, NEVER hardcode API keys - use environment variables or secure storage
  static const String _infermedicaAppId = 'c591c2d6';
  static const String _infermedicaAppKey = '907e84c78e26645c0f88e1263d71d2b8';
  
  static const String _infermedicaBaseUrl = 'https://api.infermedica.com/v3';
  
  // Session storage (in-memory)
  static final Map<String, SessionData> _sessions = {};
  
  // Question threshold
  static const int minQuestions = 10;
  static const int maxQuestions = 15;

  /// Session data structure
  static SessionData _getOrCreateSession(String sessionId) {
    if (!_sessions.containsKey(sessionId)) {
      _sessions[sessionId] = SessionData(
        id: sessionId,
        evidence: [],
        questionCount: 0,
      );
    }
    return _sessions[sessionId]!;
  }

  /// Send message to Infermedica API (direct call)
  /// Implements 5-phase diagnostic protocol with evidence repository and smart stopping
  static Future<Map<String, dynamic>> sendMessage({
    required String message,
    String? sessionId,
    Map<String, dynamic>? patientData,
    Map<String, dynamic>? currentItem, // Current item being answered
    List<Map<String, dynamic>>? riskFactorEvidence, // Risk factors from UI chips
  }) async {
    // Check if API keys are configured
    if (_infermedicaAppId == 'YOUR_APP_ID_HERE' || 
        _infermedicaAppKey == 'YOUR_APP_KEY_HERE') {
      throw Exception(
        'Infermedica API keys not configured!\n\n'
        'Please update the API keys in lib/services/ai_service.dart:\n'
        '1. Open ai_service.dart\n'
        '2. Replace YOUR_APP_ID_HERE with your Infermedica App ID\n'
        '3. Replace YOUR_APP_KEY_HERE with your Infermedica App Key\n\n'
        'Get your free API keys at: https://developer.infermedica.com/'
      );
    }

    try {
      // PHASE 1: Establishing Session Memory
      // Generate session ID if not provided
      final currentSessionId = sessionId ?? 'session_${DateTime.now().millisecondsSinceEpoch}';
      final session = _getOrCreateSession(currentSessionId);

      print('📝 Processing message: "$message" (Session: $currentSessionId)');
      print('📦 Current evidence count: ${session.evidence.length}');

      // Set default patient demographics (skip collection for hackathon)
      if (session.patientData == null) {
        session.patientData = {
          'age': 30, // Default age
          'sex': 'male', // Default sex
        };
        print('✓ Using default demographics: age=30, sex=male');
      }
      
      // Update patient data from parameter if provided
      if (patientData != null) {
        session.patientData = patientData;
      }

      // PHASE 2: Processing Initial User Complaint
      // Parse initial symptoms if this is the first message
      if (session.evidence.isEmpty && session.questionCount == 0) {
        print('🔍 PHASE 2: Parsing initial symptoms...');
        
        try {
          final parseResponse = await http.post(
            Uri.parse('$_infermedicaBaseUrl/parse'),
            headers: _getHeaders(),
            body: jsonEncode({
              'text': message,
              'age': {'value': session.patientData!['age']},
              'sex': session.patientData!['sex'],
            }),
          );

          if (parseResponse.statusCode == 200) {
            final parseData = jsonDecode(parseResponse.body);
            print('✓ Parse response received');

            // Automatic Symptom Loading - add ALL parsed symptoms to central repository
            if (parseData['mentions'] != null && parseData['mentions'].length > 0) {
              for (final mention in parseData['mentions']) {
                session.evidence.add({
                  'id': mention['id'],
                  'choice_id': mention['choice_id'] ?? 'present',
                });
              }
              print('✓ Loaded ${parseData['mentions'].length} symptoms into evidence repository');
            }
            
            // Add risk factor evidence if provided (only on first message)
            if (riskFactorEvidence != null && riskFactorEvidence.isNotEmpty) {
              session.evidence.addAll(riskFactorEvidence);
              print('✓ Added ${riskFactorEvidence.length} risk factors to evidence');
            }
          }
        } catch (e) {
          print('⚠ Parse error: $e');
          // Continue anyway
        }

        // If no symptoms were parsed (likely non-English input without translation),
        // ask the user to describe symptoms in English or enable translation
        if (session.evidence.isEmpty) {
          print('⚠ No symptoms parsed from input. Possible language issue.');
          _sessions.remove(currentSessionId);
          return {
            'type': 'error',
            'sessionId': currentSessionId,
            'content': '⚠ I could not understand your symptoms.\n\n'
                'This may be because you typed in a non-English language and translation is not configured.\n\n'
                '💡 **Please try:**\n'
                '1. Describe your symptoms in **English** (e.g. "I have fever, cough and fatigue")\n'
                '2. Or select your language from the 文A menu in the top bar to enable translation',
            'stage': 'error',
          };
        }
      } else if (session.currentQuestion != null || currentItem != null) {
        // PHASE 4: Handling Interaction - Appending Answers
        print('📝 PHASE 4: Processing answer to previous question...');
        
        final answer = message.toLowerCase().trim();
        
        // Use provided currentItem or fall back to stored question
        if (currentItem != null) {
          // Item provided directly from UI (for multi-item questions)
          session.evidence.add({
            'id': currentItem['id'],
            'choice_id': answer, // 'present', 'absent', or 'unknown'
          });
          print('✓ Added answer to evidence: ${currentItem['id']} = $answer');
        } else if (session.currentQuestion != null) {
          // Use stored question (original logic)
          final question = session.currentQuestion!;
          
          // Convert answer to evidence based on question type
          if (question['type'] == 'single') {
            // Yes/No/Unknown question
            String choiceId = 'unknown';
            if (['yes', 'y', 'present'].contains(answer)) {
              choiceId = 'present';
            } else if (['no', 'n', 'absent'].contains(answer)) {
              choiceId = 'absent';
            }
            
            session.evidence.add({
              'id': question['items'][0]['id'],
              'choice_id': choiceId,
            });
            print('✓ Added answer to evidence: ${question['items'][0]['id']} = $choiceId');
          } else if (question['type'] == 'group_single') {
            // Multiple choice - find matching item
            final items = question['items'] as List;
            for (final item in items) {
              if (answer.contains(item['name'].toString().toLowerCase())) {
                session.evidence.add({
                  'id': item['id'],
                  'choice_id': 'present',
                });
                print('✓ Added selected item to evidence: ${item['id']}');
                break;
              }
            }
          } else if (question['type'] == 'group_multiple') {
            // Multiple answers possible
            final items = question['items'] as List;
            for (final item in items) {
              if (answer.contains(item['name'].toString().toLowerCase())) {
                session.evidence.add({
                  'id': item['id'],
                  'choice_id': 'present',
                });
              }
            }
          }
        }
        
        // Clear current question after processing
        session.currentQuestion = null;
      }

      // PHASE 3: Recursive Diagnostic Loop
      // Full Context Requests - ALWAYS send entire evidence repository
      print('🧠 PHASE 3: Calling diagnosis with FULL evidence context...');
      print('   Total evidence items: ${session.evidence.length}');
      print('   Question count: ${session.questionCount}/${maxQuestions}');

      final diagnosisPayload = {
        'sex': session.patientData!['sex'],
        'age': {'value': session.patientData!['age']},
        'evidence': session.evidence, // CRITICAL: Full context every time
        'extras': {
          'enable_triage_5': true,
        }
      };

      final diagnosisResponse = await http.post(
        Uri.parse('$_infermedicaBaseUrl/diagnosis'),
        headers: _getHeaders(),
        body: jsonEncode(diagnosisPayload),
      );

      if (diagnosisResponse.statusCode != 200) {
        throw Exception('Infermedica API error: ${diagnosisResponse.statusCode}\n${diagnosisResponse.body}');
      }

      final diagnosisData = jsonDecode(diagnosisResponse.body);
      print('✓ Diagnosis response received');

      // PHASE 5: Termination and Result Protocol
      final conditions = diagnosisData['conditions'] ?? [];
      
      // Check 70% Confidence Threshold
      bool highConfidence = false;
      if (conditions.isNotEmpty) {
        final topProbability = conditions[0]['probability'] as double;
        highConfidence = topProbability >= 0.70;
        if (highConfidence) {
          print('✓ PHASE 5: High confidence reached (${(topProbability * 100).toStringAsFixed(1)}%)');
        }
      }

      // Check 15-Question Hard Cap
      final reachedQuestionCap = session.questionCount >= maxQuestions;
      if (reachedQuestionCap) {
        print('✓ PHASE 5: Question cap reached (${session.questionCount}/$maxQuestions)');
      }

      // Check API stop flag
      final apiWantsToStop = diagnosisData['should_stop'] == true;

      // Decide whether to continue or stop
      // Only allow stopping after at least minQuestions have been asked
      // (unless we hit the hard question cap)
      final shouldStop = reachedQuestionCap ||
          (highConfidence && session.questionCount >= minQuestions) ||
          (apiWantsToStop && session.questionCount >= minQuestions);

      // Continue with questions if not stopping
      if (!shouldStop && diagnosisData['question'] != null) {
        final question = diagnosisData['question'];
        session.questionCount++;

        // Store current question for next iteration
        session.currentQuestion = question;

        print('❓ Question ${session.questionCount}: ${question['text']}');
        print('   Type: ${question['type']}');
        print('   Items count: ${(question['items'] as List?)?.length ?? 0}');
        if (question['items'] != null && (question['items'] as List).isNotEmpty) {
          print('   First item: ${question['items'][0]['name']} (id: ${question['items'][0]['id']})');
        }

        return {
          'type': 'question',
          'sessionId': currentSessionId,
          'content': question['text'],
          'questionType': question['type'],
          'items': question['items'],
          'questionNumber': session.questionCount,
          'totalQuestions': maxQuestions,
          'stage': 'interviewing'
        };
      }

      // Safety net: shouldStop is false but API returned no question
      // This can happen when evidence is insufficient — ask user for more detail
      if (!shouldStop && diagnosisData['question'] == null) {
        print('⚠ API returned no question but stopping criteria not met. Asking for more detail.');
        _sessions.remove(currentSessionId);
        return {
          'type': 'error',
          'sessionId': currentSessionId,
          'content': '🤔 I need more information to help you.\n\n'
              'Could you please describe your symptoms in more detail?\n'
              'For example: "I have a headache, sore throat, and mild fever that started 2 days ago"',
          'stage': 'error',
        };
      }

      // PHASE 5: Display Final Diagnosis with Priority Reasoning
      print('📊 PHASE 5: Generating final diagnosis...');
      
      final triage = diagnosisData['triage_level'] ?? 'unknown';
      
      // Priority Reasoning: Check for severe conditions
      final severeKeywords = ['emergency', 'urgent', 'severe', 'acute', 'critical', 
                              'heart attack', 'stroke', 'appendicitis', 'meningitis'];
      List prioritizedConditions = List.from(conditions);
      
      // Sort to prioritize severe conditions
      prioritizedConditions.sort((a, b) {
        final aName = (a['common_name'] ?? a['name']).toString().toLowerCase();
        final bName = (b['common_name'] ?? b['name']).toString().toLowerCase();
        
        final aSevere = severeKeywords.any((keyword) => aName.contains(keyword));
        final bSevere = severeKeywords.any((keyword) => bName.contains(keyword));
        
        // Prioritize severe conditions
        if (aSevere && !bSevere) return -1;
        if (!aSevere && bSevere) return 1;
        
        // Otherwise sort by probability
        return (b['probability'] as double).compareTo(a['probability'] as double);
      });

      String diagnosisText = '📋 **Diagnosis Report**\n';
      diagnosisText += 'Based on ${session.questionCount} questions';
      if (highConfidence) {
        diagnosisText += ' (High confidence: ${(conditions[0]['probability'] * 100).toFixed(1)}%)';
      }
      diagnosisText += '\n\n';
      
      if (prioritizedConditions.isNotEmpty) {
        diagnosisText += '🔍 **Most Probable Conditions:**\n\n';
        for (int i = 0; i < (prioritizedConditions.length > 5 ? 5 : prioritizedConditions.length); i++) {
          final condition = prioritizedConditions[i];
          final probability = (condition['probability'] * 100).toStringAsFixed(1);
          final name = condition['common_name'] ?? condition['name'];
          
          // Add warning icon for severe conditions
          final isSevere = severeKeywords.any((keyword) => 
            name.toString().toLowerCase().contains(keyword));
          final icon = isSevere ? '⚠️ ' : '';
          
          diagnosisText += '${i + 1}. $icon$name ($probability%)\n';
        }
      } else {
        diagnosisText += '⚠ Unable to determine specific diagnosis.\n';
      }

      diagnosisText += '\n🚨 **Triage Level:** ${triage.toString().toUpperCase()}\n';
      diagnosisText += '\n⚕ **Important:** This is an AI assessment. Please consult a healthcare provider for proper diagnosis and treatment.';

      // Clear session after diagnosis
      _sessions.remove(currentSessionId);
      print('✓ Session completed and cleared');

      return {
        'type': 'diagnosis',
        'sessionId': currentSessionId,
        'content': diagnosisText,
        'conditions': prioritizedConditions.length > 5 ? prioritizedConditions.sublist(0, 5) : prioritizedConditions,
        'triageLevel': triage,
        'questionCount': session.questionCount,
        'stage': 'completed'
      };

    } catch (e) {
      print('❌ Error: $e');
      rethrow;
    }
  }

  /// Process answer to a previous question
  static void processAnswer({
    required String sessionId,
    required String answer,
  }) {
    final session = _sessions[sessionId];
    if (session == null || session.currentQuestion == null) {
      print('⚠ Invalid session or no active question');
      return;
    }

    print('💬 Processing answer for session $sessionId: "$answer"');

    // Convert answer to evidence
    final question = session.currentQuestion!;
    final List<Map<String, dynamic>> evidence = [];

    if (question['type'] == 'single') {
      // Yes/No/Unknown question
      final choice = answer.toLowerCase();
      if (['yes', 'y', 'present'].contains(choice)) {
        evidence.add({'id': question['items'][0]['id'], 'choice_id': 'present'});
      } else if (['no', 'n', 'absent'].contains(choice)) {
        evidence.add({'id': question['items'][0]['id'], 'choice_id': 'absent'});
      } else {
        evidence.add({'id': question['items'][0]['id'], 'choice_id': 'unknown'});
      }
    } else if (question['type'] == 'group_single') {
      // Multiple choice - single answer
      final items = question['items'] as List;
      final selectedItem = items.firstWhere(
        (item) => item['id'] == answer || 
                  item['name'].toString().toLowerCase() == answer.toLowerCase(),
        orElse: () => null,
      );
      if (selectedItem != null) {
        evidence.add({'id': selectedItem['id'], 'choice_id': 'present'});
      }
    }

    // Add evidence to session
    session.evidence.addAll(evidence);
    session.currentQuestion = null; // Clear current question

    print('✓ Evidence updated. Total evidence: ${session.evidence.length}');
  }

  /// Get headers for Infermedica API
  static Map<String, String> _getHeaders() {
    return {
      'App-Id': _infermedicaAppId,
      'App-Key': _infermedicaAppKey,
      'Content-Type': 'application/json',
      'Model': 'infermedica-en',
    };
  }

  /// Check if API is configured
  static Future<bool> checkServerHealth() async {
    // Check if keys are set
    if (_infermedicaAppId == 'YOUR_APP_ID_HERE' || 
        _infermedicaAppKey == 'YOUR_APP_KEY_HERE') {
      return false;
    }
    
    // Try to ping the API
    try {
      final response = await http.get(
        Uri.parse('$_infermedicaBaseUrl/info'),
        headers: _getHeaders(),
      ).timeout(const Duration(seconds: 5));
      
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
  
  /// Reset all sessions
  static void resetConnection() {
    _sessions.clear();
    print('🔄 All sessions cleared');
  }

  /// Clear a specific session
  static void clearSession(String sessionId) {
    _sessions.remove(sessionId);
    print('🔄 Session $sessionId cleared');
  }
}

/// Session data class
class SessionData {
  final String id;
  List<Map<String, dynamic>> evidence;
  int questionCount;
  Map<String, dynamic>? patientData;
  Map<String, dynamic>? currentQuestion;
  
  SessionData({
    required this.id,
    required this.evidence,
    required this.questionCount,
    this.patientData,
    this.currentQuestion,
  });
}
