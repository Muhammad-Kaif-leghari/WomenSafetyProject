import os
import firebase_admin
from firebase_admin import credentials, auth, firestore, messaging # Added messaging
from flask import Flask, request, jsonify
from functools import wraps
from datetime import datetime # Added for timestamps

# --- Initialization ---
try:
    # Use Application Default Credentials (recommended for Cloud Run)
    cred = credentials.ApplicationDefault()
    firebase_admin.initialize_app(cred)
    print("Firebase Admin SDK initialized successfully using Application Default Credentials.")
except Exception as e:
    print(f"Error initializing Firebase Admin SDK with default credentials: {e}")
    print("Trying fallback to explicit certificate path (for local dev)...")
    
    # --- Fallback for Local Development ---
    # This checks for your local key file if the default creds fail
    # Uses the GOOGLE_APPLICATION_CREDENTIALS env var you set before
    cred_path = os.environ.get('GOOGLE_APPLICATION_CREDENTIALS')
    if cred_path and os.path.exists(cred_path):
        try:
            cred_obj = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred_obj)
            print("Firebase Admin SDK initialized successfully using local key from ENV var.")
        except Exception as e_fallback:
            print(f"Fallback initialization failed: {e_fallback}")
            print("Please ensure GOOGLE_APPLICATION_CREDENTIALS is set correctly.")
            exit(1) # Exit if Firebase can't be initialized
    else:
        print("CRITICAL ERROR: No Firebase credentials found. Exiting.")
        print("Please set the GOOGLE_APPLICATION_CREDENTIALS environment variable.")
        exit(1)


app = Flask(__name__)
db = firestore.client()

# --- Auth Decorator (No changes) ---
def firebase_auth_required(f):
    """
    A decorator to protect Flask endpoints, verifying the Firebase ID token.
    It passes the user's UID into the decorated function.
    """
    @wraps(f)
    def decorated_function(*args, **kwargs):
        token = None
        if 'Authorization' in request.headers:
            try:
                token = request.headers['Authorization'].split('Bearer ')[1]
            except IndexError:
                return jsonify({"error": "Invalid Authorization header format"}), 401

        if not token:
            return jsonify({"error": "Authorization token is missing"}), 401
        
        try:
            decoded_token = auth.verify_id_token(token)
            uid = decoded_token['uid']
            return f(uid, *args, **kwargs)
        except auth.ExpiredIdTokenError:
            return jsonify({"error": "Authorization token has expired"}), 401
        except auth.InvalidIdTokenError as e:
            return jsonify({"error": f"Invalid authorization token: {e}"}), 401
        except Exception as e:
            return jsonify({"error": f"Authentication error: {str(e)}"}), 500
    return decorated_function

# --- API Endpoints ---

@app.route('/check_contact', methods=['POST'])
@firebase_auth_required
def check_contact(uid): # uid is passed from the decorator
    try:
        data = request.get_json()
        phone = data.get('phone')

        if not phone:
            return jsonify({"error": "Phone number is required"}), 400

        users_ref = db.collection('users')
        query = users_ref.where('phone', '==', phone).limit(1).stream()
        user_doc = next(query, None) 

        if user_doc:
            user_data = user_doc.to_dict()
            return jsonify({
                "exists": True,
                "userId": user_doc.id,
                "name": user_data.get('name'),
                "phone": user_data.get('phone')
            }), 200
        else:
            return jsonify({"exists": False}), 200

    except Exception as e:
        print(f"Error in /check_contact: {e}")
        return jsonify({"error": str(e)}), 500


@app.route('/add_contact', methods=['POST'])
@firebase_auth_required
def add_contact(current_user_id): # uid is passed from the decorator
    try:
        data = request.get_json()
        contact_user_id = data.get('contactUserId')

        if not contact_user_id:
            return jsonify({"error": "contactUserId is required"}), 400

        if current_user_id == contact_user_id:
            return jsonify({"error": "You cannot add yourself as a contact"}), 400

        contact_doc_ref = db.collection('users').document(contact_user_id)
        contact_doc = contact_doc_ref.get()
        if not contact_doc.exists:
            return jsonify({"error": "The user you are trying to add does not exist"}), 404
        
        contact_data = contact_doc.to_dict()
        contacts_subcol_ref = db.collection('users').document(current_user_id).collection('trustedContacts')

        contacts_snapshot = contacts_subcol_ref.limit(3).stream()
        contact_count = len(list(contacts_snapshot))
        if contact_count >= 3:
            return jsonify({"error": "You have reached the 3 contact limit"}), 400

        existing_contact_ref = contacts_subcol_ref.document(contact_user_id)
        if existing_contact_ref.get().exists:
            return jsonify({"error": "This user is already in your contacts"}), 400

        existing_contact_ref.set({
            "name": contact_data.get('name'),
            "phone": contact_data.get('phone'),
            "addedAt": firestore.SERVER_TIMESTAMP
        })

        return jsonify({"status": "success", "message": "Contact added"}), 201

    except Exception as e:
        print(f"Error in /add_contact: {e}")
        return jsonify({"error": str(e)}), 500

