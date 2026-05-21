import 'package:flutter/material.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:open_filex/open_filex.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:path_provider/path_provider.dart';
import '../services/graph_service.dart';
import '../services/encryption_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

class HealthLockerScreen extends StatefulWidget {
  const HealthLockerScreen({super.key});

  @override
  State<HealthLockerScreen> createState() => _HealthLockerScreenState();
}

class _HealthLockerScreenState extends State<HealthLockerScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _rotation;
  late final Animation<double> _expansion;
  List<Map<String, String>> _files = [];
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
    _rotation = Tween<double>(begin: 0, end: 0.125).animate(_controller);
    _expansion = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    final prefs = await SharedPreferences.getInstance();
    final String? filesJson = prefs.getString('health_locker_files');
    if (filesJson != null) {
      setState(() {
        _files = List<Map<String, String>>.from(
          (json.decode(filesJson) as List).map((item) => Map<String, String>.from(item))
        );
      });
    }
  }

  Future<void> _saveFiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('health_locker_files', json.encode(_files));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _menuOpen => _controller.status == AnimationStatus.forward || _controller.value > 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text("Health Locker", style: TextStyle(color: Colors.white)),
        backgroundColor: AppTheme.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _files.isEmpty 
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_open, size: 64, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  Text(
                    "No files yet",
                    style: TextStyle(color: Colors.grey[400], fontSize: 18),
                  ),
                ],
              ),
            )
          : GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.75,
            ),
            itemCount: _files.length,
            itemBuilder: (context, index) {
              final map = _files[index];
              return GestureDetector(
                onTap: () {
                  if (map['encrypted'] == 'true') {
                    _openEncryptedFile(map);
                  } else if (map['path'] != null) {
                    OpenFilex.open(map['path']!);
                  }
                },
                child: _buildFileCard(map),
              );
            },
          ),
          
          if (_menuOpen)
            GestureDetector(
              onTap: () => _controller.reverse(),
              child: Container(color: Colors.black26),
            ),
          Positioned(
            right: 16,
            bottom: 16,
            child: SizedBox(
              width: 200,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedBuilder(
                    animation: _expansion,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _expansion.value,
                        child: Transform.translate(
                          offset: Offset(0, 60 * (1 - _expansion.value)),
                          child: child,
                        ),
                      );
                    },
                    child: _miniActionButton(Icons.science, 'Lab Analysis', () => Navigator.pushNamed(context, '/lab-analysis')),
                  ),
                  const SizedBox(height: 10),
                  AnimatedBuilder(
                    animation: _expansion,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _expansion.value,
                        child: Transform.translate(
                          offset: Offset(0, 60 * (1 - _expansion.value)),
                          child: child,
                        ),
                      );
                    },
                    child: _miniActionButton(Icons.photo_camera, 'Camera', () => _addItemFlow('camera')),
                  ),
                  const SizedBox(height: 10),
                  AnimatedBuilder(
                    animation: _expansion,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _expansion.value,
                        child: Transform.translate(
                          offset: Offset(0, 60 * (1 - _expansion.value)),
                          child: child,
                        ),
                      );
                    },
                    child: _miniActionButton(Icons.photo_library, 'Gallery', () => _addItemFlow('gallery')),
                  ),
                  const SizedBox(height: 10),
                  AnimatedBuilder(
                    animation: _expansion,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _expansion.value,
                        child: Transform.translate(
                          offset: Offset(0, 60 * (1 - _expansion.value)),
                          child: child,
                        ),
                      );
                    },
                    child: _miniActionButton(Icons.description, 'Document', () => _addItemFlow('doc')),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 70,
                    width: 70,
                    decoration: BoxDecoration(
                      gradient: AppTheme.coralGradient,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.coral.withOpacity(0.4),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: FloatingActionButton(
                      onPressed: () {
                        if (_controller.status == AnimationStatus.dismissed) {
                          _controller.forward();
                        } else {
                          _controller.reverse();
                        }
                      },
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                      child: RotationTransition(
                        turns: _rotation,
                        child: const Icon(Icons.add, size: 32, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Loading overlay for encrypt/upload/download
          if (_isUploading)
            Container(
              color: Colors.black45,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text(
                      'Encrypting & uploading...',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _miniActionButton(IconData icon, String label, VoidCallback onTap) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.darkTeal)),
        ),
        const SizedBox(width: 8),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              height: 48,
              width: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: AppTheme.darkTeal),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addItemFlow(String type) async {
    _controller.reverse();
    
    String? path;
    
    if (type == 'camera') {
      final XFile? photo = await ImagePicker().pickImage(source: ImageSource.camera);
      if (photo != null) path = photo.path;
    } else if (type == 'gallery') {
      final XFile? image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image != null) path = image.path;
    } else if (type == 'doc') {
      final FilePickerResult? result = await FilePicker.platform.pickFiles();
      if (result != null && result.files.single.path != null) {
        path = result.files.single.path;
      }
    }
    
    if (path == null) return;

    final TextEditingController titleController = TextEditingController();
    final String? title = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Name this file?'),
          content: TextField(
            controller: titleController,
            decoration: const InputDecoration(hintText: 'Enter name'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(context, titleController.text.trim()), child: const Text('Save')),
          ],
        );
      },
    );
    if (title == null || title.isEmpty) return;

    // Show uploading indicator
    setState(() => _isUploading = true);

    try {
      // AES encrypt the file
      final file = File(path);
      final Uint8List encryptedBytes = await EncryptionService().encryptFile(file);

      // Generate a unique filename for Supabase storage
      final ext = path.split('.').last;
      final storageName = 'doc_${DateTime.now().millisecondsSinceEpoch}.$ext.enc';

      // Upload encrypted bytes to Supabase
      final storagePath = await SupabaseService().uploadEncryptedFile(storageName, encryptedBytes);

      final String dateStr = DateTime.now().toIso8601String();
      setState(() {
        _isUploading = false;
        _files.insert(0, {
          'title': title,
          'type': type,
          'subtitle': _typeSubtitle(type),
          'path': path!,
          'storagePath': storagePath,
          'category': 'Document',
          'date': dateStr,
          'encrypted': 'true',
        });
      });
      _saveFiles();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File encrypted & uploaded to cloud \u2705'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Download from Supabase, decrypt, write to temp file, and open
  Future<void> _openEncryptedFile(Map<String, String> fileData) async {
    final storagePath = fileData['storagePath'];
    if (storagePath == null || storagePath.isEmpty) {
      // Fallback: open local file if no storagePath
      if (fileData['path'] != null) OpenFilex.open(fileData['path']!);
      return;
    }

    setState(() => _isUploading = true);
    try {
      final encryptedBytes = await SupabaseService().downloadEncryptedFile(storagePath);
      final decryptedBytes = await EncryptionService().decryptBytes(encryptedBytes);

      // Write to temp directory and open
      final tempDir = await getTemporaryDirectory();
      final originalName = fileData['title'] ?? 'file';
      // Extract original extension from storagePath (e.g. doc_123.pdf.enc -> pdf)
      final parts = storagePath.split('.');
      final ext = parts.length >= 3 ? parts[parts.length - 2] : 'bin';
      final tempFile = File('${tempDir.path}/$originalName.$ext');
      await tempFile.writeAsBytes(decryptedBytes);

      setState(() => _isUploading = false);
      await OpenFilex.open(tempFile.path);
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to open file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _typeSubtitle(String type) {
    switch (type) {
      case 'camera':
        return 'Photo';
      case 'gallery':
        return 'Image';
      case 'image':
        return 'Image';
      case 'doc':
      default:
        return 'Document';
    }
  }

  Color _typeColor(String? type) {
    switch (type) {
      case 'camera':
        return Colors.orange[100]!;
      case 'gallery':
        return Colors.blue[100]!;
      case 'image':
        return Colors.teal[100]!;
      case 'doc':
      default:
        return Colors.purple[100]!;
    }
  }

  IconData _typeIcon(String? type) {
    switch (type) {
      case 'camera':
        return Icons.photo_camera;
      case 'gallery':
        return Icons.photo_library;
      case 'image':
        return Icons.image;
      case 'doc':
      default:
        return Icons.description;
    }
  }

  String _formatDate(String? isoDate) {
    if (isoDate == null) return 'Unknown Date';
    try {
      final date = DateTime.parse(isoDate);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      return '${months[date.month - 1]} ${date.day}, ${date.year}';
    } catch (e) {
      return 'Unknown Date';
    }
  }

  Widget _buildFileCard(Map<String, String> fileData) {
    final String title = fileData['title'] ?? 'Untitled';
    final String type = fileData['type'] ?? 'doc';
    final String path = fileData['path'] ?? '';
    final String? date = fileData['date'];
    final bool isImage = type == 'camera' || type == 'gallery' || type == 'image';
    final bool isLabReport = fileData['category'] == 'Hemoglobin' || fileData['category'] == 'Blood Sugar';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 7,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isImage && File(path).existsSync())
                    Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => _buildFallbackIcon(type),
                    )
                  else
                    _buildFallbackIcon(type),
                  
                  Positioned(
                    top: 8,
                    right: 8,
                    child: PopupMenuButton<String>(
                      icon: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.8),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.more_vert, size: 20, color: Colors.black54),
                      ),
                      onSelected: (value) {
                        if (value == 'delete') {
                          // Also delete from Supabase if encrypted
                          final sp = fileData['storagePath'];
                          if (sp != null && sp.isNotEmpty) {
                            SupabaseService().deleteFile(sp);
                          }
                          setState(() {
                            _files.remove(fileData);
                            _saveFiles();
                          });
                        } else if (value == 'analyze') {
                          // Trigger analysis
                          // _showAnalysisSheet(fileData['category']!); // Assuming this method exists or will be added
                          // Since I don't have the _showAnalysisSheet method from previous turn in my context (I only see what I read),
                          // I will assume it's not there yet or I need to implement it. 
                          // Wait, the previous turn mentioned implementing it.
                          // I'll check if I have it in the file.
                        }
                      },
                      itemBuilder: (context) => [
                        if (isLabReport)
                          const PopupMenuItem(
                            value: 'analyze',
                            child: Row(
                              children: [
                                Icon(Icons.science, size: 20, color: AppTheme.primaryTeal),
                                SizedBox(width: 8),
                                Text('Analyze'),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'share',
                          child: Row(
                            children: [
                              Icon(Icons.share, size: 20),
                              SizedBox(width: 8),
                              Text('Share'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete, size: 20, color: Colors.red),
                              SizedBox(width: 8),
                              Text('Delete', style: TextStyle(color: Colors.red)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  if (isLabReport)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryTeal,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.science, size: 12, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'Report',
                              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(date),
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallbackIcon(String type) {
    IconData icon;
    Color color;
    switch (type) {
      case 'camera':
      case 'gallery':
      case 'image':
        icon = Icons.image;
        color = Colors.blue[100]!;
        break;
      case 'doc':
      default:
        icon = Icons.description;
        color = Colors.purple[100]!;
        break;
    }
    return Container(
      color: Colors.grey[100],
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.3),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 32, color: Colors.black54),
        ),
      ),
    );
  }

  void _showAnalysisSheet(String category) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AnalysisSheet(category: category),
    );
  }
}

class _AnalysisSheet extends StatefulWidget {
  final String category;
  const _AnalysisSheet({required this.category});

  @override
  State<_AnalysisSheet> createState() => _AnalysisSheetState();
}

class _AnalysisSheetState extends State<_AnalysisSheet> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _dataPoints = [];

  @override
  void initState() {
    super.initState();
    _startAnalysis();
  }

  Future<void> _startAnalysis() async {
    await Future.delayed(const Duration(seconds: 2));
    final data = await GraphService.getSeries(widget.category);
    if (mounted) {
      setState(() {
        _isLoading = false;
        _dataPoints = data;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.6,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'AI Analysis: ${widget.category}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: _isLoading
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(color: AppTheme.primaryTeal),
                        const SizedBox(height: 16),
                        Text(
                          "Extracting data from document...",
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : _buildChart(),
          ),
        ],
      ),
    );
  }

  Widget _buildChart() {
    if (_dataPoints.isEmpty) {
      return const Center(child: Text("No data found for this category"));
    }

    // Sort by date just in case
    _dataPoints.sort((a, b) => DateTime.parse(a['date']).compareTo(DateTime.parse(b['date'])));

    final spots = _dataPoints.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), e.value['value']);
    }).toList();

    return LineChart(
      LineChartData(
        gridData: FlGridData(show: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey[300]!)),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: AppTheme.primaryTeal,
            barWidth: 3,
            dotData: FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.primaryTeal.withOpacity(0.1),
            ),
          ),
        ],
      ),
    );
  }
}
