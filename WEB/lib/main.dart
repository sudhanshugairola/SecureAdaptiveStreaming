import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:research/player.dart'; // Import the player.dart file
import 'package:research/loading.dart';
import 'detect.dart'; // Import the detect.dart file

// Replace with your Firebase configuration.
final firebaseConfig = FirebaseOptions(
  apiKey: "AIzaSyD67q7Rsu5gmGiZfbXqd1uq3EpwR0i30nE",
  authDomain: "planet-clouds.firebaseapp.com",
  databaseURL: "https://planet-clouds-default-rtdb.asia-southeast1.firebasedatabase.app",
  projectId: "planet-clouds",
  storageBucket: "planet-clouds.appspot.com",
  messagingSenderId: "283652005736",
  appId: "1:283652005736:web:471acf4d6ba148aa6180dd",
  measurementId: "G-BD590W5ZSL",
);

final GoogleSignIn _googleSignIn = GoogleSignIn(
  clientId: 'AIzaSyD67q7Rsu5gmGiZfbXqd1uq3EpwR0i30nE.apps.googleusercontent.com',
);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize Firebase.
  await Firebase.initializeApp(options: firebaseConfig);
  runApp(MyApp());
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Google and Email Login App',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        fontFamily: 'Inter', // Consistent font
      ),
      // CHANGE START: Use StreamBuilder to check login status
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          // 1. If the auth state is still loading, show a spinner
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          // 2. If we have data (a user), go straight to Home
          if (snapshot.hasData) {
            return HomePage();
          }

          // 3. Otherwise, go to Login
          return LoginPage();
        },
      ),
      // CHANGE END
    );
  }
}

class LoginPage extends StatefulWidget {
  @override
  _LoginPageState createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  bool _isLoading = false;
  String _errorMessage = '';

  // Form controllers for email and password
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isCreatingAccount = false; // Track if it's login or register

