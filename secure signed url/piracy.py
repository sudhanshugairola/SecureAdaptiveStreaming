import subprocess
import json
from datetime import datetime, timedelta
from typing import Dict, List, Optional
import os
import sys

def analyze_gcp_bucket_logs(
    project_id: str,
    bucket_name: str,
    time_range_hours: int = 24,
    ip_address_to_check: Optional[str] = None,
    service_account_key_path: Optional[str] = None,
) -> Dict[str, List[Dict]]:
    """
    Analyzes GCP bucket logs to identify potential content downloading based on user IP address.
    It focuses on identifying GET requests with response sizes, which indicate data transfer.

    Args:
        project_id: The ID of your GCP project.
        bucket_name: The name of the GCS bucket to analyze.
        time_range_hours: The time range for log analysis in hours.
        ip_address_to_check: Optional IP address to filter the results. If None, all IPs are analyzed.
        service_account_key_path: Optional path to the service account key file.  If provided,
            the script will authenticate using this key.

    Returns:
        A dictionary where keys are IP addresses and values are lists of log entries
        indicating potential download activity.  Returns an empty dict if no activity
        is found or if there's an error.
    """
    # Calculate the time range for the log query
    end_time = datetime.utcnow()
    start_time = end_time - timedelta(hours=time_range_hours)
    time_filter = (
        f'timestamp >= "{start_time.strftime("%Y-%m-%dT%H:%M:%S.%fZ")}" AND '
        f'timestamp <= "{end_time.strftime("%Y-%m-%dT%H:%M:%S.%fZ")}"'
    )

    # Construct the log query.  This query specifically looks for GET requests
    # and filters out log entries that indicate data transfer.
    query = (
        f'resource.type="gcs_bucket" AND '
        f'resource.labels.bucket_name="{bucket_name}" AND '
        f'{time_filter} AND '
        'httpRequest.requestMethod="GET" AND '
        'httpRequest.responseSize > 0'  # Include only requests with a response size
    )

    # Add IP address filter if provided
    if ip_address_to_check:
        query += f' AND httpRequest.remoteIp="{ip_address_to_check}"'

    # Construct the gcloud logging command.  Include the project ID here.
    command = [
        "gcloud",
        "logging",
        "read",
        query,
        "--format=json",
        f"--project={project_id}",
    ]

    # Authenticate with the service account if a key path is provided.
    if service_account_key_path:
        auth_command = [
            "gcloud",
            "auth",
            "activate-service-account",
            "--key-file",
            service_account_key_path,
        ]
        try:
            # Use shell=True to allow the shell to resolve the path to gcloud.
            subprocess.run(auth_command, check=True, capture_output=True, shell=True)
            print(f"Authenticated using service account key: {service_account_key_path}")
        except subprocess.CalledProcessError as e:
            print(f"Error authenticating with service account: {e}")
            print(f"Command: {e.cmd}")
            print(f"Return code: {e.returncode}")
            print(f"Output: {e.output}")
            print(f"Stderr: {e.stderr}")
            return {}

    try:
        # Execute the command and capture the output
        # Use subprocess.run with shell=True.  This can sometimes resolve issues with finding the executable.
        result = subprocess.run(command, capture_output=True, text=True, check=True, shell=True)
        logs = result.stdout
        errors = result.stderr

        if errors:
            print(f"Error from gcloud logging: {errors}")
            # Check for common errors and provide more specific guidance.
            if "INVALID_ARGUMENT" in errors:
                print(
                    "It seems there is an issue with the logging query.  Double check the field names and syntax.\n"
                    "Also, ensure that the required logs are actually being generated and captured by GCP."
                )
            if "PERMISSION_DENIED" in errors:
                print(
                    "Permission error when accessing logs.  Make sure the account you are using has the\n"
                    "`roles/logging.viewer` role (or a broader role with logging permissions) for the project."
                )
            return {}

        # Parse the JSON output
        try:
            log_entries = json.loads(logs) if logs else []
        except json.JSONDecodeError as e:
            print(f"Error decoding JSON: {e}")
            print(f"Raw log output: {logs}")  # Print the raw logs to help debug
            return {}  # Return an empty dictionary on JSON decode error.

    except subprocess.CalledProcessError as e:
        print(f"Error executing gcloud command: {e}")
        print(f"Command: {e.cmd}")
        print(f"Return code: {e.returncode}")
        print(f"Output: {e.output}")
        print(f"Stderr: {e.stderr}")
        return {}  # Return empty dict on error

    # Process the log entries
    ip_activity: Dict[str, List[Dict]] = {}
    for entry in log_entries:
        try:
            ip_address = entry["httpRequest"]["remoteIp"]
            #  Only include entries with a non-zero responseSize.  This is crucial
            #  for identifying actual data transfer.
            if entry["httpRequest"]["responseSize"] > 0:
                if ip_address not in ip_activity:
                    ip_activity[ip_address] = []
                ip_activity[ip_address].append(entry)
        except KeyError as e:
            print(f"KeyError: {e} in log entry: {entry}")
            # Log the error and continue processing other entries.  Don't let one
            # bad entry derail the whole process.
            continue
        except Exception as e:
            print(f"An unexpected error occurred: {e}")
            print(f"Problematic log entry: {entry}")
            return {}

    return ip_activity
def main():
    """
    Main function to run the log analysis and print the results.
    """
    project_id = "planet-clouds"  # Replace with your GCP project ID
    bucket_name = "planetcloud"  # Replace with your GCS bucket name
    time_range_hours = 24  # Analyze logs for the last 24 hours
    ip_address_to_check = "103.183.32.244"  # Filter for the specified IP address
    service_account_key_path = "C:/Users/gairo/Downloads/hls.js/demo/key.json" # Path to key

    print(f"Analyzing logs for bucket: {bucket_name}, project: {project_id}, for the last {time_range_hours} hours.")
    if ip_address_to_check:
        print(f"Filtering for IP address: {ip_address_to_check}")

    ip_activity = analyze_gcp_bucket_logs(project_id, bucket_name, time_range_hours, ip_address_to_check, service_account_key_path)

    if not ip_activity:
        print("No download activity found in the specified time range, or error retrieving logs.")
        return

    print("Download activity detected:")
    for ip, entries in ip_activity.items():
        print(f"  IP Address: {ip}")
        for entry in entries:
            timestamp = entry["timestamp"]
            object_name = entry["resource"]["labels"]["object_id"]  # Get the object name
            response_size = entry["httpRequest"]["responseSize"]
            print(f"    Timestamp: {timestamp}, Object: {object_name}, Size: {response_size} bytes")

if __name__ == "__main__":
    main()

