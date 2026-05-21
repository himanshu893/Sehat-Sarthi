import os
from flask import Flask, request, jsonify
from groq import Groq

app = Flask(__name__)

# --- CONFIGURATION ---
GROQ_API_KEY = os.getenv("GROQ_API_KEY")  # Set this in your environment or .env file
groq_client = Groq(api_key=GROQ_API_KEY)

@app.after_request
def add_cors(resp):
    resp.headers["Access-Control-Allow-Origin"] = "*"
    resp.headers["Access-Control-Allow-Headers"] = "Content-Type"
    resp.headers["Access-Control-Allow-Methods"] = "POST, GET, OPTIONS"
    return resp

@app.route("/", methods=["GET"])
def root():
    return jsonify({"status": "online", "service": "DeepBlue Lab Analysis"})

@app.route("/analyze-lab-report", methods=["POST"])
def analyze_lab_report():
    print("--- Analyze Lab Report Request Received ---")
    
    body = request.get_json(silent=True) or {}
    text = body.get("text", "")

    if not text:
        return jsonify({"error": "No text provided"}), 400

    try:
        completion = groq_client.chat.completions.create(
            model="llama-3.3-70b-versatile",
            messages=[
                {
                    "role": "system",
                    "content": "You are a medical lab report analyzer. Extract test names, numerical values, units, and status (Normal/High/Low) from the text. Return ONLY a valid JSON list. Example: [{\"test\": \"HEMOGLOBIN\", \"value\": \"13.5\", \"units\": \"g/dL\", \"status\": \"Normal\"}]."
                },
                {
                    "role": "user",
                    "content": text
                }
            ],
            temperature=0,
            max_tokens=1024,
        )
        
        result = completion.choices[0].message.content
        return jsonify({"result": result})
        
    except Exception as e:
        print(f"Error calling Groq: {str(e)}")
        return jsonify({"error": str(e)}), 500

# Alias for compatibility
@app.route("/analyze", methods=["POST"])
def analyze_alias():
    return analyze_lab_report()

if __name__ == "__main__":
    port = int(os.environ.get('PORT', 5000))
    app.run(host="0.0.0.0", port=port)