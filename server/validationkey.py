from flask import Flask, jsonify, request
from flask_cors import CORS  # Import the CORS library

app = Flask(__name__)
CORS(app)  # Enable CORS for all routes

def parse_key_file(filepath):
    """Parses a key.txt file and returns a list of dictionaries."""
    keys = []
    try:
        with open(filepath, 'r') as f:
            for line in f:
                line = line.strip()
                if line:
                    parts = line.split(', ')
                    if len(parts) == 3:
                        label = parts[0].split(': ')[1]
                        key_id = parts[1].split(': ')[1]
                        key = parts[2].split(': ')[1]
                        keys.append({
                            'label': label,
                            'key_id': key_id,
                            'key': key
                        })
    except FileNotFoundError:
        return None  # Or handle the error as needed
    return keys

@app.route('/keys', methods=['GET'])
def get_keys():
    """Returns the parsed keys from key.txt as JSON."""
    filepath = "D:/StreamFab/Netflix/project/test keys.txt"  # Replace with the actual filepath if needed.
    keys = parse_key_file(filepath)

    if keys is None:
        return jsonify({'error': 'Key file not found'}), 404

    return jsonify(keys)

@app.route('/keys/<string:label>', methods=['GET'])
def get_key_by_label(label):
    """Returns the key based on the provided label."""
    filepath = "D:/StreamFab/Netflix/project/test keys.txt"
    keys = parse_key_file(filepath)

    if keys is None:
        return jsonify({'error': 'Key file not found'}), 404

    for key_data in keys:
        if key_data['label'].lower() == label.lower():
            return jsonify(key_data)

    return jsonify({'error': 'Key not found for the given label'}), 404

if __name__ == '__main__':
    app.run(debug=True) #remove debug=true in production