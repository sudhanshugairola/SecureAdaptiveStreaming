import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'package:flutter/material.dart';

class WidevineSecurityLevelPage extends StatefulWidget {
  @override
  _WidevineSecurityLevelPageState createState() => _WidevineSecurityLevelPageState();
}

class _WidevineSecurityLevelPageState extends State<WidevineSecurityLevelPage> {
  String _securityLevel = 'Detecting...';

  @override
  void initState() {
    super.initState();
    _detectWidevineSecurityLevel();
  }

  Future<void> _detectWidevineSecurityLevel() async {
    final securityLevel = await _getWidevineSecurityLevel();
    if (mounted) {
      setState(() {
        _securityLevel = securityLevel ?? 'Not detected or not supported';
      });
    }
  }

  Future<String?> _getWidevineSecurityLevel() async {
    if (html.window.navigator.requestMediaKeySystemAccess == null) {
      return null; // MediaKeys API not supported
    }

    try {
      final keySystemAccess = await html.window.navigator.requestMediaKeySystemAccess(
        'com.widevine.alpha',
        [
          {
            'initDataTypes': ['cenc'],
            'persistentState': 'optional',
            'distinctiveIdentifier': 'optional',
            'audioCapabilities': [{}],
            'videoCapabilities': [{}],
          },
        ],
      );

      if (keySystemAccess == null) {
        return null; // Widevine not supported or access denied
      }

      final mediaKeys = await keySystemAccess.createMediaKeys();
      final mediaSession = html.window.navigator.mediaSession;

      if (mediaSession == null) {
        return null; // MediaSession API not supported (unlikely in Chrome)
      }

      final contentProtection = js_util.getProperty(mediaSession, 'contentProtection');
      if (contentProtection == null) {
        return null; // No content protection information available
      }

      final securityLevel = js_util.getProperty(contentProtection, 'securityLevel') as String?;
      return securityLevel;
    } catch (e) {
      print('Error detecting Widevine security level: $e');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Widevine Security Level Detector'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Text(
              'Widevine Security Level:',
              style: TextStyle(fontSize: 18.0),
            ),
            SizedBox(height: 10.0),
            Text(
              _securityLevel,
              style: TextStyle(fontSize: 24.0, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 20.0),
            Text(
              '(This detection method might not be accurate or reliable on all browsers.)',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.0, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  runApp(MaterialApp(
    home: WidevineSecurityLevelPage(),
  ));
}