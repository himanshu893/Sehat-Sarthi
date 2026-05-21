const express = require('express');
const cors = require('cors');
const axios = require('axios');
require('dotenv').config();

const app = express();
const PORT = 3000;

// Middleware
app.use(cors());
app.use(express.json());

// Infermedica API Configuration
const INFERMEDICA_API_BASE = 'https://api.infermedica.com/v3';
const INFERMEDICA_APP_ID = process.env.INFERMEDICA_APP_ID;
const INFERMEDICA_APP_KEY = process.env.INFERMEDICA_APP_KEY;

// Session storage (in-memory for simplicity - use Redis/DB for production)
const sessions = new Map();

// Question threshold configuration
const MIN_QUESTIONS = 10;
const MAX_QUESTIONS = 15;

// Helper function to create Infermedica API headers
function getInfermedicaHeaders() {
    return {
        'App-Id': INFERMEDICA_APP_ID,
        'App-Key': INFERMEDICA_APP_KEY,
        'Content-Type': 'application/json',
        'Model': 'infermedica-en'
    };
}

// Health check endpoint
app.get('/', (req, res) => {
    res.json({
        status: '🚀 Bridge active',
        message: 'Infermedica backend is running',
        configured: !!(INFERMEDICA_APP_ID && INFERMEDICA_APP_KEY)
    });
});

