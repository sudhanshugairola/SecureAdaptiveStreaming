import re
import uuid
import pyrebase  # Use pyrebase4 library
from datetime import datetime, timedelta
import time
import logging
import os
from google.cloud import storage
from google.api_core import exceptions
import shutil

# --- Configuration ---
# User-provided Firebase configuration
firebase_config = {
    "apiKey": "",
    "authDomain": "",
    "databaseURL": "",
    "projectId": "",
    "storageBucket": "",
    "messagingSenderId": "",
    "appId": "",
    "measurementId": ""
}
# Path to the users node in your database
USERS_NODE_PATH = 'videourl'
# The URL/Path to set when a user is outdated
# Time threshold in seconds
TIME_THRESHOLD_SECONDS = 30
# Timestamp format used in the database
TIMESTAMP_FORMAT = '%Y-%m-%d – %H:%M:%S'  # Note the en dash '–'

# --- Logging Setup ---
logging.basicConfig(level=logging.INFO,
                    format='%(asctime)s - %(levelname)s - %(message)s')


# --- Firebase Initialization ---
db = None  # Initialize db to None
try:
    # Initialize Pyrebase
    firebase = pyrebase.initialize_app(firebase_config)
    # Get database reference
    db = firebase.database()
    logging.info("Pyrebase initialized successfully.")
except Exception as e:
    logging.error(f"Error initializing Pyrebase: {e}")
    exit()  # Exit if initialization fails. Important for a script.

# --- GCS Functions ---
def delete_gcs_folder(bucket_name, folder_path, service_account_key_path):
    """
    Deletes a folder and all its contents from Google Cloud Storage.

    Args:
        bucket_name (str): The name of the GCS bucket.
        folder_path (str): The path of the folder to delete (e.g., 'my-folder/').
        service_account_key_path (str): Path to the service account key JSON file.
    """
    try:
        storage_client = storage.Client.from_service_account_json(service_account_key_path)
        bucket = storage_client.bucket("publicstream")
        blobs = bucket.list_blobs(prefix=folder_path)

        for blob in blobs:
            blob.delete()
            logging.info(f"Deleted blob: {blob.name}")

        logging.info(f"Deleted folder '{folder_path}' and all its contents from bucket '{bucket_name}'.")

    except Exception as e:
        logging.error(f"Error deleting folder '{folder_path}': {e}")
        raise  # Re-raise the exception to be handled by the caller

