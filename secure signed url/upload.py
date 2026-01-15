import logging
import os
from google.cloud import storage
from datetime import timedelta
from google.api_core import exceptions
import shutil
import time
import threading
import re  # Import the regular expression module

# Configure logging for production use
logging.basicConfig(level=logging.INFO,
                        format='%(asctime)s - %(levelname)s - %(message)s')

def process_gcs_bucket_folder(bucket_names, gcs_folders, local_folders):
    """
    Overwrites files in a GCS folder with files from a local folder, preserving directory structure,
    with Cache-Control: no-store. Creates the gcs_folders if it doesn't exist. Does not upload or delete master.m3u8.

    Args:
        bucket_names: The name of the GCS bucket.
        gcs_folders: The folder path within the GCS bucket (e.g., "my_folder/").
        local_folders: The path to the local folder.
    """
    try:
        storage_client = storage.Client()
        bucket = storage_client.bucket(bucket_names)

        # Ensure gcs_folders ends with a slash for proper prefix matching.
        if not gcs_folders.endswith("/"):
            gcs_folders += "/"

        # Check if the folder exists by attempting to list blobs with the prefix.
        blobs_iterator = bucket.list_blobs(prefix=gcs_folders, max_results=1)
        if not list(blobs_iterator):
            logging.info(f"Folder {gcs_folders} does not exist in bucket {bucket_names}. Creating it.")
            # Create the folder by uploading an empty object with the folder name.
            try:
                bucket.blob(gcs_folders).upload_from_string("")
                logging.info(f"Created folder {gcs_folders} in bucket {bucket_names}")
            except exceptions.GoogleAPIError as e:
                logging.error(f"Error creating folder {gcs_folders}: {e}")
                raise

        logging.info(f"Processing bucket: {bucket_names}, GCS Folder: {gcs_folders}, Local Folder: {local_folders}")

        # Upload all files from the local folder to the GCS folder with Cache-Control: no-store.
        for root, _, files in os.walk(local_folders):
            for filename in files:
                if filename != "master.m3u8":  # Skip master.m3u8 upload.
                    local_file_path = os.path.join(root, filename)
                    relative_path = os.path.relpath(local_file_path, local_folders)
                    blob_name = os.path.join(gcs_folders, relative_path).replace("\\", "/")  # Handles windows pathing.
                    blob = bucket.blob(blob_name)
                    try:
                        # Set cache_control property BEFORE uploading
                        blob.cache_control = "no-store"
                        blob.upload_from_filename(local_file_path)
                        logging.info(f"Uploaded {relative_path} to {blob_name} in bucket {bucket_names} with Cache-Control: no-store")
                    except exceptions.GoogleAPIError as e:
                        logging.error(f"Error uploading {relative_path}: {e}")
                        raise

        # Check for and delete GCS files that are not present locally and also not master.m3u8
        gcs_files = {blob.name.replace(gcs_folders, ""): blob for blob in bucket.list_blobs(prefix=gcs_folders)}
        local_files = set()
        for root, _, files in os.walk(local_folders):
            for filename in files:
                if filename != "master.m3u8": #skip master.m3u8 for local file set creation.
                    relative_path = os.path.relpath(os.path.join(root, filename), local_folders)
                    local_files.add(relative_path.replace("\\", "/"))

        for gcs_file_path, blob in gcs_files.items():
            if gcs_file_path not in local_files and blob.name != gcs_folders + "master.m3u8":
                try:
                    blob.delete()
                    logging.info(f"Deleted {blob.name} from bucket {bucket_names} as it is not present locally.")
                except exceptions.GoogleAPIError as e:
                    logging.error(f"Error deleting {blob.name}: {e}")
                    raise

    except Exception as e:
        logging.error(f"An unexpected error occurred: {e}")
        raise
    
bucket_names = "publicstream"
gcs_folders = "hlss/"
local_folders = "hlss"

