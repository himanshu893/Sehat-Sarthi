import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'connectivity_service.dart';
import 'tflite_service.dart';

// ⚠️ SECURITY WARNING: Never keep these keys here in a real production app.
const String infermedicaAppId = '8cf17038';
const String infermedicaAppKey = '812e80550b26ee60453ff7d2376c508b';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

const Map<String, String> kPlainSynonyms = {
  'odynophagia': 'painful swallowing',
  'pharyngeal erythema': 'red throat',
  'pharyngitis': 'sore throat',
  'cephalgia': 'headache',
  'pyrexia': 'fever',
  'dyspnea': 'shortness of breath',
  'epistaxis': 'nosebleed',
  'emesis': 'vomiting',
  'erythema': 'redness',
  'conjunctivitis': 'pink eye',
  'rhinorrhea': 'runny nose',
  'myalgia': 'muscle pain',
  'arthralgia': 'joint pain',
  'dysuria': 'painful urination',
  'hematuria': 'blood in urine',
  'melena': 'black stools',
  'otalgia': 'ear pain',
  'vertigo': 'spinning dizziness',
  'syncope': 'fainting',
  'angina': 'chest pain',
  'thoracic pain': 'chest pain',
  'palpitations': 'heart racing',
  'paresthesia': 'tingling',
  'edema': 'swelling',
  'pruritus': 'itching',
  'urticaria': 'hives',
};

String plainName(String? commonName, String? medicalName) {
  final c = (commonName ?? '').trim();
  if (c.isNotEmpty) return c;
  final m = (medicalName ?? '').trim();
  if (m.isEmpty) return '';
  final key = m.toLowerCase();
  final syn = kPlainSynonyms[key];
  if (syn != null && syn.isNotEmpty) return syn;
  final normalized = m.replaceAll('_', ' ').replaceAll('-', ' ');
  return normalized;
}

String? extractCommonName(dynamic value) {
  if (value == null) return null;
  if (value is String) {
    final s = value.trim();
    return s.isEmpty ? null : s;
  }
  if (value is List) {
    if (value.isEmpty) return null;
    final first = value.first;
    if (first is String) {
      final s = first.trim();
      return s.isEmpty ? null : s;
    }
  }
  return null;
}

// --- 1.5 MEDICAL REASONING & MAPPING ---

class DiagnosisInfo {
  final String title;
  final Color severityColor;
  final String advice;
  DiagnosisInfo({required this.title, required this.severityColor, required this.advice});
}

class DiagnosisMapper {
  static final Map<String, DiagnosisInfo> _library = {
    'Acute streptococcal pharyngitis': DiagnosisInfo(
      title: 'Throat Infection (Strep)',
      severityColor: Colors.orange,
      advice: 'Please visit a clinic for a rapid strep test. Antibiotics may be needed.',
    ),
    'Common cold': DiagnosisInfo(
      title: 'Common Cold',
      severityColor: Colors.green,
      advice: 'Rest, drink plenty of fluids, and monitor your symptoms. It should pass in a few days.',
    ),
    'Influenza': DiagnosisInfo(
      title: 'Flu',
      severityColor: Colors.orange,
      advice: 'Isolate yourself, stay hydrated, and rest. Seek care if breathing becomes difficult.',
    ),
    'COVID-19': DiagnosisInfo(
      title: 'COVID-19',
      severityColor: Colors.orange,
      advice: 'Isolate immediately. Monitor oxygen levels if possible. Seek help if breathless.',
    ),
    'Migraine': DiagnosisInfo(
      title: 'Migraine',
      severityColor: Colors.yellow,
      advice: 'Rest in a dark, quiet room. Over-the-counter pain relief may help.',
    ),
    'Tension-type headache': DiagnosisInfo(
      title: 'Tension Headache',
      severityColor: Colors.green,
      advice: 'Try relaxation techniques, massage, or OTC pain relievers.',
    ),
    'Gastroenteritis': DiagnosisInfo(
      title: 'Stomach Flu',
      severityColor: Colors.yellow,
      advice: 'Stay hydrated. Eat bland foods. See a doctor if you can\'t keep fluids down.',
    ),
    'Pneumonia': DiagnosisInfo(
      title: 'Pneumonia',
      severityColor: Colors.red,
      advice: 'This is a serious condition. Please go to the ER or see a doctor immediately.',
    ),
  };

  static DiagnosisInfo map(String rawName) {
    return _library[rawName] ?? DiagnosisInfo(
      title: rawName,
      severityColor: Colors.grey,
      advice: 'Please consult a healthcare professional for a precise diagnosis and treatment plan.',
    );
  }
  
