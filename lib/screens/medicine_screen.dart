import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';

class MedicineScreen extends StatefulWidget {
  const MedicineScreen({super.key});

  @override
  State<MedicineScreen> createState() => _MedicineScreenState();
}

class _MedicineScreenState extends State<MedicineScreen> {
  final TextEditingController _nameController = TextEditingController();
  TimeOfDay _selectedTime = TimeOfDay.now();
  List<Map<String, dynamic>> _medicines = [];
  final List<bool> _daySelected = List<bool>.filled(7, false); // Mon..Sun

  static const List<String> _dayLabels = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
  static const List<int> _weekdayNumbers = [1,2,3,4,5,6,7]; // DateTime weekday

  @override
  void initState() {
    super.initState();
    _loadMedicines();
  }

  Future<void> _loadMedicines() async {
    final prefs = await SharedPreferences.getInstance();
    final String? medicinesJson = prefs.getString('medicines');
    if (medicinesJson != null) {
      setState(() {
        _medicines = List<Map<String, dynamic>>.from(json.decode(medicinesJson));
      });
    }
  }

  Future<void> _saveMedicines() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('medicines', json.encode(_medicines));
  }

  Future<void> _addMedicine() async {
    if (_nameController.text.isEmpty) return;
    final selectedWeekdays = <int>[];
    for (int i = 0; i < 7; i++) {
      if (_daySelected[i]) selectedWeekdays.add(_weekdayNumbers[i]);
    }
    if (selectedWeekdays.isEmpty) return;

    final int idSeed = _stableSeed(_nameController.text);

    final newMedicine = {
      'name': _nameController.text,
      'time': '${_selectedTime.hour}:${_selectedTime.minute.toString().padLeft(2, '0')}',
      'days': selectedWeekdays,
    };

    setState(() {
      _medicines.add(newMedicine);
    });

    await _saveMedicines();
    for (final weekday in selectedWeekdays) {
      final id = _stableId(idSeed, weekday);
      await NotificationService().scheduleWeeklyNotification(
        id: id,
        title: 'Medicine Reminder',
        body: 'It\'s time to take ${_nameController.text}',
        weekday: weekday,
        hour: _selectedTime.hour,
        minute: _selectedTime.minute,
      );
    }

    _nameController.clear();
    for (int i = 0; i < 7; i++) {
      _daySelected[i] = false;
    }
    Navigator.pop(context);
  }

  Future<void> _deleteMedicine(int index) async {
    final medicine = _medicines[index];
    final String name = medicine['name'];
    final int seed = _stableSeed(name);
    final List<dynamic>? days = medicine['days'];
    if (days != null && days.isNotEmpty) {
      for (final d in days) {
        final id = _stableId(seed, d as int);
        await NotificationService().cancelNotification(id);
      }
    } else if (medicine['id'] != null) {
      await NotificationService().cancelNotification(medicine['id'] as int);
    }
    
    setState(() {
      _medicines.removeAt(index);
    });
    await _saveMedicines();
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null && picked != _selectedTime) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  void _showAddMedicineDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Medicine'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Medicine Name'),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text('Time: ${_selectedTime.format(context)}'),
                      const Spacer(),
                      TextButton(
                        onPressed: () async {
                          final TimeOfDay? picked = await showTimePicker(
                            context: context,
                            initialTime: _selectedTime,
                          );
                          if (picked != null && picked != _selectedTime) {
                            setDialogState(() {
                              _selectedTime = picked;
                            });
                          }
                        },
                        child: const Text('Select Time'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(7, (i) {
                        return FilterChip(
                          label: Text(_dayLabels[i]),
                          selected: _daySelected[i],
                          onSelected: (val) {
                            setDialogState(() {
                              _daySelected[i] = val;
                            });
                          },
                        );
                      }),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: _addMedicine,
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Medicines', style: TextStyle(color: Colors.white)),
        backgroundColor: AppTheme.primaryTeal,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _medicines.isEmpty
          ? const Center(child: Text('No medicines added yet'))
          : ListView.builder(
              itemCount: _medicines.length,
              itemBuilder: (context, index) {
                final medicine = _medicines[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ListTile(
                    leading: const Icon(Icons.medication, color: AppTheme.primaryTeal),
                    title: Text(medicine['name']),
                    subtitle: Text('${_formatDays(medicine)} at ${medicine['time']}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      onPressed: () => _deleteMedicine(index),
                    ),
                  ),
                );
              },
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddMedicineDialog,
        backgroundColor: AppTheme.primaryTeal,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  String _formatDays(Map<String, dynamic> medicine) {
    final List<dynamic>? days = medicine['days'];
    if (days == null || days.isEmpty) return 'Daily';
    final labels = <String>[];
    for (final d in days) {
      final idx = _weekdayNumbers.indexOf(d as int);
      if (idx != -1) labels.add(_dayLabels[idx]);
    }
    return labels.join(', ');
  }

  int _stableSeed(String name) {
    int h = 0;
    for (final c in name.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  int _stableId(int seed, int weekday) {
    return (seed ^ (weekday * 131)) & 0x7fffffff;
  }
}
