const manifestUri =
            'https://storage.googleapis.com/publicstream/993c1a1a-3b88-46f7-a274-fcd3fe7a5052/master.m3u8';  // Corrected manifest URI

        function initApp() {
            // Install built-in polyfills to patch browser incompatibilities.
            shaka.polyfill.installAll();

            // Check to see if the browser supports the basic APIs Shaka needs.
            if (shaka.Player.isBrowserSupported()) {
                // Everything looks good!
                initPlayer();
            } else {
                // This browser does not have the minimum set of APIs we need.
                console.error('Browser not supported!');
            }
        }

        async function initPlayer() {
            // Create a Player instance.
            const video = document.getElementById('video');
            const player = new shaka.Player(video);

            // Attach player to the window to make it easy to access in the JS console.
            window.player = player;

            // Listen for error events.
            player.addEventListener('error', onErrorEvent);

             // Configure the player with DRM information.  This configuration tells Shaka Player how to handle encrypted content.
            player.configure({
                drm: {
                    //  `servers` :  A dictionary of DRM system names to URLs of license servers.
                    servers: {},
                    // `clearKeys`:  A dictionary mapping key IDs (KIDs) to the actual decryption keys.
                    clearKeys: {
                        "95800493f50d40caafeb4906616e8379": "86e38212da49436b8a9504b67f82ccc8",
                        "b76b950bcec7448da5e70534b7764044": "2d835cd5a78e4a588fd9da127fff9795",
                        "347317085eb14bb2a952a7f1fa5497ec": "78926150728246b68937fed4048b721f",
                        "298bdbedb2414b86abaa567f558b49ef": "584e80cc25ec457094b63d3e0b2a3c01"
                        // Add more key IDs and keys as needed
                    },
                },
            });
            // Try to load a manifest.
            // This is an asynchronous process.
            try {
                await player.load(manifestUri);
                // This runs if the asynchronous load is successful.
                console.log('The video has now been loaded!');
            } catch (e) {
                // onError is executed if the asynchronous load fails.
                onError(e);
            }
              // Create the UI for the player
            const ui = new shaka.ui.Overlay(player, video, document.querySelector('.shaka-video-container'));
            const controls = ui.getControls();
            // Optional: Configure the UI -  Full screen
            controls.configure({
                'enableFullscreen': true,
            });
        }

        function onErrorEvent(event) {
            // Extract the shaka.util.Error object from the event.
            onError(event.detail);
        }

        function onError(error) {
            // Log the error.
            console.error('Error code', error.code, 'object', error);
        }

        document.addEventListener('DOMContentLoaded', initApp);