  // Function to handle Google Sign-In
  Future<void> _handleSignInWithGoogle() async {
    if (_isLoading) return; // Prevent multiple sign-in attempts

    setState(() {
      _isLoading = true;
      _errorMessage = ''; // Clear any previous error message
    });

    try {
      // Initiate Google Sign In
      final GoogleSignInAccount? googleSignInAccount = await _googleSignIn.signIn();

      if (googleSignInAccount == null) {
        // User cancelled the sign-in process
        setState(() {
          _isLoading = false;
          _errorMessage = 'Google sign-in was cancelled.';
        });
        return; // Important: Exit the function
      }

      // Get authentication details
      final GoogleSignInAuthentication googleSignInAuthentication =
      await googleSignInAccount.authentication;

      // Create an AuthCredential from the Google sign-in details
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleSignInAuthentication.accessToken,
        idToken: googleSignInAuthentication.idToken,
      );

      // Sign in to Firebase with the Google credential
      // Note: We don't need to manually navigate here anymore because
      // the StreamBuilder in MyApp will detect the login and switch pages automatically.
      await _auth.signInWithCredential(credential);

    } catch (error) {
      // Handle errors during the sign-in process
      print('Error signing in with Google: $error');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to sign in with Google. Please check your internet connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false; // Ensure loading indicator is turned off
        });
      }
    }
  }

  // Function to handle Email/Password Sign In and Sign Up
  Future<void> _handleEmailSignIn() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      if (_isCreatingAccount) {
        // Create a new user account
        await _auth.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
      } else {
        // Sign in with email and password
        await _auth.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
      }
      // No manual navigation needed; StreamBuilder handles it.
    } on FirebaseAuthException catch (e) {
      // Handle Firebase authentication errors
      print('Firebase Auth Exception: ${e.message}, code: ${e.code}');
      setState(() {
        _isLoading = false;
        switch (e.code) {
          case 'invalid-email':
            _errorMessage = 'Invalid email address.';
            break;
          case 'user-disabled':
            _errorMessage = 'This account has been disabled.';
            break;
          case 'user-not-found':
            _errorMessage = 'No user found with this email.';
            break;
          case 'wrong-password':
            _errorMessage = 'Incorrect password.';
            break;
          case 'email-already-in-use':
            _errorMessage = 'Email address is already in use.';
            break;
          case 'operation-not-allowed':
            _errorMessage = 'Email/password sign-in is not enabled.';
            break;
          case 'weak-password':
            _errorMessage = 'Password should be at least 6 characters.';
            break;
          default:
            _errorMessage = 'An error occurred. Please try again.';
        }
      });
    } catch (error) {
      // Handle other types of errors
      print('Error signing in with Email/Password: $error');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to sign in. Please check your information and try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // NOTE: You can remove this function or keep it unused,
  // as the StreamBuilder in MyApp handles the routing now.
  void _navigateToHomePage() {
    // Navigator.pushReplacement(
    //   context,
    //   MaterialPageRoute(builder: (context) => HomePage()),
    // );
  }

  @override
  void dispose() {
    //Important: Dispose the controllers
    _emailController.dispose();
    _passwordController.dispose();
    _googleSignIn.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100], // Light background for the login page
      appBar: AppBar(
        title: const Text('Login', style: TextStyle(fontFamily: 'Inter')), // Consistent font
        centerTitle: true,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: SingleChildScrollView( // Added SingleChildScrollView for better overflow handling
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Improved UI elements
                if (_isLoading) const CircularProgressIndicator(), // Show loading indicator
                if (_errorMessage.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16.0),
                    padding: const EdgeInsets.all(12.0),
                    decoration: BoxDecoration(
                      color: Colors.red[100], // Light red for error background
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(color: Colors.red[400]!),
                    ),
                    child: Text(
                      _errorMessage,
                      style: const TextStyle(color: Colors.red, fontFamily: 'Inter'), // Consistent font
                      textAlign: TextAlign.center,
                    ),
                  ),
                // Email and Password Fields
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'Email',
                    hintText: 'Enter your email',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                    prefixIcon: const Icon(Icons.email),
                  ),
                  style: const TextStyle(fontFamily: 'Inter'),
                ),
                const SizedBox(height: 12.0),
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    hintText: 'Enter your password',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                    prefixIcon: const Icon(Icons.lock),
                  ),
                  style: const TextStyle(fontFamily: 'Inter'),
                ),
                const SizedBox(height: 20.0),
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleEmailSignIn,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14.0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.0), // Rounded corners for button
                    ),
                    backgroundColor: Colors.blue, // Blue is good for login buttons
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 18), // Consistent font and size
                  ),
                  child: Text(_isCreatingAccount ? 'Create Account' : 'Login'),
                ),
                const SizedBox(height: 12.0),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _isCreatingAccount = !_isCreatingAccount;
                    });
                  },
                  child: Text(
                    _isCreatingAccount
                        ? 'Already have an account? Login'
                        : 'Create an account',
                    style: const TextStyle(fontFamily: 'Inter'),
                  ),
                ),
                const SizedBox(height: 20.0),
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleSignInWithGoogle,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14.0),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10.0), // Rounded corners for button
                    ),
                    backgroundColor: Colors.red, // Google sign-in color
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 18), // Consistent font and size
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // You can add a Google icon here if you have it as an asset.
                      const Text('Sign in with Google'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'By signing in, you agree to our Terms of Service and Privacy Policy.',
                  style: TextStyle(fontSize: 12, color: Colors.grey, fontFamily: 'Inter'), // Consistent font
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Home', style: TextStyle(fontFamily: 'Inter')), // Consistent font
        actions: [
          IconButton(
            icon: const Icon(Icons.exit_to_app),
            onPressed: () async {
              await _auth.signOut();
              // No manual navigation needed; StreamBuilder handles it.
            },
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              const Text(
                'Successfully logged in!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, fontFamily: 'Inter'), // Consistent font
              ),
              const SizedBox(height: 12),
              Text(
                'Email: ${_auth.currentUser?.email ?? "N/A"}',
                style: const TextStyle(fontSize: 16, fontFamily: 'Inter'), // Consistent font
              ),
              Text(
                'Name: ${_auth.currentUser?.displayName ?? "N/A"}',
                style: const TextStyle(fontSize: 16, fontFamily: 'Inter'), // Consistent font
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => VideoLoadingScreen(
                        foldername: "Durian",
                        userEmail: _auth.currentUser!.email.toString().replaceAll('.', '_'),
                      ),
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Play Video - Durian', style: TextStyle(fontSize: 18, fontFamily: 'Inter')), // Consistent font
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => WidevineSecurityLevelPage()
                    ),
                  );
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Play Video - Family Pack', style: TextStyle(fontSize: 18, fontFamily: 'Inter')), // Consistent font
              ),
            ],
          ),
        ),
      ),
    );
  }
}