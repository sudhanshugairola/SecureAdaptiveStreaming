import 'dart:ui_web' as ui;
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'dart:developer' as developer;
import 'package:firebase_database/firebase_database.dart';
import 'dart:convert';
import 'dart:async'; // Import for Completer
import 'package:flutter/foundation.dart'; // Import for kDebugMode

class ShakaPlayerPage extends StatefulWidget {
  final String foldername;
  final String userEmail; // Add user email
  ShakaPlayerPage(
      {required this.foldername, required this.userEmail});

  @override
  _ShakaPlayerPageState createState() => _ShakaPlayerPageState();
}

class _ShakaPlayerPageState extends State<ShakaPlayerPage> {
  html.DivElement _videoContainer = html.DivElement();
  html.VideoElement _videoElement = html.VideoElement();
  late String _viewType;
  String _fetchedKeys = 'Loading...';
  String _errorMessage = '';
  bool _isInitialized = false;
  Completer<void> _initializationCompleter = Completer<void>();
  late StreamSubscription _databaseSubscription;
  String _videoUrl = '';
  String _timestamp = '';
  String _playerId = '';
  String _masterurl = '';
  double _currentPlaybackTime = 0.0;
  bool _isDisposed = false;
  bool _isSeeking =
  false; //track seeking state to avoid saving during seek.
  bool _manifestLoaded =
  false; //track whether manifest has been loaded
  bool _autoPlay =
  true; // Add this line.  Control autoplay behavior


