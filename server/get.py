import requests
import json

api_key_hash = "abba271e8bcf552bbd2e86a434a9a5d9"
password = "mysecretpassword"  # Replace
url = "http://127.0.0.1:5000/get_key"  # Replace with your server's address

data = {"api_key_hash": api_key_hash, "password": password}

# First attempt (successful)
response = requests.post(url, json=data)
if response.status_code == 200:
    encrypted_key = response.json()["encrypted_key"]
    print(f"Encrypted key: {encrypted_key}")
    # Decryption code here
else:
    print(f"Error: {response.status_code}, {response.json()}")

# Second attempt (forbidden)
response = requests.post(url, json=data)
if response.status_code == 200:
    encrypted_key = response.json()["encrypted_key"]
    print(f"Encrypted key: {encrypted_key}")
    # Decryption code here.
else:
    print(f"Error: {response.status_code}, {response.json()}")  # Will print 403