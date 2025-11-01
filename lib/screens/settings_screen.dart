// lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Load the current number into the controller
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    _controller.text = settings.caregiverNumber;
  }

  void _saveCaregiverNumber() {
    if (_formKey.currentState!.validate()) {
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      // Use the provider to save the number
      settings.setCaregiverNumber(_controller.text);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Caregiver number saved!')),
      );
      Navigator.pop(context); // Go back after saving
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use Consumer to reactively build the UI based on settings
    return Consumer<SettingsProvider>(
      builder: (context, settings, child) {
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // --- Language Selection ---
                  const Text('App Language', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  DropdownButton<String>(
                    value: settings.languageCode, // Current value from provider
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'en-US', child: Text('English')),
                      DropdownMenuItem(value: 'kn-IN', child: Text('ಕನ್ನಡ (Kannada)')),
                    ],
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        // Update language using provider
                        settings.setLanguage(newValue);
                      }
                    },
                  ),
                  const SizedBox(height: 30),

                  // --- Caregiver Number ---
                  const Text('Caregiver Number', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text('Current: ${settings.caregiverNumber.isEmpty ? "Not Set" : settings.caregiverNumber}'),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      labelText: 'Enter Phone Number',
                      hintText: '+1234567890',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.phone,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter a phone number';
                      }
                      if (!RegExp(r'^\+?[0-9\s\-()]+$').hasMatch(value)) {
                        return 'Enter a valid phone number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 30),
                  ElevatedButton(
                    onPressed: _saveCaregiverNumber,
                    child: const Text('Save Number'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}