// Main triage endpoint
app.post('/triage', async (req, res) => {
    try {
        const { message, sessionId, patientData } = req.body;

        if (!message) {
            return res.status(400).json({ error: 'Message is required' });
        }

        if (!INFERMEDICA_APP_ID || !INFERMEDICA_APP_KEY) {
            return res.status(500).json({
                error: 'Infermedica API credentials not configured',
                hint: 'Please set INFERMEDICA_APP_ID and INFERMEDICA_APP_KEY in .env file'
            });
        }

        console.log(`📝 Received message: "${message}" (Session: ${sessionId || 'new'})`);

        // Get or create session
        let session = sessions.get(sessionId) || {
            id: sessionId || `session_${Date.now()}`,
            evidence: [],
            questionCount: 0,
            patientData: patientData || null,
            stage: 'initial' // initial, collecting_demographics, interviewing, completed
        };

        // Stage 1: Collect patient demographics if not provided
        if (!session.patientData || !session.patientData.age || !session.patientData.sex) {
            // Try to extract age/sex from message
            const ageMatch = message.match(/\b(\d{1,3})\s*(?:years?|yrs?|y\.?o\.?)\b/i) || message.match(/\bage:?\s*(\d{1,3})\b/i);
            const maleMatch = message.match(/\b(male|man|boy|m)\b/i);
            const femaleMatch = message.match(/\b(female|woman|girl|f)\b/i);

            if (!session.patientData) {
                session.patientData = {};
            }

            if (ageMatch && !session.patientData.age) {
                session.patientData.age = parseInt(ageMatch[1]);
                console.log(`✓ Extracted age: ${session.patientData.age}`);
            }

            if ((maleMatch || femaleMatch) && !session.patientData.sex) {
                session.patientData.sex = maleMatch ? 'male' : 'female';
                console.log(`✓ Extracted sex: ${session.patientData.sex}`);
            }

            // If still missing demographics, ask for them
            if (!session.patientData.age) {
                sessions.set(session.id, session);
                return res.json({
                    type: 'question',
                    sessionId: session.id,
                    content: 'To help with diagnosis, I need some information. How old are you?',
                    questionNumber: 0,
                    totalQuestions: MAX_QUESTIONS,
                    stage: 'collecting_demographics'
                });
            }

            if (!session.patientData.sex) {
                sessions.set(session.id, session);
                return res.json({
                    type: 'question',
                    sessionId: session.id,
                    content: 'What is your biological sex? (male/female)',
                    questionNumber: 0,
                    totalQuestions: MAX_QUESTIONS,
                    stage: 'collecting_demographics'
                });
            }
        }

        session.stage = 'interviewing';

        // Stage 2: Parse initial symptoms or process answer
        if (session.evidence.length === 0 && session.questionCount === 0) {
            // This is the initial complaint - parse it
            console.log('🔍 Parsing initial symptoms...');

            try {
                const parseResponse = await axios.post(
                    `${INFERMEDICA_API_BASE}/parse`,
                    {
                        text: message,
                        age: { value: session.patientData.age },
                        sex: session.patientData.sex
                    },
                    { headers: getInfermedicaHeaders() }
                );

                console.log('✓ Parse response:', JSON.stringify(parseResponse.data, null, 2));

                // Add parsed mentions to evidence
                if (parseResponse.data.mentions && parseResponse.data.mentions.length > 0) {
                    for (const mention of parseResponse.data.mentions) {
                        session.evidence.push({
                            id: mention.id,
                            choice_id: mention.choice_id || 'present',
                            source: 'initial'
                        });
                    }
                    console.log(`✓ Added ${parseResponse.data.mentions.length} symptoms to evidence`);
                }
            } catch (parseError) {
                console.error('⚠ Parse error:', parseError.response?.data || parseError.message);
                // Continue anyway with empty evidence
            }
        }

        // Stage 3: Call diagnosis endpoint
        console.log('🧠 Calling Infermedica diagnosis endpoint...');
        console.log(`   Evidence count: ${session.evidence.length}`);
        console.log(`   Question count: ${session.questionCount}`);

        const diagnosisPayload = {
            sex: session.patientData.sex,
            age: { value: session.patientData.age },
            evidence: session.evidence,
            extras: {
                enable_triage_5: true
            }
        };

        // Check if we should stop (reached question threshold)
        const shouldStop = session.questionCount >= MIN_QUESTIONS;
        if (shouldStop) {
            console.log(`✓ Reached question threshold (${session.questionCount}/${MIN_QUESTIONS}). Requesting final diagnosis.`);
        }

        const diagnosisResponse = await axios.post(
            `${INFERMEDICA_API_BASE}/diagnosis`,
            diagnosisPayload,
            { headers: getInfermedicaHeaders() }
        );

        console.log('✓ Diagnosis response received');

        // Check if we have a question to ask
        if (!shouldStop && diagnosisResponse.data.question && session.questionCount < MAX_QUESTIONS) {
            const question = diagnosisResponse.data.question;
            session.questionCount++;

            // Store current question in session for processing answer later
            session.currentQuestion = question;
            sessions.set(session.id, session);

            console.log(`❓ Asking question ${session.questionCount}: ${question.text}`);

            return res.json({
                type: 'question',
                sessionId: session.id,
                content: question.text,
                questionType: question.type,
                items: question.items, // For group_single/group_multiple questions
                questionNumber: session.questionCount,
                totalQuestions: MAX_QUESTIONS,
                stage: 'interviewing'
            });
        }

        // Stage 4: Provide final diagnosis
        console.log('📊 Providing final diagnosis...');

        const conditions = diagnosisResponse.data.conditions || [];
        const triage = diagnosisResponse.data.triage_level || 'unknown';

        let diagnosisText = `📋 **Diagnosis Report** (Based on ${session.questionCount} questions)\n\n`;

        if (conditions.length > 0) {
            diagnosisText += `🔍 **Most Probable Conditions:**\n\n`;
            conditions.slice(0, 5).forEach((condition, index) => {
                const probability = (condition.probability * 100).toFixed(1);
                diagnosisText += `${index + 1}. ${condition.common_name || condition.name} (${probability}% probability)\n`;
            });
        } else {
            diagnosisText += `⚠ Unable to determine a specific diagnosis based on the provided information.\n`;
        }

        diagnosisText += `\n🚨 **Triage Level:** ${triage.toUpperCase()}\n`;
        diagnosisText += `\n⚕ **Important:** This is an AI-based assessment and should not replace professional medical advice. Please consult a healthcare provider for proper diagnosis and treatment.`;

        // Clear session after diagnosis
        sessions.delete(session.id);
        console.log(`✓ Session ${session.id} completed and cleared`);

        return res.json({
            type: 'diagnosis',
            sessionId: session.id,
            content: diagnosisText,
            conditions: conditions.slice(0, 5),
            triageLevel: triage,
            questionCount: session.questionCount,
            stage: 'completed'
        });

    } catch (error) {
        console.error('❌ Error:', error.message);
        if (error.response) {
            console.error('API Error Response:', JSON.stringify(error.response.data, null, 2));
            console.error('Status:', error.response.status);
        }
        console.error('Stack:', error.stack);

        res.status(500).json({
            error: 'Failed to get diagnosis from Infermedica',
            details: error.message,
            apiError: error.response?.data,
            hint: 'Check that Infermedica API credentials are valid and you have API quota remaining'
        });
    }
});

