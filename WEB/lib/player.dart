import 'dart:ui_web' as ui;
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'dart:developer' as developer;
import 'package:firebase_database/firebase_database.dart';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ShakaPlayerPage extends StatefulWidget {
  final String foldername;
  final String userEmail;
  ShakaPlayerPage({required this.foldername, required this.userEmail});

  @override
  _ShakaPlayerPageState createState() => _ShakaPlayerPageState();
}

class _ShakaPlayerPageState extends State<ShakaPlayerPage> {
  html.DivElement _videoContainer = html.DivElement();
  late String _viewType;
  String _fetchedKeys = '{}';
  String _errorMessage = '';
  bool _isInitialized = false;
  Completer<void> _initializationCompleter = Completer<void>();
  StreamSubscription? _databaseSubscription;
  String _videoUrl = '';
  String _currentIpAddress = '';
  bool _isDisposed = false;

  @override
  void initState() {
    super.initState();
    _fetchKeys().then((_) {
      loadhtml();
      _setupFirebaseListener();
      _saveUserIpToFirebase();
    });
  }

  Future<void> _cleanupAndExit() async {
    // try {
    //   await FirebaseDatabase.instance
    //       .ref()
    //       .child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/')
    //       .remove();
    //   print("Session cleaned up successfully.");
    // } catch (e) {
    //   print("Error cleaning up session: $e");
    // }

    // 2. Navigate back
    if (mounted) {
      Navigator.pop(context);
    }
  }

  // NEW: Force Retry function
  Future<void> _forceRetry() async {
    setState(() { _errorMessage = "Forcing Refresh..."; });
    final snapshot = await FirebaseDatabase.instance
        .ref()
        .child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/')
        .get();

    if(snapshot.exists) {
      final data = snapshot.value as Map;
      final url = data['url'];
      if(url != null) {
        _updateJsVideoUrl(url); // Force reload in JS
        setState(() { _errorMessage = ""; });
      }
    }
  }

  // CRITICAL FIX: Actively call JS loadVideo function
  void _updateJsVideoUrl(String newVideoUrl) {
    if (!_isInitialized) return;

    final script = html.ScriptElement();
    script.setInnerHtml("""
      if (typeof window.loadVideo === 'function') {
        var vid = document.querySelector('video');
        var time = vid ? vid.currentTime : 0;
        console.log('Dart triggering reload. URL:', '$newVideoUrl', 'Time:', time);
        window.loadVideo('$newVideoUrl', time); // Call the global function
      } else {
        console.log('loadVideo not ready. Queuing URL.');
        currentVideoUrl = '$newVideoUrl'; 
      }
    """);
    _videoContainer.append(script);
  }

  void _setupFirebaseListener() {
    _databaseSubscription = FirebaseDatabase.instance
        .ref()
        .child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/')
        .onValue
        .listen((event) {
      if (_isDisposed) return;
      if (event.snapshot.value != null) {
        final data = event.snapshot.value as Map;
        String newVideoUrl = data['url'] ?? '';

        // Detect file rotation and reload
        if (newVideoUrl.isNotEmpty && newVideoUrl != _videoUrl) {
          _videoUrl = newVideoUrl;
          if (kDebugMode) print("New Secure URL detected: $_videoUrl");

          if (_isInitialized) {
            _updateJsVideoUrl(newVideoUrl);
          }
        } else if (newVideoUrl.isNotEmpty && !_isInitialized) {
          _videoUrl = newVideoUrl; // Store for initial load
        }
      }
    });
  }

  Future<void> _fetchKeys() async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref()
          .child('streamingkeys/movies/${widget.foldername}')
          .get();