  static String severityLabel(Color color) {
    if (color == Colors.red) return 'Critical';
    if (color == Colors.orange) return 'High';
    if (color == Colors.yellow) return 'Moderate';
    if (color == Colors.green) return 'Low';
    return 'Unknown';
  }
}

// --- 1.6 MEDICAL REASONING ENGINE ---

class MedicalReasoningEngine {
  // List of conditions we consider "Severe" or "Red Flags"
  // If these are in the list, we want to make sure they aren't buried by a mild cold.
  static const Set<String> _severeConditions = {
    'Meningitis',
    'Myocardial infarction', // Heart attack
    'Stroke',
    'Anaphylaxis',
    'Appendicitis',
    'Pneumonia',
    'Sepsis',
    'Pulmonary embolism',
  };

  // Main processing function
  static List<Map<String, dynamic>> process(List<dynamic> rawConditions) {
    final List<Map<String, dynamic>> processed = [];

    for (var c in rawConditions) {
      final item = Map<String, dynamic>.from(c as Map);
      final name = item['name'] as String;
      double probability = (item['probability'] as num).toDouble();

      bool isSevere = _severeConditions.contains(name);


      
      if (!isSevere) {
        probability = probability * 0.8; // Penalize mild
      } else {
        probability = probability * 1.2; // Boost severe
      }

      // Cap probability at 1.0
      if (probability > 1.0) probability = 1.0;

      item['probability'] = probability;
      processed.add(item);
    }

    // Re-sort based on new probabilities
    processed.sort((a, b) => b['probability'].compareTo(a['probability']));

    return processed;
  }
}

// --- 1. API HELPER CLASS ---
class InfermedicaApi {
  final String appId;
  final String appKey;

  InfermedicaApi({required this.appId, required this.appKey});

  Map<String, String> get _headers => {
        'App-Id': appId,
        'App-Key': appKey,
        'Content-Type': 'application/json',
      };

  Future<Map<String, dynamic>> parse({required String text, required int age}) async {
    final url = Uri.parse('https://api.infermedica.com/v3/parse');
    final body = jsonEncode({
      'text': text,
      'age': {'value': age},
    });
    final res = await http.post(url, headers: _headers, body: body);
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Parse failed: ${res.statusCode}');
  }

  Future<Map<String, dynamic>> diagnosis({
    required String sex,
    required int age,
    required List<Map<String, dynamic>> evidence,
  }) async {
    final url = Uri.parse('https://api.infermedica.com/v3/diagnosis');
    final body = jsonEncode({
      'sex': sex,
      'age': {'value': age},
      'evidence': evidence,
    });
    final res = await http.post(url, headers: _headers, body: body);
    if (res.statusCode == 200) {
      return jsonDecode(res.body) as Map<String, dynamic>;
    }
    throw Exception('Diagnosis failed: ${res.statusCode}');
  }
}

// --- 2. DATA MODEL ---
class ChatMessage {
  final String sender; // 'user' or 'bot'
  final String text;
  ChatMessage(this.sender, this.text);
}

