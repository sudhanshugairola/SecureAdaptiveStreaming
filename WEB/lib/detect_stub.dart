import 'package:flutter/material.dart';

// This is a "dummy" class that prevents the app from crashing on Android
class WidevineSecurityLevelPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Widevine Security Level Detector'),
      ),
      body: Center(
        child: Text(
          'Widevine detection is only available on Web.',
          style: TextStyle(fontSize: 18.0),
        ),
      ),
    );
  }
}