      if (snapshot.value != null) {
        String jsonString = json.encode(snapshot.value);
        Map<String, dynamic> keys = json.decode(jsonString);
        Map<String, String> formattedKeys = {};
        keys.forEach((key, value) {
          if (value is Map) formattedKeys[value['key_id']] = value['key'];
        });
        _fetchedKeys = json.encode(formattedKeys);
      }
    } catch (error) {
      print('Error fetching keys: $error');
    }
  }

  Future<void> loadhtml() async {
    _viewType = 'shaka-player-${DateTime.now().millisecondsSinceEpoch}';
    _videoContainer = html.DivElement();

    _videoContainer.setInnerHtml('''
      <div id="video-container" style="width:100%; height:100vh; background:black; display:flex; flex-direction:column; position:relative;">
        <video id="video" autoplay controls style="width:100%; height:100%;"></video>
      </div>
    ''');

    ui.platformViewRegistry.registerViewFactory(_viewType, (int viewId) => _videoContainer);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initShakaPlayer();
    });

    _isInitialized = true;
    if (!_initializationCompleter.isCompleted) _initializationCompleter.complete();
  }

  void _initShakaPlayer() {
    final script = html.ScriptElement();
    script.src = 'https://cdn.jsdelivr.net/npm/shaka-player/dist/shaka-player.ui.js';
    script.onLoad.listen((event) {

      final jsCode = """
        shaka.polyfill.installAll();
        let player;
        let video = document.querySelector('video');
        let currentVideoUrl = '$_videoUrl';
        
        if (shaka.Player.isBrowserSupported()) {
            initPlayer();
        }

        function initPlayer() {
            player = new shaka.Player(video);
            player.addEventListener('error', onErrorEvent);
            
            // Expose loadVideo to window so Dart can call it
            window.loadVideo = loadVideo;

            if(currentVideoUrl && currentVideoUrl !== '') {
               loadVideo(currentVideoUrl, 0);
            }
        }

        function loadVideo(url, seekTime) {
            currentVideoUrl = url;
            if(!player) return;

            player.configure({
                drm: { clearKeys: ${_fetchedKeys.isEmpty ? '{}' : _fetchedKeys} }
            });

            console.log('JS Loading:', url);
            
            player.load(url, seekTime).then(function() {
                if(seekTime > 0) video.currentTime = seekTime;
                video.play().catch(e => console.log('Autoplay blocked:', e));
            }).catch(onError);
        }

        function onErrorEvent(event) { onError(event.detail); }
        function onError(error) { console.error('Error code', error.code, error); }
      """;

      final playerScript = html.ScriptElement();
      playerScript.text = jsCode;
      _videoContainer.append(playerScript);
    });
    html.document.body?.append(script);
  }

  Future<String> _getUserIp() async {
    try {
      final response = await http.get(Uri.parse('https://api.ipify.org'));
      return response.statusCode == 200 ? response.body : 'Unknown IP';
    } catch (e) { return 'Unknown IP'; }
  }

  Future<void> _saveUserIpToFirebase() async {
    final ip = await _getUserIp();
    if(ip != _currentIpAddress) {
      await FirebaseDatabase.instance.ref()
          .child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/')
          .update({'userIp': ip});
      _currentIpAddress = ip;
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
    return FutureBuilder(
      future: _initializationCompleter.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          return Scaffold(
            body: Stack(
              children: [
                HtmlElementView(viewType: _viewType),
                // Overlay UI
                Positioned(
                  top: 20,
                  left: 20,
                  child: Row(
                    children: [
                      FloatingActionButton.small(
                        heroTag: "back",
                        onPressed: _cleanupAndExit,
                        child: Icon(Icons.arrow_back),
                        backgroundColor: Colors.black45,
                      ),
                      SizedBox(width: 10),
                      FloatingActionButton.extended(
                        heroTag: "retry",
                        onPressed: _forceRetry,
                        label: Text("Force Retry"),
                        icon: Icon(Icons.refresh),
                        backgroundColor: Colors.redAccent.withOpacity(0.7),
                      )
                    ],
                  ),
                ),
                if (_errorMessage.isNotEmpty)
                  Positioned(
                      bottom: 20,
                      left: 20,
                      child: Container(
                          padding: EdgeInsets.all(8),
                          color: Colors.red,
                          child: Text(_errorMessage, style: TextStyle(color: Colors.white))
                      )
                  )
              ],
            ),
          );
        } else {
          return Scaffold(body: Center(child: CircularProgressIndicator()));
        }
      },
    );
  }
}