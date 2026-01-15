from google.cloud import storage
import os
import os
from google.cloud import storage
from datetime import timedelta
import re

def download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, expiration_seconds=30, local_output_folder="modified_hls"):
    """Downloads HLS playlists, modifies media playlists, and preserves master.m3u8.

    Args:
        bucket_name (str): The name of your Cloud Storage bucket.
        hls_root_directory (str): The root directory containing HLS subfolders.
        service_account_key_path (str): Path to your service account key JSON file.
        expiration_minutes (int): The number of minutes the signed URLs are valid. Defaults to 15.
        local_output_folder (str): The local root folder to save modified playlists.

    Returns:
        dict: A dictionary of signed URLs, where keys are blob names and values are URLs.
        None: If an error occurs.
    """

    try:
        storage_client = storage.Client.from_service_account_json(service_account_key_path)
        bucket = storage_client.bucket(bucket_name)

        signed_urls = {}
        blobs = storage_client.list_blobs(bucket_name, prefix=hls_root_directory)

        # Generate signed URLs for all blobs
        for blob in blobs:
            url = blob.generate_signed_url(
                version="v4",
                expiration=timedelta(seconds=expiration_seconds),
                method="GET",
            )
            signed_urls[blob.name] = url

        # Download and modify playlists
        for blob_name, url in signed_urls.items():
            if blob_name.endswith(".m3u8"):
                playlist_blob = bucket.blob(blob_name)

                # Preserve master.m3u8 without modification
                if "master.m3u8" in blob_name:
                    playlist_content = playlist_blob.download_as_bytes() #download as bytes to preserve the file exactly.
                else:
                    playlist_content = playlist_blob.download_as_text()

                if "master.m3u8" not in blob_name: # Modify only media playlists
                    modified_content = playlist_content

                    for segment_blob_name, segment_url in signed_urls.items():
                        if segment_blob_name.startswith(os.path.dirname(blob_name) + "/"):
                            segment_filename = os.path.basename(segment_blob_name)

                            # Find lines containing the segment filename (more flexible)
                            lines = modified_content.splitlines()
                            for i, line in enumerate(lines):
                                if segment_filename in line:
                                    # Check for different formats: "filename", 'filename', filename, etc.
                                    if f'"{segment_filename}"' in line:
                                        lines[i] = line.replace(f'"{segment_filename}"', f'"{segment_url}"')
                                    elif f"'{segment_filename}'" in line:
                                        lines[i] = line.replace(f"'{segment_filename}'", f"'{segment_url}'")
                                    elif segment_filename in line and not line.startswith("#"):
                                        lines[i] = line.replace(segment_filename, segment_url)

                            modified_content = "\n".join(lines)
                    playlist_content = modified_content #update playlist_content with modified content.

                # Create local subfolders if they don't exist
                local_playlist_path = os.path.join(local_output_folder, blob_name.replace(hls_root_directory, ""))
                local_playlist_dir = os.path.dirname(local_playlist_path)
                if not os.path.exists(local_playlist_dir):
                    os.makedirs(local_playlist_dir)

                # Save modified playlist locally
                with open(local_playlist_path, "wb") as f: # write as bytes
                    if isinstance(playlist_content, str):
                        f.write(playlist_content.encode('utf-8'))
                    else:
                        f.write(playlist_content)

        return signed_urls

    except Exception as e:
        print(f"Error: {e}")
        return None
    
bucket_name = "planetcloud"
service_account_key_path = "C:/Users/gairo/Downloads/hls.js/demo/key.json" # Replace with your key path
hls_root_directory = "NODRM/"
local_output_folder = "modified_hlsss"

signed_urls = download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, local_output_folder=local_output_folder)

if signed_urls:
    print("Playlists downloaded and modified successfully.")
    
    