# --- 🚀 NEW ENDPOINT 🚀 ---
@app.route('/update_fcm_token', methods=['POST'])
@firebase_auth_required
def update_fcm_token(current_user_id):
    """
    Updates the user's profile with their FCM token for push notifications.
    Request: { "fcmToken": "..." }
    """
    try:
        data = request.get_json()
        fcm_token = data.get('fcmToken')
        if not fcm_token:
            return jsonify({"error": "fcmToken is required"}), 400
        
        # Save the token to the user's main document
        user_ref = db.collection('users').document(current_user_id)
        user_ref.update({
            'fcmToken': fcm_token,
            'lastTokenUpdate': firestore.SERVER_TIMESTAMP
        })
        
        print(f"Updated FCM token for user {current_user_id}")
        return jsonify({"status": "success", "message": "FCM token updated"}), 200

    except Exception as e:
        print(f"Error in /update_fcm_token: {e}")
        return jsonify({"error": str(e)}), 500

# --- 🚀 NEW ENDPOINT 🚀 ---
@app.route('/panic', methods=['POST'])
@firebase_auth_required
def panic(current_user_id):
    """
    Triggers a panic alert. Saves the alert and notifies trusted contacts via FCM.
    Request: { "latitude": 31.5204, "longitude": 74.3587 }
    """
    try:
        data = request.get_json()
        latitude = data.get('latitude')
        longitude = data.get('longitude')
        
        if latitude is None or longitude is None:
            return jsonify({"error": "Latitude and longitude are required"}), 400

        # 1. Save the new alert to the user's 'alerts' subcollection
        alert_ref = db.collection('users').document(current_user_id).collection('alerts').document()
        
        # Get server timestamp
        timestamp = firestore.SERVER_TIMESTAMP
        
        alert_data = {
            'latitude': latitude,
            'longitude': longitude,
            'timestamp': timestamp,
            'active': True,
            'status': 'sent'
        }
        alert_ref.set(alert_data)
        print(f"New alert {alert_ref.id} created for user {current_user_id}")

        # 2. Get the alerter's name
        alerter_doc = db.collection('users').document(current_user_id).get()
        alerter_name = alerter_doc.to_dict().get('name', 'Someone')
        
        # 3. Get all trusted contacts
        contacts_ref = db.collection('users').document(current_user_id).collection('trustedContacts')
        contacts = contacts_ref.stream()
        
        fcm_tokens = []
        
        for contact in contacts:
            contact_id = contact.id
            
            # --- 🚀 NEW: Save to Guardian's 'receivedAlerts' ---
            # This powers the Notification Center for the guardian
            db.collection('users').document(contact_id).collection('receivedAlerts').document(alert_ref.id).set({
                'primaryUserName': alerter_name,
                'primaryUserId': current_user_id,
                'timestamp': timestamp,
                'latitude': latitude,
                'longitude': longitude,
                'alertId': alert_ref.id
            })
            # ------------------------------------------------

            # Get token for push notification
            contact_user_doc = db.collection('users').document(contact_id).get()
            if contact_user_doc.exists:
                contact_fcm_token = contact_user_doc.to_dict().get('fcmToken')
                if contact_fcm_token:
                    fcm_tokens.append(contact_fcm_token)
        
        print(f"Found {len(fcm_tokens)} tokens to notify.")

        # 4. Send FCM messages (if any tokens were found)
        if fcm_tokens:
            # Create the push notification payload
            message = messaging.MulticastMessage(
                notification=messaging.Notification(
                    title=f"🚨 Emergency Alert from {alerter_name}",
                    body="Tap to view their last known location."
                ),
                # Send data payload so the app can open the correct screen
                data={
                    'alertId': alert_ref.id,
                    'userId': current_user_id # The ID of the person in trouble
                },
                tokens=fcm_tokens,
            )
            
            # Send the messages using the correct method
            batch_response = messaging.send_each_for_multicast(message)
            print(f'Successfully sent {batch_response.success_count} messages')

        return jsonify({"status": "success", "alertId": alert_ref.id}), 201

    except Exception as e:
        print(f"Error in /panic: {e}")
        return jsonify({"error": str(e)}), 500