// Handle question answers
app.post('/answer', async (req, res) => {
    try {
        const { sessionId, answer } = req.body;

        if (!sessionId || answer === undefined) {
            return res.status(400).json({ error: 'SessionId and answer are required' });
        }

        const session = sessions.get(sessionId);
        if (!session || !session.currentQuestion) {
            return res.status(400).json({ error: 'Invalid session or no active question' });
        }

        console.log(`💬 Processing answer for session ${sessionId}: "${answer}"`);

        // Convert answer to evidence
        const question = session.currentQuestion;
        let evidence = [];

        if (question.type === 'single') {
            // Yes/No/Unknown question
            const choice = answer.toLowerCase();
            if (['yes', 'y', 'present'].includes(choice)) {
                evidence.push({ id: question.items[0].id, choice_id: 'present' });
            } else if (['no', 'n', 'absent'].includes(choice)) {
                evidence.push({ id: question.items[0].id, choice_id: 'absent' });
            } else {
                evidence.push({ id: question.items[0].id, choice_id: 'unknown' });
            }
        } else if (question.type === 'group_single') {
            // Multiple choice - single answer
            // Answer should be item id or index
            const selectedItem = question.items.find(item =>
                item.id === answer || item.name.toLowerCase() === answer.toLowerCase()
            );
            if (selectedItem) {
                evidence.push({ id: selectedItem.id, choice_id: 'present' });
            }
        }

        // Add evidence to session
        session.evidence.push(...evidence);
        delete session.currentQuestion; // Clear current question
        sessions.set(sessionId, session);

        console.log(`✓ Evidence updated. Total evidence: ${session.evidence.length}`);

        res.json({ success: true, message: 'Answer recorded' });

    } catch (error) {
        console.error('❌ Error processing answer:', error.message);
        res.status(500).json({ error: 'Failed to process answer', details: error.message });
    }
});

// Start the server
app.listen(PORT, '0.0.0.0', () => {
    console.log('🚀 Bridge active');
    console.log(`📡 Server running on:`);
    console.log(`   - Local:   http://localhost:${PORT}`);
    console.log(`   - Network: http://192.168.1.7:${PORT} (use this for WiFi devices)`);
    console.log(`   - Emulator: http://10.0.2.2:${PORT} (Android emulator)`);
    console.log(`🏥 Ready to connect Flutter app to Infermedica`);
    console.log(`\n📋 Configuration:`);
    console.log(`   API Configured: ${!!(INFERMEDICA_APP_ID && INFERMEDICA_APP_KEY)}`);
    if (!INFERMEDICA_APP_ID || !INFERMEDICA_APP_KEY) {
        console.log(`   ⚠ WARNING: Infermedica API credentials not set!`);
        console.log(`   Please create a .env file with INFERMEDICA_APP_ID and INFERMEDICA_APP_KEY`);
    }
});
