import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_tile.dart';

class NamasteScreen extends StatefulWidget {
  const NamasteScreen({super.key});

  @override
  State<NamasteScreen> createState() => _NamasteScreenState();
}

class _NamasteScreenState extends State<NamasteScreen> {
  // Mock data for languages
  final List<Map<String, String>> languages = [
    {'code': 'en', 'name': 'English', 'char': 'A'},
    {'code': 'hi', 'name': 'Hindi', 'char': 'अ'},
    {'code': 'es', 'name': 'Spanish', 'char': 'S'},
    {'code': 'fr', 'name': 'French', 'char': 'F'},
  ];

  int? selectedIndex;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background Pattern (Simulated)
          Positioned.fill(
            child: CustomPaint(
              painter: BackgroundPatternPainter(),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(),
                // Hero Image Placeholder
                Container(
                  height: 200,
                  width: 200,
                  decoration: BoxDecoration(
                    color: AppTheme.mint.withOpacity(0.5),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(Icons.accessibility_new, size: 100, color: AppTheme.primaryTeal),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  "Namaste!",
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.darkTeal,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Choose your language",
                  style: TextStyle(
                    fontSize: 18,
                    color: Colors.grey,
                  ),
                ),
                const Spacer(),
                // Language Cards
                Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 1.2,
                    ),
                    itemCount: languages.length,
                    itemBuilder: (context, index) {
                      final lang = languages[index];
                      final isSelected = selectedIndex == index;
                      
                      return AnimatedScale(
                        scale: isSelected ? 1.05 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: GlassTile(
                          onTap: () {
                            setState(() {
                              selectedIndex = index;
                            });
                            Future.delayed(const Duration(milliseconds: 300), () {
                              // Navigate to next screen
                              Navigator.pushNamed(context, '/login');
                            });
                          },
                          child: Stack(
                            children: [
                              Positioned(
                                right: -10,
                                bottom: -10,
                                child: Text(
                                  lang['char']!,
                                  style: TextStyle(
                                    fontSize: 80,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryTeal.withOpacity(0.1),
                                  ),
                                ),
                              ),
                              Center(
                                child: Text(
                                  lang['name']!,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.darkTeal,
                                  ),
                                ),
                              ),
                              if (isSelected)
                                Positioned.fill(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: AppTheme.primaryTeal, width: 2),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class BackgroundPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.grey.withOpacity(0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (var i = 0; i < size.width; i += 40) {
      for (var j = 0; j < size.height; j += 40) {
        canvas.drawCircle(Offset(i.toDouble(), j.toDouble()), 10, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