# --- Main Logic ---
def check_and_update_users():
    """
    Fetches users using Pyrebase, checks their timestamps, and updates outdated ones.
    Handles potential errors robustly, including network errors and data format issues.
    This version assumes that each user_id has a 'urlid' child, which contains
    the 'timestamp', 'playerId', and 'url' fields.
    """
    global db
    if db is None:
        logging.error("Database reference not initialized. Exiting.")
        return

    # Generate uuid_foldername inside the function
    uuid_foldername = str(uuid.uuid4())

    try:
        # Get a reference to the users node and fetch data
        try:
            users_data = db.child(USERS_NODE_PATH).get().val()
        except Exception as e:
            logging.error(f"Error fetching data from Firebase: {e}")
            return  # Exit the function on a database read error

        # Check if data was actually retrieved
        if not users_data:
            logging.info(
                f"No data found at node '{USERS_NODE_PATH}' or the node is empty.")
            return

        # Ensure the retrieved data is a dictionary
        if not isinstance(users_data, dict):
            logging.error(
                f"Data at node '{USERS_NODE_PATH}' is not in the expected dictionary format (user_id: data). Found type: {type(users_data)}")
            return

        logging.info(f"Checking {len(users_data)} users...")
        current_time = datetime.now()
        updates_made = 0
        hls_root_directory = None  # Initialize hls_root_directory
        old_folder_name = None  # Initialize hls_root_directory
        # Iterate through each user
        for user_id, user_data in users_data.items():
            # Ensure the data for each user is a dictionary.
            if not isinstance(user_data, dict):
                logging.warning(
                    f"Skipping invalid entry for user_id: {user_id} (expected a dictionary, got {type(user_data)})")
                continue

            #  Get the 'urlid' data.  Now the script expects a nested 'urlid'
            urlid_data = user_data.get('urlid')

            if not urlid_data:
                logging.warning(f"Skipping user {user_id}: Missing 'urlid' data.")
                continue

            if not isinstance(urlid_data, dict):
                logging.warning(
                    f"Skipping user {user_id}:  'urlid' is not a dictionary.")
                continue
            # Safely get the timestamp and player ID.
            timestamp_str = urlid_data.get('timestamp')
            lasttimestamp_str = urlid_data.get('lastime')
            player_id = urlid_data.get('playerId',
                                        'N/A')  # Default to 'N/A' if missing
            hls_root_directory = urlid_data.get(
                'masterurl')  # get masterurl
            old_folder_name = urlid_data.get('folder') # get folder name to delete
            if hls_root_directory:
                hls_root_directory = f"{hls_root_directory}".replace(
                    "/planetcloud/", "").replace(
                    "master.m3u8", "")

            if not timestamp_str:
                logging.warning(
                    f"Skipping user {user_id} (playerId: {player_id}): Missing 'timestamp' field.")
                continue
            if not lasttimestamp_str:
                logging.warning(
                    f"Skipping user {user_id} (playerId: {player_id}): Missing 'lasttimestamp' field.")
                continue
            if not hls_root_directory:
                logging.warning(
                    f"Skipping user {user_id} (playerId: {player_id}): Missing or invalid 'masterurl' field.")
                continue

            try:
                # Parse the timestamp string into a datetime object
                user_timestamp = datetime.strptime(
                    timestamp_str, TIMESTAMP_FORMAT)
                user_lasttimestamp = datetime.strptime(
                    lasttimestamp_str, TIMESTAMP_FORMAT)
                time_difference = current_time - user_timestamp
                if current_time <= user_lasttimestamp: # Skip or delete
                # Check if the difference exceeds the threshold
                    if time_difference > timedelta(seconds=TIME_THRESHOLD_SECONDS):
                        logging.info(
                            f"User {user_id} (playerId: {player_id}) is outdated (timestamp: {timestamp_str}). Updating...")

                        # Prepare the data to update
                        new_timestamp_str = current_time.strftime(
                            TIMESTAMP_FORMAT)
                        new_url = f"https://storage.googleapis.com/publicstream/{uuid_foldername}/master.m3u8"
                        update_payload = {
                            'url': new_url,
                            "folder": uuid_foldername,
                            "status": "done",
                            'timestamp': new_timestamp_str
                        }
                        try:
                            if old_folder_name:
                                shutil.rmtree(old_folder_name, ignore_errors=True)
                                print(f"Folder '{old_folder_name}' and its contents deleted.")
                        except Exception as e:
                            print(f"Error deleting folder '{old_folder_name}': {e}")
                        try:
                            # Delete the old folder in GCS if it exists
                            if old_folder_name:
                                delete_gcs_folder(bucket_name, old_folder_name, service_account_key_path)
                                logging.info(f"Deleted old folder: {old_folder_name} from GCS")
                        except Exception as e:
                            logging.error(f"Error deleting old folder '{old_folder_name}' from GCS: {e}")
                            # Consider whether to continue or stop processing if folder deletion fails
                            #  For now, log and continue, but you might want to re-raise or take other action
                            logging.error(f"Not updating Firebase for user {user_id} due to GCS folder deletion failure.")
                            continue
                        try:
                            signed_urls = download_and_modify_hls_playlists(bucket_name, hls_root_directory,
                                                                            service_account_key_path,
                                                                            local_output_folder=uuid_foldername)  # Pass uuid_foldername
                            if signed_urls:
                                logging.info("Playlists downloaded and modified successfully.")
                                try:
                                    process_gcs_bucket_folder("publicstream", uuid_foldername, uuid_foldername)  # Pass uuid_foldername
                                    logging.info("GCS Folder processing completed successfully.")
                                    # Update the data *within* the 'urlid'  NOW THIS HAPPENS AFTER successful processing
                                    db.child(USERS_NODE_PATH).child(user_id).child(
                                        'urlid').update(update_payload)
                                    updates_made += 1
                                except Exception as e:
                                    logging.error(f"GCS Folder processing failed: {e}")
                                    # IMPORTANT:  Consider *not* updating Firebase if GCS processing fails.
                                    #          You might want to log this and/or notify someone.
                                    logging.error(f"Not updating Firebase for user {user_id} due to GCS processing failure.")
                                    continue # Go to the next user.  Don't update this user's record.

                        except Exception as e:
                            logging.error(
                                f"Error updating user {user_id} (playerId: {player_id}): {e}")

            except ValueError:
                logging.warning(
                    f"Skipping user {user_id} (playerId: {player_id}): Invalid timestamp format '{timestamp_str}'. Expected format: '{TIMESTAMP_FORMAT}'.")
            except Exception as e:
                logging.error(
                    f"An unexpected error occurred while processing user {user_id} (playerId: {player_id}): {e}")

        logging.info(f"\nCheck complete. {updates_made} users updated.")

    except Exception as e:
        logging.error(f"An unexpected error occurred during the check: {e}")

