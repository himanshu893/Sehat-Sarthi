# 🏥 Infermedica Chatbot - Quick Start

## What Changed?
✅ Removed MedGemma completely  
✅ Removed backend server (no more `node server.js` needed!)  
✅ Integrated Infermedica API directly in Flutter  
✅ Added 10-15 question diagnostic flow  
✅ Shows progress bar and question counter  

## Setup (2 Minutes)

### 1. Get API Keys (Free)
Sign up at: https://developer.infermedica.com/

Copy your:
- **App-Id**
- **App-Key**

### 2. Add Keys to Code
Edit `lib/services/ai_service.dart` (lines 7-8):

```dart
static const String _infermedicaAppId = 'paste_your_app_id_here';
static const String _infermedicaAppKey = 'paste_your_app_key_here';
```

### 3. Run!
```bash
flutter run
```

That's it! ✨

## How to Use

1. Open chatbot in your app
2. Type symptoms (e.g., "I have fever and headache")
3. Answer 10-15 questions
4. Get diagnosis with probability scores

## Features

- 🔢 **Progress tracking**: Shows "Question 5/15"
- 📊 **Smart diagnosis**: Top 5 conditions with probabilities
- 🚨 **Triage level**: Emergency/consultation/self-care
- 📴 **Offline mode**: Falls back to TFLite when no internet

## Need Help?

See the complete guide: [walkthrough.md](file:///C:/Users/asus/.gemini/antigravity/brain/562a3f6c-9775-4a40-b8dd-afe26a453153/walkthrough.md)

**Questions?** Check the troubleshooting section in the walkthrough.

---

**Note:** Free tier = 500 calls/month (~25-30 full conversations)  
**For hackathons:** This setup is perfect! No server needed. Just run and demo.
