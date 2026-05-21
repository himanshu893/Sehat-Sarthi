import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

import 'connectivity_service.dart';
import 'tflite_service.dart';
import '../services/ai_service.dart';
import '../services/translation_service.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

// --- DATA MODEL ---
class ChatMessage {
  final String sender; // 'user' or 'bot'
  final String text;
  final bool isDiagnosis; // Special styling for final diagnosis
  ChatMessage(this.sender, this.text, {this.isDiagnosis = false});
}

// --- MAIN CHATBOT PAGE WIDGET ---
class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<ChatMessage> messages = [];
  bool isLoading = false;
  bool isInfermedicaServerAvailable = false;
  
  // Session management
  String? currentSessionId;
  int questionCount = 0;
  int totalQuestions = 15;
  
  // UI State Switch: false = Text Mode, true = Button Mode
  bool isInterviewActive = false;
  
  // Question item tracking for multi-option questions
  List<dynamic>? currentQuestionItems;
  int currentItemIndex = 0;
  String? currentQuestionType;
  
  // Risk factor state with Infermedica ID mapping
  List<String> selectedRiskFactors = [];
  final List<Map<String, dynamic>> riskFactorOptions = [
    {'label': 'Insect Bite', 'id': 's_488', 'choice_id': 'present'},
    {'label': 'Recent Travel', 'id': 'p_8', 'choice_id': 'present'},
    {'label': 'Fever', 'id': 's_21', 'choice_id': 'present'},
    {'label': 'Chronic Disease', 'id': 'p_7', 'choice_id': 'present'},
    {'label': 'Smoker', 'id': 'p_28', 'choice_id': 'present'},
    {'label': 'Recent Contact', 'id': 'p_9', 'choice_id': 'present'},
  ];
  
  // Voice input state
  late stt.SpeechToText _speech;
  bool _isListening = false;
  
  // Translation state
  final TranslationService _translationService = TranslationService();
  String _selectedLanguage = 'English';
  
  // Quick Context collapsed state
  bool _quickContextExpanded = true;

  // Translated button labels for Yes/No/Not Sure
  static const Map<String, Map<String, String>> _buttonLabels = {
    'English':    {'yes': 'Yes',    'no': 'No',    'notSure': 'Not Sure'},
    'Hindi':      {'yes': 'हाँ',    'no': 'नहीं',   'notSure': 'पता नहीं'},
    'Bengali':    {'yes': 'হ্যাঁ',   'no': 'না',     'notSure': 'নিশ্চিত নই'},
    'Tamil':      {'yes': 'ஆம்',   'no': 'இல்லை', 'notSure': 'தெரியவில்லை'},
    'Telugu':     {'yes': 'అవును',  'no': 'కాదు',   'notSure': 'తెలియదు'},
    'Marathi':    {'yes': 'हो',     'no': 'नाही',    'notSure': 'माहित नाही'},
    'Gujarati':   {'yes': 'હા',     'no': 'ના',      'notSure': 'ખબર નથી'},
    'Kannada':    {'yes': 'ಹೌದು',  'no': 'ಇಲ್ಲ',    'notSure': 'ಗೊತ್ತಿಲ್ಲ'},
    'Malayalam':  {'yes': 'അതെ',   'no': 'ഇല്ല',    'notSure': 'അറിയില്ല'},
    'Punjabi':    {'yes': 'ਹਾਂ',    'no': 'ਨਹੀਂ',    'notSure': 'ਪਤਾ ਨਹੀਂ'},
    'Urdu':       {'yes': 'ہاں',    'no': 'نہیں',    'notSure': 'پتا نہیں'},
    'Spanish':    {'yes': 'Sí',     'no': 'No',     'notSure': 'No sé'},
    'French':     {'yes': 'Oui',    'no': 'Non',    'notSure': 'Pas sûr'},
    'German':     {'yes': 'Ja',     'no': 'Nein',   'notSure': 'Unsicher'},
    'Chinese':    {'yes': '是',     'no': '否',      'notSure': '不确定'},
    'Arabic':     {'yes': 'نعم',    'no': 'لا',      'notSure': 'غير متأكد'},
    'Japanese':   {'yes': 'はい',   'no': 'いいえ',   'notSure': 'わからない'},
    'Korean':     {'yes': '예',     'no': '아니요',   'notSure': '모르겠어요'},
    'Portuguese': {'yes': 'Sim',    'no': 'Não',    'notSure': 'Não sei'},
    'Russian':    {'yes': 'Да',     'no': 'Нет',    'notSure': 'Не уверен'},
  };

  String _btnLabel(String key) {
    return _buttonLabels[_selectedLanguage]?[key] ?? _buttonLabels['English']![key]!;
  }

  @override
  void initState() {
    super.initState();
    
    // Initialize speech recognition
    _speech = stt.SpeechToText();
    
    // Check Infermedica server availability
    _checkInfermedicaServer();
    
    // Monitor connectivity status
    ConnectivityService().connectionStatusStream.listen((isAvailable) {
       if (!isAvailable) {
          scaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(
               content: Text('Internet lost. Switching to Offline Mode.'),
               backgroundColor: Colors.red,
               duration: Duration(seconds: 3),
            )
          );
       } else {
          scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
          scaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(
               content: Text('You are back online!'),
               backgroundColor: Colors.green,
               duration: Duration(seconds: 2),
            )
          );
          _checkInfermedicaServer(); // Recheck server when back online
       }
       if (mounted) setState(() {}); 
    });
  }
  
  Future<void> _checkInfermedicaServer() async {
    final isAvailable = await AIService.checkServerHealth();
    if (mounted) {
      setState(() {
        isInfermedicaServerAvailable = isAvailable;
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _translationService.close();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }
  
  // Build risk factor evidence from selected chips
  List<Map<String, dynamic>> _buildRiskFactorEvidence() {
    return selectedRiskFactors.map((factorId) {
      final factor = riskFactorOptions.firstWhere(
        (opt) => opt['id'] == factorId,
      );
      return {
        'id': factor['id'],
        'choice_id': factor['choice_id'],
      };
    }).toList();
  }
  
  // Voice input methods
  void _startListening() async {
    if (!isLoading && !isInterviewActive) {
      bool available = await _speech.initialize(
        onError: (error) => print('Speech error: $error'),
        onStatus: (status) => print('Speech status: $status'),
      );
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
          onResult: (result) {
            setState(() {
              _inputController.text = result.recognizedWords;
            });
          },
        );
      }
    }
  }

  void _stopListening() {
    _speech.stop();
    setState(() => _isListening = false);
  }

  // --- OFFLINE DIAGNOSIS (TFLite) ---
  Future<void> _runOfflineDiagnosis(String text) async {
     await Future.delayed(const Duration(milliseconds: 500)); 
     final result = await TFLiteService().predict(text);
     
     setState(() {
       messages.add(ChatMessage('bot', result));
       isLoading = false;
     });
     _scrollToBottom();
  }

  // --- INFERMEDICA DIAGNOSIS ---
  Future<void> _runInfermedicaDiagnosis(String userInput) async {
    try {
      
      final result = await AIService.sendMessage(
        message: userInput,
        sessionId: currentSessionId,
        riskFactorEvidence: _buildRiskFactorEvidence(),
        currentItem: (isInterviewActive && currentQuestionItems != null && 
                     currentItemIndex < currentQuestionItems!.length)
            ? {
                'id': currentQuestionItems![currentItemIndex]['id'],
                'name': currentQuestionItems![currentItemIndex]['name'],
              }
            : null,
      );
      
      // Update session ID
      if (result['sessionId'] != null) {
        currentSessionId = result['sessionId'];
      }

      final responseType = result['type'] as String;
      final content = result['content'] as String;
      
      // Update question count
      if (result['questionNumber'] != null) {
        questionCount = result['questionNumber'] as int;
      }
      if (result['totalQuestions'] != null) {
        totalQuestions = result['totalQuestions'] as int;
      }

      // --- Translate response back to user's language ---
      String displayContent = content;
      if (_translationService.isActive) {
        displayContent = await _translationService.translateFromEnglish(content);
      }

      // Translate the first item question if needed (for multi-item questions)
      String? firstItemTranslated;
      if ((result['questionType'] == 'group_single' || result['questionType'] == 'group_multiple') &&
          result['items'] != null && (result['items'] as List).isNotEmpty) {
        String firstItemQ = _formatQuestionForItem((result['items'] as List)[0]);
        if (_translationService.isActive) {
          firstItemQ = await _translationService.translateFromEnglish(firstItemQ);
        }
        firstItemTranslated = firstItemQ;
      }

      setState(() {
        if (responseType == 'error') {
          // Error/guidance message - show as regular bot message and reset session
          messages.add(ChatMessage('bot', displayContent));
          currentSessionId = null;
          questionCount = 0;
          isInterviewActive = false;
          currentQuestionItems = null;
          currentItemIndex = 0;
        } else if (responseType == 'diagnosis') {
          // This is the final diagnosis
          messages.add(ChatMessage('bot', displayContent, isDiagnosis: true));
          // Reset session after diagnosis AND flip switch back to text mode
          currentSessionId = null;
          questionCount = 0;
          isInterviewActive = false;
          currentQuestionItems = null;
          currentItemIndex = 0;
        } else {
          // This is a question - display the actual question text from API
          currentQuestionItems = result['items'] as List?;
          currentQuestionType = result['questionType'] as String?;
          currentItemIndex = 0;
          
          print('📱 UI: Received question type: $currentQuestionType');
          print('📱 UI: Items count: ${currentQuestionItems?.length ?? 0}');
          print('📱 UI: Question text: $displayContent');
          
          // Display the translated question
          messages.add(ChatMessage('bot', displayContent));
          
          // For multi-item questions, also show the translated first item
          if (firstItemTranslated != null) {
            messages.add(ChatMessage('bot', firstItemTranslated!));
            print('📱 UI: First item question: $firstItemTranslated');
          }
          
          isInterviewActive = true;
        }
        isLoading = false;
      });
      _scrollToBottom();
      
    } catch (e) {
      // Show error
      _bot('❌ Error from Infermedica:');
      _bot(e.toString());
      _bot('💡 Hint: Check that the backend server is running and API credentials are configured');
      setState(() {
        isLoading = false;
      });
    }
  }

  // --- MAIN ENTRY POINT ---
  Future<void> handleUserInput() async {
    final userInput = _inputController.text.trim();
    if (userInput.isEmpty) return;
    
    _inputController.clear();
    
    setState(() {
      messages.add(ChatMessage('user', userInput));
      isLoading = true;
    });
    _scrollToBottom();

    // --- Translation: detect language & translate to English ---
    String textForApi = userInput;
    if (_translationService.isActive) {
      // Translate user input to English for the API
      textForApi = await _translationService.translateToEnglish(userInput);
    } else {
      // Auto-detect language if user hasn't picked one
      final detected = await _translationService.detectLanguage(userInput);
      if (detected != null && detected != 'English') {
        // Auto-set detected language
        _onLanguageSelected(detected);
        textForApi = await _translationService.translateToEnglish(userInput);
      }
    }

    // Priority 1: Check Internet Connection
    if (!ConnectivityService().isInternetAvailable) {
       scaffoldMessengerKey.currentState?.showSnackBar(
         const SnackBar(
            content: Text('No internet. Using offline diagnostic model.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
         )
       );
       await _runOfflineDiagnosis(textForApi);
       return;
    }
    
    // Priority 2: Use Infermedica (Primary Online Mode)
    if (isInfermedicaServerAvailable) {
      await _runInfermedicaDiagnosis(textForApi);
      return;
    }
    
    // Priority 3: Infermedica server offline - notify user
    _bot('⚠️ Infermedica server is currently offline.');
    _bot('Please start the backend server or check your connection.');
    setState(() {
      isLoading = false;
    });
  }

  void _bot(String text) {
    setState(() => messages.add(ChatMessage('bot', text)));
    _scrollToBottom();
  }

  void _resetConversation() {
    setState(() {
      messages.clear();
      isLoading = false;
      currentSessionId = null;
      questionCount = 0;
      isInterviewActive = false;
      currentQuestionItems = null;
      currentItemIndex = 0;
      selectedRiskFactors.clear();
    });
  }

  // --- LANGUAGE SELECTION ---
  void _onLanguageSelected(String language) {
    if (language == _selectedLanguage) return;

    _translationService.setLanguage(language);
    setState(() => _selectedLanguage = language);

    if (mounted) {
      scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text('Language set to $language'),
          backgroundColor: const Color(0xFF009688),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  // DURATION DETECTION: Check if item is a duration/time-related attribute
  bool _isDurationQuestion(dynamic item) {
    if (item == null) return false;
    final name = (item['name'] ?? item['common_name'] ?? '').toString().toLowerCase();
    
    // Keywords that indicate duration
    final durationKeywords = [
      'day', 'days', 'week', 'weeks', 'month', 'months', 'hour', 'hours',
      '<', '>', 'less than', 'more than', 'between', 'for', 'ago',
      'recently', 'sudden', 'gradual', 'chronic'
    ];
    
    return durationKeywords.any((keyword) => name.contains(keyword));
  }

  // DYNAMIC QUESTION FORMATTER: Format question based on whether it's a duration
  String _formatQuestionForItem(dynamic item) {
    if (item == null) return 'Please answer the question.';
    
    final name = item['common_name'] ?? item['name'] ?? 'this';
    
    if (_isDurationQuestion(item)) {
      // Duration question: "Has this been going on for X?"
      return 'Has this been going on for $name?';
    } else {
      // Regular symptom question: "Are you experiencing X?"
      return 'Are you experiencing $name?';
    }
  }

  // Handle answer button clicks with SMART SKIP logic
  Future<void> _handleAnswerButton(String choiceId) async {
    if (currentQuestionItems == null || currentItemIndex >= currentQuestionItems!.length) {
      return;
    }

    final currentItem = currentQuestionItems![currentItemIndex];
    
    // Map button to user-friendly text
    final displayText = {
      'present': 'Yes',
      'absent': 'No',
      'unknown': 'Not Sure'
    }[choiceId] ?? choiceId;
    
    setState(() {
      messages.add(ChatMessage('user', displayText));
      isLoading = true;
    });
    _scrollToBottom();

    // SMART SKIP: If user says "Yes" to a single-choice question, skip remaining items
    final shouldSkipRest = (choiceId == 'present' && 
                           (currentQuestionType == 'single' || currentQuestionType == 'group_single'));

    if (shouldSkipRest) {
      // User confirmed this option - trigger next API call immediately
      print('✓ Smart skip: User selected "Yes", skipping other duration options');
      await _runInfermedicaDiagnosis(choiceId);
    } else if (choiceId == 'absent' || choiceId == 'unknown') {
      // User said No or Not Sure - try next item in the group
      if (currentItemIndex < currentQuestionItems!.length - 1) {
        // Move to next item and ask about it
        currentItemIndex++;
        String nextQuestion = _formatQuestionForItem(currentQuestionItems![currentItemIndex]);
        if (_translationService.isActive) {
          nextQuestion = await _translationService.translateFromEnglish(nextQuestion);
        }
        setState(() {
          messages.add(ChatMessage('bot', nextQuestion));
          isLoading = false;
        });
        _scrollToBottom();
      } else {
        // Exhausted all items in group - send last answer and get next question
        await _runInfermedicaDiagnosis(choiceId);
      }
    } else {
      // Default: send answer and get next question
      await _runInfermedicaDiagnosis(choiceId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF009688),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.chat_bubble_outline, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Sarthi',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      letterSpacing: 0.5,
                    ),
                  ),
                  if (questionCount > 0)
                    Text(
                      'Question $questionCount/$totalQuestions',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Language Picker
          PopupMenuButton<String>(
            icon: const Icon(Icons.translate, color: Colors.white, size: 22),
            tooltip: 'Select Language',
            onSelected: _onLanguageSelected,
            itemBuilder: (context) => TranslationService.supportedLanguages
                .map((lang) => PopupMenuItem<String>(
                      value: lang,
                      child: Row(
                        children: [
                          if (lang == _selectedLanguage)
                            const Icon(Icons.check, color: Color(0xFF009688), size: 18)
                          else
                            const SizedBox(width: 18),
                          const SizedBox(width: 8),
                          Text(lang),
                        ],
                      ),
                    ))
                .toList(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Start New Conversation',
            onPressed: _resetConversation,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Progress indicator
          if (questionCount > 0 && currentSessionId != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.teal.withValues(alpha: 0.1),
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: questionCount / totalQuestions,
                        backgroundColor: Colors.grey[300],
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF009688)),
                        minHeight: 8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$questionCount/$totalQuestions',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF009688),
                    ),
                  ),
                ],
              ),
            ),
          
          // CHAT AREA
          Expanded(
            child: messages.isEmpty
                ? const SizedBox.shrink()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length + (isLoading ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= messages.length) {
                        return const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.all(8.0),
                            child: CircularProgressIndicator(),
                          ),
                        );
                      }
                      final msg = messages[index];
                      final isUser = msg.sender == 'user';
                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                          padding: EdgeInsets.symmetric(
                            horizontal: msg.isDiagnosis ? 20 : 16, 
                            vertical: msg.isDiagnosis ? 16 : 12
                          ),
                          decoration: BoxDecoration(
                            gradient: isUser
                                ? const LinearGradient(
                                    colors: [Color(0xFF009688), Color(0xFF4DB6AC)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  )
                                : msg.isDiagnosis
                                    ? const LinearGradient(
                                        colors: [Color(0xFF1E88E5), Color(0xFF42A5F5)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )
                                    : null,
                            color: isUser ? null : (msg.isDiagnosis ? null : Colors.white),
                            borderRadius: isUser
                                ? const BorderRadius.only(
                                    topLeft: Radius.circular(20),
                                    topRight: Radius.circular(20),
                                    bottomLeft: Radius.circular(20),
                                    bottomRight: Radius.circular(4),
                                  )
                                : const BorderRadius.only(
                                    topLeft: Radius.circular(20),
                                    topRight: Radius.circular(20),
                                    bottomLeft: Radius.circular(4),
                                    bottomRight: Radius.circular(20),
                                  ),
                            boxShadow: [
                              BoxShadow(
                                color: isUser || msg.isDiagnosis
                                    ? const Color(0x40009688)
                                    : Colors.black.withValues(alpha: 0.08),
                                blurRadius: msg.isDiagnosis ? 12 : 8,
                                offset: const Offset(0, 2),
                              )
                            ],
                          ),
                          child: Text(
                            msg.text,
                            style: TextStyle(
                              color: isUser || msg.isDiagnosis ? Colors.white : Colors.black87,
                              fontSize: msg.isDiagnosis ? 16 : 15,
                              height: 1.4,
                              fontWeight: msg.isDiagnosis ? FontWeight.w500 : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          
          // CONDITIONAL UI: Buttons (Interview Mode) OR Text Input (Start Mode)
          if (isInterviewActive && !isLoading)
            // INTERVIEW MODE: Yes/No/Not Sure Buttons
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Colors.grey.shade200, width: 1),
                ),
              ),
              child: Row(
                children: [
                  // YES Button (Green) - sends "present"
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _handleAnswerButton('present'),
                      child: Text(_btnLabel('yes'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4CAF50),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // NO Button (Red) - sends "absent"
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _handleAnswerButton('absent'),
                      child: Text(_btnLabel('no'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF44336),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // NOT SURE Button (Grey) - sends "unknown"
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _handleAnswerButton('unknown'),
                      child: Text(_btnLabel('notSure'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF9E9E9E),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          
          // START MODE: Risk Factor Chips + Text Input for Initial Symptoms
          if (!isInterviewActive || isLoading)
            Column(
              children: [
                // Risk Factor Chips Section
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      top: BorderSide(color: Colors.grey[200]!, width: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _quickContextExpanded = !_quickContextExpanded),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 16, color: Colors.grey[600]),
                            const SizedBox(width: 6),
                            Text(
                              'Quick Context',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey[700],
                              ),
                            ),
                            const Spacer(),
                            AnimatedRotation(
                              turns: _quickContextExpanded ? 0 : -0.25,
                              duration: const Duration(milliseconds: 200),
                              child: Icon(
                                Icons.keyboard_arrow_down,
                                size: 20,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_quickContextExpanded) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: riskFactorOptions.map((option) {
                            final isSelected = selectedRiskFactors.contains(option['id']);
                            return FilterChip(
                              label: Text(option['label']),
                              selected: isSelected,
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    selectedRiskFactors.add(option['id']);
                                  } else {
                                    selectedRiskFactors.remove(option['id']);
                                  }
                                });
                              },
                              selectedColor: const Color(0xFF009688).withOpacity(0.2),
                              checkmarkColor: const Color(0xFF009688),
                              labelStyle: const TextStyle(fontSize: 13),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                
                // Text Input Section
                Container(
                  padding: const EdgeInsets.all(20.0),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAFAFA),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: const Color(0xFF80CBC4), width: 1.5),
                          ),
                          child: TextField(
                            controller: _inputController,
                            style: const TextStyle(fontSize: 15),
                            decoration: const InputDecoration(
                              hintText: 'Describe your symptoms...',
                              hintStyle: TextStyle(color: Color(0xFF9E9E9E)),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                            ),
                            onSubmitted: (_) => handleUserInput(),
                            enabled: !isLoading,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Mic button
                      GestureDetector(
                        onTap: isLoading ? null : (_isListening ? _stopListening : _startListening),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _isListening ? Colors.red : Colors.grey[400],
                            borderRadius: const BorderRadius.all(Radius.circular(28)),
                          ),
                          child: Icon(
                            _isListening ? Icons.mic : Icons.mic_none,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Send button
                      GestureDetector(
                        onTap: isLoading ? null : handleUserInput,
                        child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: isLoading
                              ? null
                              : const LinearGradient(
                                  colors: [Color(0xFF009688), Color(0xFF4DB6AC)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                          color: isLoading ? Colors.grey : null,
                          borderRadius: const BorderRadius.all(Radius.circular(28)),
                        ),
                        child: const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // AI Disclaimer
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              'AI diagnosis can make mistakes',
              style: TextStyle(
                fontSize: 11,
                color: Colors.black,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