def download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, expiration_seconds=40, local_output_folder="modified_hls"):
    """
    Downloads HLS playlists, modifies media playlists, and preserves master.m3u8.
    Handles #EXT-X-DISCONTINUITY and #EXT-X-KEY tags.

    Args:
        bucket_name (str): The name of your Cloud Storage bucket.
        hls_root_directory (str): The root directory containing HLS subfolders.
        service_account_key_path (str): Path to your service account key JSON file.
        expiration_seconds (int): The number of seconds the signed URLs are valid.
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
            try:
                url = blob.generate_signed_url(
                    version="v4",
                    expiration=timedelta(seconds=expiration_seconds),
                    method="GET",
                )
                signed_urls[blob.name] = url
            except exceptions.GoogleAPIError as e:
                logging.error(f"Error generating signed URL for {blob.name}: {e}")
                raise

        # Download and modify playlists
        for blob_name, url in signed_urls.items():
            if blob_name.endswith(".m3u8"):
                playlist_blob = bucket.blob(blob_name)
                try:
                    # Preserve master.m3u8 without modification
                    if "master.m3u8" in blob_name:
                        playlist_content = playlist_blob.download_as_bytes()  # download as bytes to preserve the file exactly.
                    else:
                        playlist_content = playlist_blob.download_as_text()

                    if "master.m3u8" not in blob_name:  # Modify only media playlists
                        modified_content = playlist_content
                        lines = modified_content.splitlines()
                        new_lines = []

                        for i, line in enumerate(lines):
                            if "#EXT-X-DISCONTINUITY" in line:
                                new_lines.append(line)  # Keep the discontinuity tag
                                continue

                            # Handle #EXT-X-KEY tag, use regex to match the URI
                            key_match = re.search(r'#EXT-X-KEY:METHOD=SAMPLE-AES-CTR,URI="[^"]*",', line)
                            if key_match:
                                new_lines.append(line) # Keep the key tag
                                continue
                            
                            segment_filename = os.path.basename(line)
                            
                            
                            for segment_blob_name, segment_url in signed_urls.items():
                                if segment_blob_name.endswith(segment_filename):
                                     new_lines.append(line.replace(segment_filename, segment_url))
                                     break
                            else:
                                 new_lines.append(line) # if no replacement was made, keep original line


                        modified_content = "\n".join(new_lines)
                        playlist_content = modified_content
                    # Create local subfolders if they don't exist
                    local_playlist_path = os.path.join(local_output_folder, blob_name.replace(hls_root_directory, ""))
                    local_playlist_dir = os.path.dirname(local_playlist_path)
                    if not os.path.exists(local_playlist_dir):
                        os.makedirs(local_playlist_dir)

                    # Save modified playlist locally
                    with open(local_playlist_path, "wb") as f:  # write as bytes
                        if isinstance(playlist_content, str):
                            f.write(playlist_content.encode('utf-8'))
                        else:
                            f.write(playlist_content)
                    logging.info(f"Playlist {blob_name} downloaded and modified.")

                except exceptions.GoogleAPIError as e:
                    logging.error(f"Error processing playlist {blob_name}: {e}")
                    raise
    
        logging.info("HLS Playlist processing completed successfully.")
        return signed_urls

    except Exception as e:
        logging.error(f"An unexpected error occurred: {e}")
        return None



def delete_local_folder(folder_path):
    """Deletes a local folder if it exists.

    Args:
        folder_path (str): The path to the folder to delete.
    """
    try:
        if os.path.exists(folder_path):
            shutil.rmtree(folder_path)
            logging.info(f"Deleted folder: {folder_path}")
            signed_urls = download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, local_output_folder=local_output_folder)
            if signed_urls:
                logging.info("Playlists downloaded and modified successfully.")
                try:
                    process_gcs_bucket_folder(bucket_names, gcs_folders, local_folders)
                    logging.info("GCS Folder processing completed successfully.")
                except Exception as e:
                    logging.error(f"GCS Folder processing failed: {e}")
        else:
            logging.info(f"Folder {folder_path} does not exist.")
            print(bucket_name, hls_root_directory, service_account_key_path)
            signed_urls = download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, local_output_folder=local_output_folder)
            if signed_urls:
                logging.info("Playlists downloaded and modified successfully.")
                try:
                    process_gcs_bucket_folder(bucket_names, gcs_folders, local_folders)
                    logging.info("GCS Folder processing completed successfully.")
                except Exception as e:
                    logging.error(f"GCS Folder processing failed: {e}")
    except Exception as e:
        logging.error(f"Error deleting folder {folder_path}: {e}")
        

bucket_name = "planetcloud"
service_account_key_path = "C:/Users/gairo/Downloads/hls.js/demo/key.json"  # Replace with your key path
hls_root_directory = "Durian/"
local_output_folder = "hlss"

def your_function():
    try:
        delete_local_folder(local_output_folder)
        print(f"Function executed at: {time.strftime('%Y-%m-%d %H:%M:%S')}")
    except Exception as e:
        logging.error(f"HLS Playlist processing failed: {e}")
        print(f"Function executed at: {time.strftime('%Y-%m-%d %H:%M:%S')}")
    # Add your desired code here.
    # Example:
    #  Perform some calculations, data processing, etc.

def run_periodically(interval, function):
    """
    Runs the given function at the specified interval.

    Args:
        interval: The interval in seconds.
        function: The function to run.
    """
    def loop():
        while True:
            function()
            time.sleep(interval)

    thread = threading.Thread(target=loop)
    thread.daemon = True  # Allow program to exit even if thread is running
    thread.start()

if __name__ == "__main__":
    run_periodically(30, your_function)

    # Keep the main thread alive (optional, depending on your application).
    # If your application has other tasks, you may not need this.
    try:
        while True:
            time.sleep(1) # sleep for a short time. This keeps the main thread alive.
    except KeyboardInterrupt:
        print("Program terminated by user.")