// --- 3. CERTIFICATE PATCH ---
class MyHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return super.createHttpClient(context)
      ..badCertificateCallback = (X509Certificate cert, String host, int port) => true;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = MyHttpOverrides();
  ConnectivityService().initialize();
  await TFLiteService().loadModel();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      title: 'DeepBlue Dr.',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        appBarTheme: const AppBarTheme(
          foregroundColor: Colors.white,
          backgroundColor: Colors.teal,
        ),
      ),
      home: const MyHomePage(title: 'DeepBlue AI Doctor'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});
  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  
  final api = InfermedicaApi(appId: infermedicaAppId, appKey: infermedicaAppKey);

  final List<ChatMessage> messages = [];
  final List<Map<String, dynamic>> evidence = [];
  int questionCount = 0;

  String sex = 'male';
  int age = 30;

  bool isRunning = false;
  bool isLoading = false;
  final Set<String> selectedRisks = {};

  Widget _buildRiskChip(String id, String label) {
    final selected = selectedRisks.contains(id);
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (val) {
          setState(() {
            if (val) {
              selectedRisks.add(id);
            } else {
              selectedRisks.remove(id);
            }
          });
        },
        selectedColor: Colors.teal[100],
        checkmarkColor: Colors.teal,
      ),
    );
  }

  // --- QUESTION STATE VARIABLES ---
  String? currentQuestionText;
  String currentQuestionType = 'group_multiple'; // Stores if it's single/multiple choice
  List<Map<String, String>> currentItems = [];
  int currentItemIndex = 0;
  String userLangCode = 'en';
  LanguageIdentifier? _languageIdentifier;
  OnDeviceTranslator? _inToEn;
  OnDeviceTranslator? _enToUser;
  final OnDeviceTranslatorModelManager _modelManager = OnDeviceTranslatorModelManager();

  String _formatItemPrompt(String name) {
    final lower = name.toLowerCase();
    final isDuration = lower.contains('day') || lower.contains('week') || lower.contains('month') || lower.contains('hour') || lower.contains('<') || lower.contains('more than') || lower.contains('less than') || lower.contains('between');
    final isSeverity = lower.contains('mild') || lower.contains('moderate') || lower.contains('severe');
    if (isDuration) return 'Has this been going on for $name?';
    if (isSeverity) return 'Is it $name?';
    return 'Are you experiencing $name?';
  }

  @override
  void initState() {
    super.initState();
    
    // Check initial status
    if (!ConnectivityService().isInternetAvailable) {
       WidgetsBinding.instance.addPostFrameCallback((_) {
          scaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(
               content: Text('Offline Mode Active. Services are limited.'),
               backgroundColor: Colors.red,
               duration: Duration(seconds: 5),
            )
          );
       });
    }

    ConnectivityService().connectionStatusStream.listen((isAvailable) {
       if (!isAvailable) {
          scaffoldMessengerKey.currentState?.showSnackBar(
            const SnackBar(
               content: Text('Internet lost. Switching to Offline Bot.'),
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
       }
       if (mounted) setState(() {}); 
    });
  }

  @override
  void dispose() {
    _inToEn?.close();
    _enToUser?.close();
    _languageIdentifier?.close();
    _inputController.dispose();
    _scrollController.dispose();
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

  Future<void> _runOfflineDiagnosis(String text) async {
     await Future.delayed(const Duration(milliseconds: 500)); 
     final result = await TFLiteService().predict(text);
     
     setState(() {
       messages.add(ChatMessage('bot', result));
       isLoading = false;
       isRunning = false; 
     });
     _scrollToBottom();
  }

  // --- STEP 1: INITIAL PARSE ---
  Future<void> startInterview() async {
    final initText = _inputController.text.trim();
    if (initText.isEmpty) return;
    
    _inputController.clear();
    
    setState(() {
      isRunning = true;
      messages.add(ChatMessage('user', initText));
      isLoading = true;
    });
    _scrollToBottom();

    if (!ConnectivityService().isInternetAvailable) {
       scaffoldMessengerKey.currentState?.showSnackBar(
         const SnackBar(
            content: Text('No internet connection. Using offline diagnostic model.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
         )
       );
       await _runOfflineDiagnosis(initText);
       return;
    }

    try {
      await _prepareTranslation(initText);
      final englishText = userLangCode == 'en' ? initText : await _translateToEnglish(initText);
      final parseResp = await api.parse(text: englishText, age: age);
      final mentions = (parseResp['mentions'] as List?) ?? [];
      
      if (mentions.isEmpty) {
        await _bot('I didn\'t catch that. Please describe your symptoms simply (e.g. "Fever").');
        setState(() {
          isRunning = false;
          isLoading = false;
        });
        return;
      }

      evidence.clear();
      
      final List<String> extractedNames = [];

      for (var m in mentions) {
        final item = m as Map<String, dynamic>;
        final sid = (item['id'] ?? '').toString();
        final name = item['name'] ?? '';
        // Use the detected choice (present/absent) from the NLP, default to present if missing
        final choice = (item['choice_id'] ?? 'present').toString();
        
        if (name.isNotEmpty) extractedNames.add(name);
        
        evidence.add({
          'id': sid,
          'choice_id': choice,
        });
      }

      print('Extracted symptoms: ${extractedNames.join(', ')}');

      for (final rid in selectedRisks) {
        evidence.add({'id': rid, 'choice_id': 'present'});
      }

      await nextDiagnosis();

    } catch (e) {
      await _bot('Connection Error: $e');
      setState(() {
        isRunning = false;
        isLoading = false;
      });
    }
  }

  // --- STEP 2: DIAGNOSIS LOOP ---
  Future<void> nextDiagnosis() async {
    setState(() => isLoading = true);
    _scrollToBottom();

    try {
      final resp = await api.diagnosis(sex: sex, age: age, evidence: evidence);
      
      final rawConditions = (resp['conditions'] as List?) ?? [];
      
      // 1. Increment the question count
      questionCount++;
      print('Question count: $questionCount');

      // --- MEDICAL REASONING ENGINE ---
      final conditions = MedicalReasoningEngine.process(rawConditions);
      
      final shouldStopApi = resp['should_stop'] == true;
      
      // LOGIC UPDATE: CONFIDENCE & LIMITS
      bool isConfidentEnough = false;
      Map<String, dynamic>? topCondition;
      double topProb = 0.0;

      if (conditions.isNotEmpty) {
        topCondition = conditions[0];
        topProb = (topCondition['probability'] as num).toDouble();
        
        // RULE 1: Stop if confidence is very high (> 80%)
        if (topProb > 0.80) isConfidentEnough = true; 
      }

      // RULE 2: Stop if we hit the question limit (e.g., 15 questions)
      bool limitReached = questionCount >= 15;

      // CHECK ALL STOPPING CONDITIONS
      if (shouldStopApi || isConfidentEnough || limitReached) {
        if (topCondition == null) {
          await _bot('I couldn\'t determine a clear diagnosis. Please see a doctor.');
        } else {
          // Optional: Add a small note if we stopped because of the limit
          if (limitReached && !isConfidentEnough) {
             await _bot("I've asked a few questions. Based on what you've told me so far, here is the most likely cause:");
          }

          final rawName = topCondition['name'].toString();
          // Common name from API might be useful, but we prioritize DiagnosisMapper title if available
          final commonFromApi = extractCommonName(topCondition['common_name'] ?? topCondition['common_names']);
          final displayName = plainName(commonFromApi, rawName);
          
          final probStr = (topProb * 100).toStringAsFixed(1);
          
          // MAP RESULT via DiagnosisMapper
          final triage = DiagnosisMapper.map(rawName);
          final severityLabel = DiagnosisMapper.severityLabel(triage.severityColor);
          
          // Build the advice card
          final adviceCard = [
            'Result: ${triage.title} ($probStr%)',
            'Severity: $severityLabel',
            '',
            'Advice:',
            triage.advice,
          ].join('\n');
          
          await _bot(adviceCard);
        }
        setState(() {
          currentQuestionText = null;
          currentItems = [];
          isRunning = false;
          isLoading = false;
          questionCount = 0; // Reset count for next time
        });
        return;
      }

      final q = resp['question'] as Map<String, dynamic>;
      currentQuestionText = (q['text'] ?? '').toString();
      
      // LOGIC FIX 2: CAPTURE THE QUESTION TYPE
      currentQuestionType = (q['type'] ?? 'group_multiple').toString();

      final items = (q['items'] as List?) ?? [];
      
      currentItems = items.map((raw) {
        final it = raw as Map<String, dynamic>;
        return {
          'id': (it['id'] ?? '').toString(),
          'name': plainName(extractCommonName(it['common_name'] ?? it['common_names']), it['name']?.toString()),
        };
      }).toList();
      
      currentItemIndex = 0;

      if (currentItems.isNotEmpty) {
        final prompt = currentItems[currentItemIndex]['name'] ?? '';
        if ((currentQuestionText ?? '').isNotEmpty) {
          await _bot(currentQuestionText!);
        }
        await _bot(_formatItemPrompt(prompt));
      } else {
        await _bot(currentQuestionText ?? '');
      }

      setState(() => isLoading = false);

    } catch (e) {
      await _bot('Error: $e');
      setState(() {
        isLoading = false;
        isRunning = false;
      });
    }
  }

  // --- STEP 3: ANSWER HANDLING ---
  Future<void> answer(String choiceId) async {
    if (currentItems.isEmpty || currentItemIndex >= currentItems.length) return;

    final item = currentItems[currentItemIndex];
    evidence.add({'id': item['id']!, 'choice_id': choiceId});

    final label = choiceId == 'present' ? 'Yes' : choiceId == 'absent' ? 'No' : 'Not sure';
    messages.add(ChatMessage('user', label));
    
    // LOGIC FIX 5: SMART SKIPPING
    // If the question type is "single" (like duration: <3 days, 3-7 days...)
    // AND the user said "YES" ('present') to one option,
    // we SKIP the rest of the options in this group.
    if (choiceId == 'present' && (currentQuestionType == 'single' || currentQuestionType == 'group_single')) {
       currentItemIndex = currentItems.length; // Force loop to finish immediately
    } else {
       currentItemIndex += 1;
    }

    if (currentItemIndex < currentItems.length) {
      final nextPrompt = currentItems[currentItemIndex]['name'] ?? '';
      await _bot(_formatItemPrompt(nextPrompt));
      setState(() {}); 
      return;
    }

    // Go back to API for new questions
    await nextDiagnosis();
  }

  Future<void> _prepareTranslation(String sampleText) async {
    _languageIdentifier ??= LanguageIdentifier(confidenceThreshold: 0.5);
    final code = await _languageIdentifier!.identifyLanguage(sampleText);
    userLangCode = (code == 'und' || code.isEmpty) ? 'en' : code;
    if (userLangCode == 'en') {
      _inToEn?.close();
      _enToUser?.close();
      _inToEn = null;
      _enToUser = null;
      return;
    }
    final src = _mapLang(userLangCode);
    final dst = TranslateLanguage.english;
    _inToEn?.close();
    _enToUser?.close();
    _inToEn = OnDeviceTranslator(sourceLanguage: src, targetLanguage: dst);
    _enToUser = OnDeviceTranslator(sourceLanguage: dst, targetLanguage: src);
    await _modelManager.downloadModel(src.bcpCode);
    await _modelManager.downloadModel(dst.bcpCode);
  }

  Future<String> _translateToEnglish(String text) async {
    if (userLangCode == 'en' || _inToEn == null) return text;
    return await _inToEn!.translateText(text);
  }

  Future<String> _translateToUser(String text) async {
    if (userLangCode == 'en' || _enToUser == null) return text;
    return await _enToUser!.translateText(text);
  }

  Future<void> _bot(String englishText) async {
    final out = await _translateToUser(englishText);
    setState(() {
      messages.add(ChatMessage('bot', out));
    });
    _scrollToBottom();
  }

  TranslateLanguage _mapLang(String code) {
    switch (code) {
      case 'hi': return TranslateLanguage.hindi;
      case 'mr': return TranslateLanguage.marathi;
      case 'ur': return TranslateLanguage.urdu;
      case 'ar': return TranslateLanguage.arabic;
      case 'bn': return TranslateLanguage.bengali;
      case 'ta': return TranslateLanguage.tamil;
      case 'te': return TranslateLanguage.telugu;
      // Unsupported or unavailable codes default to English
      case 'es': return TranslateLanguage.spanish;
      case 'fr': return TranslateLanguage.french;
      case 'de': return TranslateLanguage.german;
      case 'it': return TranslateLanguage.italian;
      case 'pt': return TranslateLanguage.portuguese;
      case 'ru': return TranslateLanguage.russian;
      case 'zh': return TranslateLanguage.chinese;
      case 'ja': return TranslateLanguage.japanese;
      case 'ko': return TranslateLanguage.korean;
      case 'tr': return TranslateLanguage.turkish;
      case 'id': return TranslateLanguage.indonesian;
      case 'vi': return TranslateLanguage.vietnamese;
      default: return TranslateLanguage.english;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                messages.clear();
                evidence.clear();
                selectedRisks.clear();
                isRunning = false;
                _inputController.clear();
              });
            },
          )
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: messages.length + (isLoading ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == messages.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12.0),
                    child: Align(
                      alignment: Alignment.centerLeft, 
                      child: CircularProgressIndicator(strokeWidth: 2)
                    ),
                  ); 
                }
                
                final m = messages[index];
                final isUser = m.sender == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: BoxDecoration(
                      color: isUser
                          ? Colors.teal[100]
                          : Colors.grey[200],
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(12),
                        topRight: const Radius.circular(12),
                        bottomLeft: isUser ? const Radius.circular(12) : Radius.zero,
                        bottomRight: isUser ? Radius.zero : const Radius.circular(12),
                      ),
                    ),
                    child: Text(m.text, style: const TextStyle(fontSize: 16)),
                  ),
                );
              },
            ),
          ),
          
          // INPUT AREA
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.white,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isRunning) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildRiskChip('p_429', 'Mosquito Bite'),
                        _buildRiskChip('p_236', 'Has Traveled'),
                        _buildRiskChip('p_8', 'Diabetic'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                !isRunning
                    ? Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _inputController,
                              decoration: const InputDecoration(
                                hintText: 'Describe symptoms (e.g. "Fever")',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FloatingActionButton(
                            backgroundColor: Colors.teal,
                            onPressed: isLoading ? null : startInterview,
                            child: const Icon(Icons.send, color: Colors.white),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _buildAnswerBtn('Yes', 'present', Colors.green),
                          _buildAnswerBtn('No', 'absent', Colors.redAccent),
                          _buildAnswerBtn('Not sure', 'unknown', Colors.grey),
                        ],
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerBtn(String label, String id, Color color) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          onPressed: isLoading ? null : () => answer(id),
          child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }
}