  @override
  void initState() {
    super.initState();
    _fetchKeys().then((_) {
      _setupFirebaseListener(); // Setup listener after keys are fetched
      if (!_initializationCompleter.isCompleted) {
        _initializationCompleter.complete();
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _databaseSubscription.cancel();
    super.dispose();
  }

  Future<void> _fetchKeys() async {
    final DatabaseReference _databaseReference = FirebaseDatabase.instance
        .ref()
        .child('streamingkeys/movies/${widget.foldername}');
    try {
      final DataSnapshot snapshot = await _databaseReference.get();

      if (snapshot.value != null) {
        try {
          String jsonString = json.encode(snapshot.value);
          Map<String, dynamic> keys = json.decode(jsonString);
          Map<String, String> formattedKeys = {};
          keys.forEach((key, value) {
            if (value is Map) {
              formattedKeys[value['key_id']] = value['key'];
            }
          });

          setState(() {
            _fetchedKeys = json.encode(formattedKeys);
            _errorMessage = '';
          });
        } catch (e) {
          setState(() {
            _fetchedKeys =
            'Error: Data is not a valid JSON Map.  Raw Data: ${snapshot.value.toString()}';
            _errorMessage = 'Error decoding JSON: $e';
          });
        }
      } else {
        setState(() {
          _fetchedKeys = 'No keys found.';
          _errorMessage = '';
        });
      }
    } catch (error) {
      print('Error fetching keys: $error');
      setState(() {
        _fetchedKeys = 'Error: $error';
        _errorMessage = 'Error fetching data: $error';
      });
    }
    await loadhtml(); // Await loadhtml
  }

  void _setupFirebaseListener() {
    _databaseSubscription = FirebaseDatabase.instance.ref()
        .child('videourl/${widget.userEmail.replaceAll('.', '_')}/urlid/')
        .onValue
        .listen((event) {
      if (_isDisposed) return;
      if (event.snapshot.value != null) {
        // Data exists, load it
        final data = event.snapshot.value as Map;
        String newVideoUrl = data['url'] ?? ''; //get new url
        _timestamp = data['timestamp'] ?? '';
        _playerId = data['playerId'] ?? ''; // Get Player ID
        _masterurl = data['masterurl'] ?? ''; // Get Master URI
        if (kDebugMode) {
          print(
              "Video URL from Firebase: $newVideoUrl, timestamp: $_timestamp, playerID: $_playerId, masterurl:$_masterurl");
        }
        if (_isInitialized && newVideoUrl != _videoUrl) { //check if url has changed
          _videoUrl = newVideoUrl; //update
          _loadVideoUrl(); // Load/reload the video URL
          // IMPORTANT: Update the JavaScript variable!
          _updateJsVideoUrl(newVideoUrl);
        }
        else if (_isInitialized && newVideoUrl == _videoUrl){
          //do nothing
        }
        else{
          _videoUrl = newVideoUrl;
        }
      } else {
        if (kDebugMode) {
          print("No data available at this path.");
        }
      }
    }, onError: (error) {
      if (_isDisposed) return;
      print("Error listening for video URL: $error");
      setState(() {
        _errorMessage = 'Error: $error';
      });
    });
  }

  Future<void> _loadVideoUrl() async {
    if (_isInitialized && _videoElement != null) {
      try {
        // Save current playback time *before* changing the source
        _currentPlaybackTime = _videoElement.currentTime.toDouble() ?? 0.0;
        if (kDebugMode) {
          print("Current playback time: $_currentPlaybackTime");
        }
        _manifestLoaded =
        false; // Reset this flag before loading new manifest
        // Load new source.
        _videoElement.src = _videoUrl;
        // Wait for the video to be ready to play, then seek.
        _videoElement.onLoadedData.listen((event) {
          if (_isDisposed) return;
          if (_manifestLoaded) {
            _videoElement.currentTime = _currentPlaybackTime;
            if (kDebugMode) {
              print("Seeking to: $_currentPlaybackTime");
            }
            if (_autoPlay) {
              _videoElement.play().catchError((e) {
                if (kDebugMode) {
                  print("Error on play after seek: $e");
                }
              });
            }
          }
        });
      } catch (e) {
        print("Error loading video URL: $e");
        setState(() {
          _errorMessage = 'Error loading video: $e';
        });
      }
    }
  }

  Future<void> loadhtml() async {
    if (_isInitialized) {
      return;
    }

    _viewType = 'shaka-player-${DateTime.now().millisecondsSinceEpoch}';
    _videoContainer = html.DivElement();
    _videoElement = html.VideoElement();
    _videoContainer.append(_videoElement);

    _videoContainer.setInnerHtml('''
      <div id="video-container">
        <video id="video" controls></video>
        <div id="track-selectors">
          <label for="audio-select">Audio:</label>
          <select id="audio-select"></select>
          <label for="video-select">Video:</label>
          <select id="video-select"></select>
          <label for="subtitle-select">Subtitles:</label>
          <select id="subtitle-select"></select>
        </div>
        <div id="subtitle-container" style="position: absolute; bottom: 20px; left: 50%; transform: translateX(-50%); color: #fff; padding: 10px; border-radius: 5px; z-index: 10; text-align: center; pointer-events: none;"></div>
      </div>
      <div id="stats-container">
        <div id="network-stats"></div>
        <div id="security-stats"></div>
      </div>
    ''');

    _videoContainer.style.cssText = '''
      font-family: 'Helvetica Neue', Arial, sans-serif;
      margin: 0;
      background-color: #141414;
      color: #e1e1e1;
      display: flex;
      width: 100%;
      height: 100%;
    ''';

    _videoContainer.querySelector('#video-container')!.style.cssText = '''
      width: 80%;
      height: 100vh;
      display: flex;
      flex-direction: column;
      position: relative;
    ''';

    _videoContainer.querySelector('video')!.style.cssText = '''
      width: 100%;
      height: calc(100vh - 60px);
      display: block;
      background-color: black;
    ''';

    _videoContainer.querySelector('#track-selectors')!.style.cssText = '''
      background-color: #141414;
      padding: 15px;
      display: flex;
      justify-content: center;
      align-items: center;
    ''';

    _videoContainer.querySelectorAll('#track-selectors label').forEach((element) {
      (element as html.LabelElement).style.marginRight = '10px';
      (element as html.LabelElement).style.fontSize = '16px';
    });

    _videoContainer.querySelectorAll('#track-selectors select').forEach((element) {
      (element as html.SelectElement).style.cssText = '''
        background-color: #333;
        color: #e1e1e1;
        border: 1px solid #555;
        padding: 8px 12px;
        border-radius: 4px;
        font-size: 16px;
        appearance: none;
        background-image: url('data:image/svg+xml;utf8,<svg fill="#e1e1e1" height="24" viewBox="0 0 24 24" width="24" xmlns="http://www.w3.org/2000/svg"><path d="M7 10l5 5 5-5z"/><path d="M0 0h24v24H0z" fill="none"/></svg>');
        background-repeat: no-repeat;
        background-position-x: 98%;
        background-position-y: center;
      ''';
    });

    _videoContainer.querySelectorAll('#track-selectors select').forEach((element) {
      (element as html.SelectElement).onFocus.listen((event) {
        (element as html.SelectElement).style.outline = 'none';
        (element as html.SelectElement).style.borderColor = '#e1e1e1';
        (element as html.SelectElement).style.boxShadow =
        '0 0 0 2px rgba(225, 225, 225, 0.25)';
      });
    });

    _videoContainer.querySelector('#stats-container')!.style.cssText = '''
      width: 20%;
      height: 100vh;
      display: flex;
      flex-direction: column;
    ''';

    _videoContainer.querySelector('#network-stats')!.style.cssText = '''
      background-color: #222;
      color: #e1e1e1;
      padding: 15px;
      overflow-y: auto;
      font-size: 14px;
      line-height: 1.6;
      box-sizing: border-box;
      height: 50%;
    ''';

    _videoContainer.querySelector('#security-stats')!.style.cssText = '''
      background-color: #222;
      color: #e1e1e1;
      padding: 15px;
      overflow-y: auto;
      font-size: 14px;
      line-height: 1.6;
      box-sizing: border-box;
      height: 50%;
    ''';

    ui.platformViewRegistry.registerViewFactory(
      _viewType,
          (int viewId) => _videoContainer,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initShakaPlayer();
    });
    _isInitialized = true;
    _initializationCompleter.complete(); // Complete the Completer here
  }

  // Add this function to update the JavaScript variable
  void _updateJsVideoUrl(String newVideoUrl) {
    if (_isInitialized) {
      final script = html.ScriptElement();
      script.setInnerHtml("currentVideoUrl = '$newVideoUrl';");
      _videoContainer.append(script);
    }
  }

  void _initShakaPlayer() {
    print(_fetchedKeys);
    final script = html.ScriptElement();
    script.src =
    'https://cdn.jsdelivr.net/npm/shaka-player/dist/shaka-player.ui.js';
    script.type = 'text/javascript';
    script.onLoad.listen((event) {
      final jsCode = """
        shaka.polyfill.installAll();

        let player;
        let video;
        let subtitleContainer;
        let manifestLoaded = false; // Track manifest load state
        let autoPlay = true;
        let currentVideoUrl = '$_videoUrl';
        let initialSeekTime = 0;
        
        if (shaka.Player.isBrowserSupported()) {
          initPlayer();
        } else {
          console.error('Browser not supported!');
          alert('Browser not supported!  Please use a modern browser that supports Media Source Extensions (MSE).');
        }



        function initPlayer() {
          video = document.querySelector('video');
          player = new shaka.Player(video);
          subtitleContainer = document.getElementById('subtitle-container');
          subtitleContainer.classList.add('transparent-captions');

          player.addEventListener('error', onErrorEvent);
          video.addEventListener('timeupdate', function() {
            if (!video.seeking) { // Only save if not seeking
              // savePlaybackTimeToLocalStorage(video.currentTime);
            }
          });

          video.addEventListener('seeking', function() {
            console.log("Seeking started");
            video.seeking = true;
          });

          video.addEventListener('seeked', function() {
            console.log("Seeking ended");
            video.seeking = false;
            // savePlaybackTimeToLocalStorage(video.currentTime);
          });

          loadVideo(currentVideoUrl, initialSeekTime);
        }

        function loadVideo(url, seekTime) {
            currentVideoUrl = url;
            manifestLoaded = false;
            initialSeekTime = seekTime;
            if(player){
              player.configure({
                  drm: {
                      servers: {},
                      clearKeys: {${_fetchedKeys.replaceAll("{", "").replaceAll("}", "")}},
                  },
              });
              player.load(url).then(function() {
                  manifestLoaded = true; // Set manifest as loaded on success
                  populateTrackSelectors(player);
                  setupTrackSelection(player, subtitleContainer);
                  video.currentTime = seekTime;
                  console.log('Seeking to initial time:', initialSeekTime);
                  if (autoPlay) {
                    video.play().catch(e => console.error("Error on play after seek:", e));
                  }
              }).catch(function(e) {
                  manifestLoaded = false;
                  onError(e); // Handle initial load errors
              });
            }

        }

        function onErrorEvent(event) {
          onError(event.detail);
        }

        function onError(error) {
          console.error('Error code', error.code, 'object', error);
          let errorMessage = 'An error occurred: ';
          switch (error.code) {
            case 1001:
              errorMessage += 'Failed to load the manifest. Check the URL and your network connection.';
              break;
            case 1002:
              errorMessage += 'Failed to load the media data. Check your network connection.';
              break;
            case 1004:
              errorMessage += 'Invalid HTTP status code.  Check the server configuration.';
              break;
            case 2001:
              errorMessage += 'A network error occurred. Check your internet connection.';
              break;
            case 2003:
              errorMessage += 'HTTP error.  Check the server logs.';
              break;
            case 3001:
              errorMessage += 'Manifest parsing error.  Check the manifest syntax.';
              break;
            case 3002:
              errorMessage += 'Media parsing error.  The media may be corrupted.';
              break;
            case 4002:
              errorMessage += 'Key system error.  Check your DRM configuration.';
              break;
            case 4003:
              errorMessage += 'No keys found for the content.';
              break;
            case 5001:
              errorMessage += 'Invalid parameter.  Check the configuration.';
              break;
            case 6002:
              errorMessage += 'Operation not supported.';
              break;
            case 7001:
              errorMessage += 'Playback failed.  Check media and network.';
              break;
            case 8001:
              errorMessage += 'Cast error. Check your Chromecast setup.';
              break;
            default:
              errorMessage += 'An unknown error occurred.';
          }
          savePlaybackTimeToLocalStorage(video.currentTime);
          // alert(errorMessage + ' Code: ' + error.code);
          // loadVideo(currentVideoUrl); // Call loadVideo to reload
        }

        function populateTrackSelectors(player) {
          const audioSelect = document.getElementById('audio-select');
          const videoSelect = document.getElementById('video-select');
          const subtitleSelect = document.getElementById('subtitle-select');


          const tracks = player.getVariantTracks();
          console.log("Available tracks:", tracks);
          if (!tracks || tracks.length === 0) {
            console.warn("No tracks found by Shaka Player.  Check the manifest URI and format.");
          }

          const audioLanguages = player.getAudioLanguages();
          const textLanguages = player.getTextLanguages();

          audioLanguages.forEach(language => {
            const option = document.createElement('option');
            option.value = language;
            option.textContent = language;
            audioSelect.appendChild(option);
          });

          const uniqueVideoTracks = [];
          const seenResolutions = new Set();
          tracks.forEach(track => {
            if (track.type === 'video') {
              const resolution = track.width + 'x' + track.height;
              const bandwidth = track.bandwidth;
              const resolutionBandwidth = resolution + ' (' + (bandwidth > 1000000 ? (bandwidth / 1000000).toFixed(1) + ' Mbps' : (bandwidth / 1000).toFixed(1) + ' Kbps') + ')';

              if (!seenResolutions.has(resolution)) {
                seenResolutions.add(resolution);
                const option = document.createElement('option');
                option.value = track.id;
                option.textContent = resolutionBandwidth;
                videoSelect.appendChild(option);
              }
            }
          });
          if (videoSelect.options.length === 0) {
              const option = document.createElement('option');
              option.textContent = "No video tracks available";
              option.value = "";
              videoSelect.appendChild(option);
              videoSelect.disabled = true;
          }

          // Add a "None" option
          const noneOption = document.createElement('option');
          noneOption.value = '';
          noneOption.textContent = 'None';
          subtitleSelect.appendChild(noneOption);

          textLanguages.forEach(language => {
            const option = document.createElement('option');
            option.value = language;
            option.textContent = language;
            subtitleSelect.appendChild(option);
           });
           if (textLanguages.length === 0) {
            subtitleSelect.style.display = 'none';
            document.querySelector('label[for="subtitle-select"]').style.display = 'none';
          }
        }

        function setupTrackSelection(player, subtitleContainer) {
            const audioSelect = document.getElementById('audio-select');
            const videoSelect = document.getElementById('video-select');
            const subtitleSelect = document.getElementById('subtitle-select');

            audioSelect.addEventListener('change', function() {
                player.selectAudioLanguage(audioSelect.value);
            });

            videoSelect.addEventListener('change', function() {
                const selectedTrackId = parseInt(videoSelect.value);
                const tracks = player.getVariantTracks();
                const selectedTrack = tracks.find(track => track.id === selectedTrackId);

                if (selectedTrack) {
                  console.log("Selected track:", selectedTrack);
                  player.selectVariantTrack(selectedTrack);
                } else {
                    console.error('Video track with id ' + selectedTrackId + ' not found');
                }
            });

            subtitleSelect.addEventListener('change', function() {
                const selectedLanguage = subtitleSelect.value;
                if (selectedLanguage === '') {
                  player.setTextTrackVisibility(false);
                  subtitleContainer.innerHTML = '';
                } else {
                  player.selectTextLanguage(selectedLanguage);
                  player.setTextTrackVisibility(true);
                }
            });
        }

        function savePlaybackTimeToLocalStorage(currentTime) {
          if (currentTime != null && currentTime != 0) {
            console.log("Saving playback time: " + currentTime.toString());
            localStorage.setItem('videoPlaybackTime', currentTime.toString());
            loadVideo(currentVideoUrl, currentTime); // Call loadVideo to reload
          }
          // else{
          // loadVideo(currentVideoUrl); // Call loadVideo to reload
          //    console.log("NOT Saving playback time: " + currentTime.toString());
          // }
        }

      """;

      final playerScript = html.ScriptElement();
      playerScript.text = jsCode;
      _videoContainer.append(playerScript);
    });
    html.document.body?.append(script);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _initializationCompleter.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          return Scaffold(
            body: Center(
              child: SizedBox(
                child: HtmlElementView(viewType: _viewType),
              ),
            ),
          );
        } else {
          // Show a loading indicator while initializing
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
      },
    );
  }
}

