import 'package:flutter/material.dart';
import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:fl_chart/fl_chart.dart';
import 'package:image_picker/image_picker.dart';
import '../services/graph_service.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';
import '../widgets/loading_dialog.dart';

const String? kBackendDeviceIp = '192.168.1.2';

class LabAnalysisScreen extends StatefulWidget {
  const LabAnalysisScreen({super.key});

  @override
  State<LabAnalysisScreen> createState() => _LabAnalysisScreenState();
}

class _LabAnalysisScreenState extends State<LabAnalysisScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  List<double> _hemoglobinValues = [];
  List<double> _bloodSugarValues = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    // Simulate network/processing delay
    await Future.delayed(const Duration(seconds: 1));
    
    final hemoData = await GraphService.getSeries('Hemoglobin');
    final sugarData = await GraphService.getSeries('Blood Sugar');

    if (mounted) {
      setState(() {
        _hemoglobinValues = hemoData.map((e) => (e['value'] as num).toDouble()).toList();
        _bloodSugarValues = sugarData.map((e) => (e['value'] as num).toDouble()).toList();
        _loading = false;
      });
    }
  }

  Future<void> _processLabReport() async {
    final ImagePicker picker = ImagePicker();
    // Show option to choose Camera or Gallery
    final XFile? image = await showModalBottomSheet<XFile?>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Camera'),
              onTap: () async {
                final img = await picker.pickImage(source: ImageSource.camera);
                Navigator.pop(context, img);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () async {
                final img = await picker.pickImage(source: ImageSource.gallery);
                Navigator.pop(context, img);
              },
            ),
          ],
        ),
      ),
    );

    if (image != null) {
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const LoadingDialog(),
      );

      try {
        final ocrService = OcrService();
        final String extractedText = await ocrService.processImage(image.path);
        ocrService.dispose();

        if (mounted) {
           // Show updating status
           ScaffoldMessenger.of(context).showSnackBar(
             const SnackBar(content: Text('Text extracted. Sending to AI Analysis...')),
           );
        }
        
        debugPrint("--------------------------------------------------");
        debugPrint("EXTRACTED TEXT FROM IMAGE:");
        debugPrint(extractedText);
        debugPrint("--------------------------------------------------");

        // Send to backend
        const String backendUrl = 'https://deployment-test2-sb4o.onrender.com/analyze-lab-report';

        debugPrint("Sending request to: $backendUrl");

        final response = await http.post(
          Uri.parse(backendUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'text': extractedText}),
        );
        
        debugPrint("Response Status Code: ${response.statusCode}");
        debugPrint("Response Body: ${response.body}");

        if (mounted) {
          Navigator.pop(context); // Close loading
          
          if (response.statusCode == 200) {
              final data = jsonDecode(response.body);
              final resultStr = data['result'];
              
              debugPrint("--- GROQ ANALYSIS RESULT ---");
              debugPrint(resultStr);
              debugPrint("----------------------------");

              List<dynamic> parsedResults = [];
              try {
                parsedResults = jsonDecode(resultStr);
              } catch (e) {
                debugPrint("Error parsing JSON array from Groq: $e");
              }

              // Update Graphs if matches found
              int addedCount = 0;
              for (var item in parsedResults) {
                final String testName = item['test']?.toString().toUpperCase() ?? "";
                final String valStr = item['value']?.toString() ?? "0";
                final double? val = double.tryParse(valStr);

                if (val != null) {
                   if (testName.contains("HEMOGLOBIN")) {
                     await GraphService.addSample('Hemoglobin', value: val);
                     addedCount++;
                   } else if (testName.contains("GLUCOSE") || testName.contains("SUGAR")) {
                     await GraphService.addSample('Blood Sugar', value: val);
                     addedCount++;
                   }
                }
              }

              if (addedCount > 0) {
                await _loadData(); // Refresh graphs
              }

              // Show result dialog
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                    title: const Text("Analysis Result"),
                    content: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (addedCount > 0) 
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                "✅ Added $addedCount new data point(s) to your health graph!",
                                style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                              ),
                            ),
                          const Text("Extracted Data:", style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          ...parsedResults.map((e) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(child: Text("${e['test']}:", style: const TextStyle(fontWeight: FontWeight.w600))),
                                Text("${e['value']} ${e['units']}"),
                                const SizedBox(width: 8),
                                _buildStatusBadge(e['status']),
                              ],
                            ),
                          )).toList(),
                          if (parsedResults.isEmpty) Text(resultStr),
                        ],
                      ),
                    ),
                    actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text("Close"),
                        )
                    ],
                ),
              );
          } else {
             debugPrint("Backend Error: ${response.body}");
             ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Backend Error: ${response.statusCode}')),
             );
          }
        }
      } catch (e) {
        if (mounted) {
          Navigator.pop(context); // Close loading
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error extracting data: $e')),
          );
        }
      }
    }
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Lab Analysis", style: TextStyle(color: Colors.white)),
        backgroundColor: AppTheme.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(text: "Hemoglobin"),
            Tab(text: "Blood Sugar"),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildGraphView("Hemoglobin", _hemoglobinValues, Colors.redAccent),
                _buildGraphView("Blood Sugar", _bloodSugarValues, Colors.blueAccent),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _processLabReport,
        label: const Text("Scan Report"),
        icon: const Icon(Icons.document_scanner),
        backgroundColor: Colors.orange,
      ),
    );
  }

  Widget _buildGraphView(String title, List<double> values, Color color) {
    if (values.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.query_stats, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              "No $title data yet",
              style: TextStyle(color: Colors.grey[600], fontSize: 16),
            ),
            const SizedBox(height: 8),
            const Text(
              "Tap 'Analyze New Report' to start",
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "$title Trends",
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            "Latest Value: ${values.last.toStringAsFixed(1)}",
            style: TextStyle(fontSize: 16, color: Colors.grey[700]),
          ),
          const SizedBox(height: 40),
          Expanded(
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: const Color(0xff37434d), width: 1),
                ),
                minX: 0,
                maxX: (values.length - 1).toDouble(),
                minY: (values.reduce((a, b) => a < b ? a : b) * 0.8),
                maxY: (values.reduce((a, b) => a > b ? a : b) * 1.2),
                lineBarsData: [
                  LineChartBarData(
                    spots: values.asMap().entries.map((e) {
                      return FlSpot(e.key.toDouble(), e.value);
                    }).toList(),
                    isCurved: true,
                    color: color,
                    barWidth: 4,
                    isStrokeCapRound: true,
                    dotData: FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: color.withOpacity(0.2),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 80), // Space for FAB
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String? status) {
    Color color = Colors.grey;
    if (status != null) {
      if (status.toLowerCase().contains("high")) color = Colors.red;
      else if (status.toLowerCase().contains("low")) color = Colors.orange;
      else if (status.toLowerCase().contains("normal")) color = Colors.green;
    }
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        status ?? "Unknown",
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }
}