logging.basicConfig(level=logging.INFO,
                    format='%(asctime)s - %(levelname)s - %(message)s')
service_account_key_path = "D:/New_folder\Docs/rearch work/secure signed url/planet-clouds-19237283db78.json"  # Replace with your key path
storage_client = storage.Client.from_service_account_json(service_account_key_path)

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
                local_file_path = os.path.join(root, filename)
                relative_path = os.path.relpath(local_file_path, local_folders)
                blob_name = os.path.join(gcs_folders, relative_path).replace("\\", "/")  # Handles windows pathing.
                blob = bucket.blob(blob_name)
                try:
                    # Set cache_control property BEFORE uploading
                    blob.cache_control = "no-store"
                    blob.upload_from_filename(local_file_path)
                    logging.info(
                        f"Uploaded {relative_path} to {blob_name} in bucket {bucket_names} with Cache-Control: no-store")
                except exceptions.GoogleAPIError as e:
                    logging.error(f"Error uploading {relative_path}: {e}")
                    raise

        # Check for and delete GCS files that are not present locally and also not master.m3u8
        gcs_files = {blob.name.replace(gcs_folders, ""): blob for blob in bucket.list_blobs(prefix=gcs_folders)}
        local_files = set()
        for root, _, files in os.walk(local_folders):
            for filename in files:
                if filename != "master.m3u8":  # skip master.m3u8 for local file set creation.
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



def download_and_modify_hls_playlists(bucket_name, hls_root_directory, service_account_key_path, expiration_seconds=40,
                                        local_output_folder="modified_hls"):
    """
    Downloads HLS playlists, modifies media playlists, and preserves master.m3u8.

    Args:
        bucket_name (str): The name of your Cloud Storage bucket.
        hls_root_directory (str): The root directory containing HLS subfolders.
        service_account_key_path (str): Path to your service account key JSON file.
        expiration_seconds (int): The number of seconds the signed URLs are valid. Defaults to 15.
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
                        init_m4s_signed_url = None

                        for i, line in enumerate(lines):
                            if "#EXT-X-DISCONTINUITY" in line:
                                new_lines.append(line)  # Keep the discontinuity tag
                                continue

                            # Handle #EXT-X-KEY tag, use regex to match the URI
                            key_match = re.search(r'#EXT-X-KEY:METHOD=SAMPLE-AES-CTR,URI="[^"]*",', line)
                            if key_match:
                                new_lines.append(line) # Keep the key tag
                                continue
                            
                            # Handle #EXT-X-MAP tag
                            map_match = re.search(r'#EXT-X-MAP:URI="([^"]*)"', line)
                            if map_match:
                                init_m4s_file = map_match.group(1) # extract init.m4s
                                init_m4s_base = os.path.dirname(blob_name)
                                init_m4s_path = os.path.join(init_m4s_base, init_m4s_file).replace("\\","/")
                                for segment_blob_name, segment_url in signed_urls.items():
                                    if segment_blob_name.endswith(init_m4s_path):
                                        init_m4s_signed_url = segment_url
                                        new_lines.append(line.replace(init_m4s_file, init_m4s_signed_url))
                                        break
                                else:
                                    new_lines.append(line)
                                continue

                            segment_filename = os.path.basename(line)
                            segment_base = os.path.dirname(blob_name)
                            segment_path = os.path.join(segment_base, segment_filename).replace("\\","/")
                            for segment_blob_name, segment_url in signed_urls.items():
                                if segment_blob_name.endswith(segment_path):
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

bucket_name = "planetcloud"

# --- Run the check ---
if __name__ == "__main__":
    check_and_update_users()

    # Optional: Uncomment the following block to keep the script running
    # and perform checks continuously.
    print("\nStarting continuous checks...")
    while True:
        check_and_update_users()
        # time.sleep(5)
