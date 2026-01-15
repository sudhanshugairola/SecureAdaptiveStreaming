import 'dart:async';
import 'package:research/player.dart';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class VideoLoadingScreen extends StatefulWidget {
  final String foldername;
  final String userEmail;
  VideoLoadingScreen({required this.foldername, required this.userEmail});
  @override
  _VideoLoadingScreenState createState() => _VideoLoadingScreenState();
}

class _VideoLoadingScreenState extends State<VideoLoadingScreen> {
  String _videoUrl = '';
  final DatabaseReference _database = FirebaseDatabase.instance.ref();
  bool _isDisposed = false;
  final _uuid = Uuid();
  StreamSubscription? _databaseSubscription;
  bool _isLoading = true;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _saveSession();
    _init();
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_folder', widget.foldername);
    await prefs.setString('last_email', widget.userEmail);
  }

  Future<void> _init() async {
    if (_isDisposed) return;

    if (Firebase.apps.isEmpty) {
      try {
        if (kIsWeb) {
          await Firebase.initializeApp(
            options: const FirebaseOptions(
              apiKey: 'AIzaSyD67q7Rsu5gmGiZfbXqd1uq3EpwR0i30nE',
              authDomain: 'planet-clouds.firebaseapp.com',
              databaseURL: 'https://planet-clouds-default-rtdb.asia-southeast1.firebasedatabase.app',
              projectId: 'planet-clouds',
              storageBucket: 'planet-clouds.appspot.com',
              messagingSenderId: '283652005736',
              appId: '1:283652005736:web:471acf4d6ba148aa6180dd',
              measurementId: 'G-BD590W5ZSL',
            ),
          );
        } else {
          await Firebase.initializeApp();
        }
      } catch (e) {
        if (_isDisposed) return;
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to initialize Firebase: $e';
        });
        return;
      }
    }

    final dbPath = 'videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/';

    // Listen for changes
    _databaseSubscription = _database.child(dbPath).onValue.listen((event) {
      if (_isDisposed) return;
      if (event.snapshot.value != null) {
        final data = event.snapshot.value as Map;
        String? status = data['status'];

        // Navigate immediately if status is done
        if(status == 'done') {
          _navigateToPlayer();
        } else {
          // If data exists but status is not done, stop loading so button is visible
          if(mounted) setState(() { _isLoading = false; });
        }
      } else {
        // No data, stop loading so user can click button
        if(mounted) setState(() { _isLoading = false; });
      }
    }, onError: (error) {
      if (mounted) setState(() => _errorMessage = 'Sync Error: $error');
    });
  }

  void _navigateToPlayer() {
    if (_isDisposed) return;
    _databaseSubscription?.cancel();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ShakaPlayerPage(
            foldername: widget.foldername,
            userEmail: widget.userEmail.replaceAll('.', '_'),
          ),
        ),
      );
    });
  }

  Future<void> _addUrlToFirebase() async {
    if (_isDisposed) return;

    // Show loading spinner immediately
    setState(() { _isLoading = true; });

    try {
      final String timestamp = DateFormat('yyyy-MM-dd – kk:mm:ss').format(DateTime.now());
      final String playerId = _uuid.v4();
      final DateTime now = DateTime.now();

      // FIX: Set status to "done" immediately so we don't wait for a backend
      await _database.child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/').set({
        "url": "https://storage.googleapis.com/publicstream/${widget.foldername}/master.m3u8",
        "timestamp": timestamp,
        "playerId": playerId,
        "lastime": DateFormat('yyyy-MM-dd – kk:mm:ss').format(now.add(Duration(minutes: 20))),
        "status": "done", // <--- CHANGED FROM "none" TO "done"
        "masterurl": "https://storage.cloud.google.com/planetcloud/${widget.foldername}/master.m3u8".replaceAll("https://storage.cloud.google.com", ""),
      });

      // The listener above will catch this "done" status and navigate automatically.

    } catch (e) {
      if (_isDisposed) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to create session: $e';
      });
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _databaseSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: _errorMessage.isNotEmpty
            ? Text('Error: $_errorMessage', style: TextStyle(color: Colors.red))
            : _isLoading
            ? Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Starting Session...'),
          ],
        )
            : ElevatedButton(
          onPressed: _addUrlToFirebase,
          child: Text('Start Session'),
        ),
      ),
    );
  }
}