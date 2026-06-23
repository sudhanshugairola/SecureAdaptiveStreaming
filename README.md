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
