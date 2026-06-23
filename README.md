# SecureAdaptiveStreaming

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Build Status](https://img.shields.io/badge/build-passing-brightgreen.svg)]()

`SecureAdaptiveStreaming` is a robust, end-to-end framework designed to encode, package, protect, and stream high-quality video content using Adaptive Bitrate Streaming (ABR) protocols such as **HLS** and **MPEG-DASH**. It integrates native security layers including AES-128 encryption, DRM configurations, and secure token authentication to safeguard your media against unauthorized downloads and ripping.

---

## 🚀 Features

- **Adaptive Bitrate Engine:** Dynamic video transcoding into multiple resolutions and bitrates (e.g., 1080p, 720p, 480p).
- **Dual-Protocol Packaging:** Simultaneously outputs **HLS** (`.m3u8`) and **MPEG-DASH** (`.mpd`) manifests.
- **Advanced Security:**
  - AES-128 Envelope Encryption.
  - Multi-DRM support hooks (Widevine, FairPlay, PlayReady).
  - Secure URL Token/Cookie validation headers.
- **Hardware Acceleration:** Seamless integration with FFmpeg (`nvenc`, `vaapi`, or native CPU) for rapid chunking and indexing.

---

## 🛠️ Prerequisites

Before setting up, ensure you have the following installed on your system:

- **Node.js** (v18+ recommended) or **Python 3.9+** *(Adjust depending on the project stack)*
- **FFmpeg** (compiled with libx264 and openssl support)
- **OpenSSL** (for generating encryption keys)

To verify FFmpeg installation:
```bash
ffmpeg -version

# Clone the repository
git clone [https://github.com/sudhanshugairola/SecureAdaptiveStreaming.git](https://github.com/sudhanshugairola/SecureAdaptiveStreaming.git)

# Enter workspace directory
cd SecureAdaptiveStreaming

# Scenario A: If Node.js ecosystem
npm install

# Scenario B: If Python ecosystem
pip install -r requirements.txt

cp .env.example .env

PORT=8080
NODE_ENV=production

# Security & Key Management
JWT_SECRET=your_super_secret_jwt_signature_key_here
KEY_SERVER_URL="[https://api.yourdomain.com/v1/keys/](https://api.yourdomain.com/v1/keys/)"

# Directory Mappings
INPUT_SRC_DIR="./storage/raw"
OUTPUT_STREAM_DIR="./storage/public/streams"

# Process video file mapping custom input and custom identifiers
npm run process -- --input ./storage/raw/movie.mp4 --id custom-stream-01

# Equivalent execution run script for python variant:
python main.py --input ./storage/raw/movie.mp4 --id custom-stream-01

npm start
# or python server.py


<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Secure Video Player Integration</title>
  <script src="[https://cdn.jsdelivr.net/npm/hls.js@latest](https://cdn.jsdelivr.net/npm/hls.js@latest)"></script>
</head>
<body>

  <video id="secureVideo" controls width="100%" height="auto"></video>

  <script>
    const videoElement = document.getElementById('secureVideo');
    const streamSource = 'http://localhost:8080/streams/custom-stream-01/master.m3u8';
    const userSessionToken = 'YOUR_GENERATED_JWT_TOKEN_HERE';

    if (Hls.isSupported()) {
      const hlsInstance = new Hls({
        // Intercept network queries to bundle custom secure request contexts
        xhrSetup: function (xhr, url) {
          xhr.setRequestHeader('Authorization', `Bearer ${userSessionToken}`);
        }
      });
      
      hlsInstance.loadSource(streamSource);
      hlsInstance.attachMedia(videoElement);
      
      hlsInstance.on(Hls.Events.ERROR, function (event, data) {
        console.error('Streaming Framework Failure Event Context:', data);
      });
    } else if (videoElement.canPlayType('application/vnd.apple.mpegurl')) {
      // Native Apple device support fallback logic
      videoElement.src = streamSource;
    }
  </script>
</body>
</html>


npm run test
# or pytest tests/
