import 'package:flutter/material.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'package:record/record.dart';
import 'dart:io';
import 'settings_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

void main() async {
  // Ensure Flutter bindings are initialized
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    // Initialize Firebase
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    print('Firebase initialized successfully');
  } catch (e) {
    print('Firebase initialization error: $e');
    // Continue with app initialization even if Firebase fails
  }
  
  runApp(const ChatApplication());
}

class ChatApplication extends StatelessWidget {
  const ChatApplication({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chat Application',
      theme: ThemeData(
        fontFamily: 'Roboto',
        primarySwatch: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFF0A0E21),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2196F3),
          brightness: Brightness.dark,
        ),
      ),
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  bool _firebaseInitialized = false;
  bool _timerDone = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    ));

    _animationController.forward();

    _initializeFirebaseAndTimer();
  }

  Future<void> _initializeFirebaseAndTimer() async {
    // Start both Firebase initialization and timer in parallel
    Future firebaseInit = _initFirebase();
    Future timer = Future.delayed(const Duration(seconds: 3), () {
      setState(() {
        _timerDone = true;
      });
    });
    await Future.wait([firebaseInit, timer]);
    _navigateIfReady();
  }

  Future<void> _initFirebase() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      setState(() {
        _firebaseInitialized = true;
      });
    } catch (e) {
      // Optionally show an error or fallback
      setState(() {
        _firebaseInitialized = true; // Allow navigation even if failed
      });
    }
  }

  void _navigateIfReady() {
    if (_firebaseInitialized && _timerDone && !_navigated && mounted) {
      _navigated = true;
      final user = FirebaseAuth.instance.currentUser;
      
      if (user != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => WhatsAppHomePage(
              displayName: user.displayName,
            ),
          ),
        );
      } else {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => const AuthScreen(),
            transitionsBuilder: (context, animation, secondaryAnimation, child) {
              return FadeTransition(opacity: animation, child: child);
            },
            transitionDuration: const Duration(milliseconds: 500),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // WhatsApp Logo
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: Image.asset(
                      'assets/whatsapp.jpg',
                      width: 100,
                      height: 100,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                const Text(
                  'WhatsApp',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'End-to-end encrypted',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 16,
                    fontWeight: FontWeight.w300,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _signUpNameController.dispose();
    _signUpEmailController.dispose();
    _signUpPasswordController.dispose();
    _signUpConfirmPasswordController.dispose();
    super.dispose();
  }

  // Login controllers and errors
  final _loginEmailController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  String? _loginEmailError;
  String? _loginPasswordError;

  // SignUp controllers and errors
  final _signUpNameController = TextEditingController();
  final _signUpEmailController = TextEditingController();
  final _signUpPasswordController = TextEditingController();
  final _signUpConfirmPasswordController = TextEditingController();
  String? _signUpNameError;
  String? _signUpEmailError;
  String? _signUpPasswordError;
  String? _signUpConfirmPasswordError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF25D366),
              Color(0xFF128C7E),
              Color(0xFF075E54),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    // Logo and Title
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(25),
                        child: Image.asset(
                          'assets/whatsapp.jpg',
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Welcome to WhatsApp',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in to continue your conversations',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 40),

                    // Auth Card
                    Container(
                      constraints: const BoxConstraints(maxWidth: 400),
                      decoration: BoxDecoration(
                        color: Colors.grey[900],
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Tab Bar
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[900],
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(20),
                                topRight: Radius.circular(20),
                              ),
                            ),
                            child: TabBar(
                              controller: _tabController,
                              indicator: BoxDecoration(
                                color: Colors.green[800],
                                borderRadius: BorderRadius.circular(20),
                              ),
                              labelColor: Colors.white,
                              unselectedLabelColor: Colors.white54,
                              labelStyle: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                              tabs: const [
                                Tab(text: 'Login'),
                                Tab(text: 'Sign Up'),
                              ],
                            ),
                          ),

                          // Tab Views
                          SizedBox(
                            height: 500,
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                _buildLoginTab(),
                                _buildSignUpTab(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginTab() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          // Email Field
          _buildTextField(
            controller: _loginEmailController,
            label: 'Email',
            icon: Icons.email,
            errorText: _loginEmailError,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 20),

          // Password Field
          _buildTextField(
            controller: _loginPasswordController,
            label: 'Password',
            icon: Icons.lock,
            errorText: _loginPasswordError,
            isPassword: true,
          ),
          const SizedBox(height: 16),

          // Forgot Password
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                // Show dialog to enter email
                final TextEditingController resetEmailController = TextEditingController(text: _loginEmailController.text);
                String? errorText;
                await showDialog(
                  context: context,
                  builder: (context) {
                    return AlertDialog(
                      title: const Text('Reset Password'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Enter your email to receive a password reset link.'),
                          const SizedBox(height: 16),
                          TextField(
                            controller: resetEmailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: 'Email',
                              errorText: errorText,
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            final email = resetEmailController.text.trim();
                            if (email.isEmpty || !email.contains('@')) {
                              errorText = 'Please enter a valid email';
                              // Rebuild dialog with error
                              (context as Element).markNeedsBuild();
                              return;
                            }
                            try {
                              await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                              if (context.mounted) {
                                Navigator.of(context).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Password reset email sent! Check your inbox.'),
                                    backgroundColor: Colors.green,
                                  ),
                                );
                              }
                            } on FirebaseAuthException catch (e) {
                              errorText = e.message ?? 'Failed to send reset email.';
                              (context as Element).markNeedsBuild();
                            } catch (e) {
                              errorText = 'Failed to send reset email.';
                              (context as Element).markNeedsBuild();
                            }
                          },
                          child: const Text('Send'),
                        ),
                      ],
                    );
                  },
                );
              },
              child: const Text(
                'Forgot Password?',
                style: TextStyle(
                  color: Color(0xFF25D366),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Login Button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : () async {
                final email = _loginEmailController.text.trim();
                final password = _loginPasswordController.text;

                String? emailError;
                String? passwordError;

                if (email.isEmpty || !email.contains('@')) {
                  emailError = 'Please enter a valid email';
                }

                if (password.isEmpty) {
                  passwordError = 'Please enter your password';
                }

                setState(() {
                  _loginEmailError = emailError;
                  _loginPasswordError = passwordError;
                });

                if (emailError != null || passwordError != null) {
                  return;
                }

                setState(() => _isLoading = true);
                
                try {
                  // Sign in with Firebase Auth
                  final UserCredential userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
                    email: email,
                    password: password,
                  );
                  
                  // Update last seen timestamp in Firestore
                  await FirebaseFirestore.instance
                      .collection('users')
                      .doc(userCredential.user!.uid)
                      .update({
                    'lastSeen': FieldValue.serverTimestamp(),
                  });
                  
                  if (mounted) {
                    setState(() => _isLoading = false);
                    
                    // Check if email is verified
                    if (userCredential.user!.emailVerified) {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (context) => WhatsAppHomePage(
                            displayName: userCredential.user!.displayName ?? 'User',
                          ),
                        ),
                      );
                    } else {
                      // Show email verification required message
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please verify your email before signing in. Check your inbox for the verification link.'),
                          backgroundColor: Colors.orange,
                          duration: Duration(seconds: 5),
                        ),
                      );
                    }
                  }
                } on FirebaseAuthException catch (e) {
                  setState(() => _isLoading = false);
                  
                  String errorMessage = 'An error occurred. Please try again.';
                  
                  if (e.code == 'user-not-found') {
                    errorMessage = 'No user found for that email address.';
                  } else if (e.code == 'wrong-password') {
                    errorMessage = 'Wrong password provided.';
                  } else if (e.code == 'invalid-email') {
                    errorMessage = 'Please enter a valid email address.';
                  } else if (e.code == 'user-disabled') {
                    errorMessage = 'This account has been disabled.';
                  } else if (e.code == 'too-many-requests') {
                    errorMessage = 'Too many failed attempts. Please try again later.';
                  }
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$errorMessage\nError: ${e.code}'),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                } catch (e) {
                  setState(() => _isLoading = false);
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('An unexpected error occurred: $e'),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Login',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignUpTab() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          // Name Field
          _buildTextField(
            controller: _signUpNameController,
            label: 'Full Name',
            icon: Icons.person,
            errorText: _signUpNameError,
          ),
          const SizedBox(height: 20),

          // Email Field
          _buildTextField(
            controller: _signUpEmailController,
            label: 'Email',
            icon: Icons.email,
            errorText: _signUpEmailError,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 20),

          // Password Field
          _buildTextField(
            controller: _signUpPasswordController,
            label: 'Password',
            icon: Icons.lock,
            errorText: _signUpPasswordError,
            isPassword: true,
          ),
          const SizedBox(height: 20),

          // Confirm Password Field
          _buildTextField(
            controller: _signUpConfirmPasswordController,
            label: 'Confirm Password',
            icon: Icons.lock_outline,
            errorText: _signUpConfirmPasswordError,
            isPassword: true,
          ),
          const SizedBox(height: 24),

          // Sign Up Button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : () async {
                final name = _signUpNameController.text.trim();
                final email = _signUpEmailController.text.trim();
                final password = _signUpPasswordController.text;
                final confirmPassword = _signUpConfirmPasswordController.text;

                String? nameError;
                String? emailError;
                String? passwordError;
                String? confirmPasswordError;

                if (name.isEmpty) {
                  nameError = 'Please enter your name';
                }
                if (email.isEmpty || !email.contains('@')) {
                  emailError = 'Please enter a valid email';
                }
                if (password.length < 6) {
                  passwordError = 'Password must be at least 6 characters';
                }
                if (password != confirmPassword) {
                  confirmPasswordError = 'Passwords do not match';
                }

                setState(() {
                  _signUpNameError = nameError;
                  _signUpEmailError = emailError;
                  _signUpPasswordError = passwordError;
                  _signUpConfirmPasswordError = confirmPasswordError;
                });

                if (nameError != null || emailError != null || passwordError != null || confirmPasswordError != null) {
                  return;
                }

                setState(() => _isLoading = true);
                
                try {
                  // Create user with Firebase Auth
                  final UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
                    email: email,
                    password: password,
                  );
                  
                  // Update user display name
                  await userCredential.user!.updateDisplayName(name);
                  
                  // Store user profile in Firestore
                  await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
                    'uid': userCredential.user!.uid,
                    'email': email,
                    'displayName': name,
                    'photoURL': userCredential.user!.photoURL ?? '',
                    'createdAt': FieldValue.serverTimestamp(),
                    'lastSeen': FieldValue.serverTimestamp(),
                    'about': 'Hey there! I am using WhatsApp.',
                  });
                  
                  // Send email verification
                  await userCredential.user!.sendEmailVerification();
                  
                  if (mounted) {
                    setState(() => _isLoading = false);
                    
                    // Show success message
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Account created! Please check your email for verification.'),
                        backgroundColor: Colors.green,
                      ),
                    );
                    
                    // Navigate to OTP verification screen
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => OtpVerificationScreen(
                          email: email,
                          name: name,
                          user: userCredential.user!,
                        ),
                      ),
                    );
                  }
                } on FirebaseAuthException catch (e) {
                  setState(() => _isLoading = false);
                  
                  String errorMessage = 'An error occurred. Please try again.';
                  
                  if (e.code == 'weak-password') {
                    errorMessage = 'The password provided is too weak.';
                  } else if (e.code == 'email-already-in-use') {
                    errorMessage = 'An account already exists for that email.';
                  } else if (e.code == 'invalid-email') {
                    errorMessage = 'Please enter a valid email address.';
                  } else if (e.code == 'operation-not-allowed') {
                    errorMessage = 'Email/password accounts are not enabled. Please contact support.';
                  } else if (e.code == 'network-request-failed') {
                    errorMessage = 'Network error. Please check your internet connection.';
                  }
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$errorMessage\nError: ${e.code}'),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                } catch (e) {
                  setState(() => _isLoading = false);
                  
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('An unexpected error occurred: $e'),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Sign Up',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? errorText,
    bool isPassword = false,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      keyboardType: keyboardType,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          color: Colors.white70,
          fontSize: 16,
        ),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        prefixIcon: Icon(
          icon,
          color: Colors.white70,
        ),
        filled: true,
        fillColor: const Color(0xFF2A3942),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: Color(0xFF25D366),
            width: 2,
          ),
        ),
        errorText: errorText,
        errorStyle: const TextStyle(
          color: Colors.red,
          fontSize: 12,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
    );
  }
}

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final String name;
  final User user;

  const OtpVerificationScreen({
    super.key,
    required this.email,
    required this.name,
    required this.user,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final List<TextEditingController> _otpControllers = List.generate(
    6,
    (index) => TextEditingController(),
  );
  final List<FocusNode> _focusNodes = List.generate(
    6,
    (index) => FocusNode(),
  );
  
  bool _isLoading = false;
  bool _isResendLoading = false;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _startResendCooldown();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    for (var controller in _otpControllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _startResendCooldown() {
    setState(() => _resendCooldown = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCooldown > 0) {
        setState(() => _resendCooldown--);
      } else {
        timer.cancel();
      }
    });
  }

  void _resendOtp() async {
    if (_resendCooldown > 0) return;

    setState(() => _isResendLoading = true);
    
    try {
      // Resend email verification
      await widget.user.sendEmailVerification();
      
      if (mounted) {
        setState(() => _isResendLoading = false);
        _startResendCooldown();
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification email sent successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isResendLoading = false);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send verification email. Please try again.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _verifyOtp() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Reload user to get latest email verification status
      await widget.user.reload();
      final User? currentUser = FirebaseAuth.instance.currentUser;
      
      if (currentUser != null && currentUser.emailVerified) {
        if (mounted) {
          setState(() => _isLoading = false);
          
          // Show success message
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Email verified successfully!'),
              backgroundColor: Colors.green,
            ),
          );
          
          // Navigate to main app
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (context) => WhatsAppHomePage(
                displayName: widget.name,
              ),
            ),
            (route) => false,
          );
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = 'Please verify your email by clicking the link sent to your inbox.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'An error occurred. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF25D366),
              Color(0xFF128C7E),
              Color(0xFF075E54),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  children: [
                    // Back Button
                    Align(
                      alignment: Alignment.topLeft,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),

                    const SizedBox(height: 40),

                    // WhatsApp Logo
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(25),
                        child: Image.asset(
                          'assets/whatsapp.jpg',
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Title and Info
                    const Text(
                      'Verify Your Email',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'We\'ve sent a verification link to\n${widget.email}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 16,
                      ),
                    ),

                    const SizedBox(height: 8),
                    Text(
                      'Please check your inbox and click the verification link.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(height: 40),

                    // OTP Input Card
                    Container(
                      constraints: const BoxConstraints(maxWidth: 400),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          children: [
                            // Email Verification Info
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: const Color(0xFF25D366).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF25D366).withOpacity(0.3),
                                ),
                              ),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.email,
                                    color: Color(0xFF25D366),
                                    size: 40,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Check Your Email',
                                    style: TextStyle(
                                      color: Color(0xFF25D366),
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'We\'ve sent a verification link to your email address. Please check your inbox and click the link to verify your account.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            if (_errorMessage != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: Colors.red,
                                  fontSize: 14,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],

                            const SizedBox(height: 24),

                            // Verify Button
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _verifyOtp,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF25D366),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                        ),
                                      )
                                    : const Text(
                                        'I\'ve Verified My Email',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),

                            const SizedBox(height: 16),

                            // Resend OTP
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "Didn't receive the email? ",
                                  style: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 14,
                                  ),
                                ),
                                if (_resendCooldown > 0)
                                  Text(
                                    'Resend in ${_resendCooldown}s',
                                    style: TextStyle(
                                      color: Colors.grey[400],
                                      fontSize: 14,
                                    ),
                                  )
                                else
                                  TextButton(
                                    onPressed: _isResendLoading ? null : _resendOtp,
                                    child: _isResendLoading
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF25D366)),
                                            ),
                                          )
                                        : const Text(
                                            'Resend Email',
                                            style: TextStyle(
                                              color: Color(0xFF25D366),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WhatsAppHomePage extends StatefulWidget {
  final String? displayName;
  const WhatsAppHomePage({super.key, this.displayName});

  @override
  State<WhatsAppHomePage> createState() => _WhatsAppHomePageState();
}

class _WhatsAppHomePageState extends State<WhatsAppHomePage> {
  int _selectedIndex = 0;
  final List<Widget> _pages = [
    const ChatListScreen(),
    const UpdatesPage(),
    const CommunitiesPage(),
    const CallsPage(),
  ];

  void _openProfilePage() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => const ProfilePage()),
    );
    setState(() {}); // Refresh in case user updated profile
  }

  Future<void> _handleLogout() async {
    // Show confirmation dialog
    bool? shouldLogout = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF202C33),
          title: const Text(
            'Logout',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'Are you sure you want to logout?',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                'No',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Yes',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    );

    // If user confirms logout
    if (shouldLogout == true) {
      await FirebaseAuth.instance.signOut();
      if (context.mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const AuthScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    
    if (isMobile) {
      return _buildMobileLayout();
    }
    
    return _buildDesktopLayout();
  }
  
  PreferredSizeWidget? _buildMobileAppBar() {
    if (_selectedIndex == 0) { // Chats
      return AppBar(
        title: const Text('WhatsApp', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF202C33),
        elevation: 0,
        automaticallyImplyLeading: false, // No back button
        actions: [
          IconButton(icon: const Icon(Icons.camera_alt_outlined, color: Colors.white70), onPressed: () {}),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'settings') {
                 Navigator.of(context).push(
                   MaterialPageRoute(builder: (context) => const SettingsPage()),
                 );
              } else if (value == 'logout') {
                _handleLogout();
              }
            },
            icon: const Icon(Icons.more_vert, color: Colors.white70),
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'settings',
                child: Text('Settings'),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Text('Logout'),
              ),
            ],
          ),
        ],
      );
    }
    // App bar for other tabs can be defined here
    return AppBar(
      title: Text(_pages[_selectedIndex].runtimeType.toString().replaceAll('Page', '')),
      backgroundColor: const Color(0xFF202C33),
      elevation: 0,
    );
  }

  Widget _buildMobileLayout() {
    return Scaffold(
      appBar: _buildMobileAppBar(),
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      floatingActionButton: _selectedIndex == 0
          ? FloatingActionButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const NewChatScreen()),
                );
              },
              backgroundColor: const Color(0xFF00A884),
              child: const Icon(Icons.add_comment, color: Colors.white),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        onDestinationSelected: (int index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        indicatorColor: const Color(0xFF00A884),
        selectedIndex: _selectedIndex,
        destinations: const <Widget>[
          NavigationDestination(
            selectedIcon: Icon(Icons.chat_bubble),
            icon: Icon(Icons.chat_bubble_outline),
            label: 'Chats',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.update),
            icon: Icon(Icons.update_outlined),
            label: 'Updates',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.groups),
            icon: Icon(Icons.groups_outlined),
            label: 'Communities',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.call),
            icon: Icon(Icons.call_outlined),
            label: 'Calls',
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Scaffold(
      body: Row(
        children: [
          // Sidebar
          Container(
            width: 70,
            color: const Color(0xFF202C33),
            child: Column(
              children: [
                const SizedBox(height: 16),
                const CircleAvatar(
                  backgroundColor: Colors.green,
                  backgroundImage: AssetImage('assets/whatsapp.jpg'),
                ),
                const SizedBox(height: 24),
                IconButton(
                  icon: Icon(Icons.chat_bubble, color: _selectedIndex == 0 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 0),
                  tooltip: 'Chats',
                ),
                IconButton(
                  icon: Icon(Icons.update, color: _selectedIndex == 1 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 1),
                  tooltip: 'Updates',
                ),
                IconButton(
                  icon: Icon(Icons.groups, color: _selectedIndex == 2 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 2),
                  tooltip: 'Communities',
                ),
                IconButton(
                  icon: Icon(Icons.call, color: _selectedIndex == 3 ? Colors.green : Colors.white),
                  onPressed: () => setState(() => _selectedIndex = 3),
                  tooltip: 'Calls',
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.star, color: Colors.white),
                  onPressed: () {},
                  tooltip: 'Starred',
                ),
                IconButton(
                  icon: const Icon(Icons.settings, color: Colors.white),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const SettingsPage()),
                    );
                  },
                  tooltip: 'Settings',
                ),
                IconButton(
                  icon: const Icon(Icons.logout, color: Colors.white),
                  onPressed: _handleLogout,
                  tooltip: 'Logout',
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: IconButton(
                    icon: const Icon(Icons.account_circle, color: Colors.white70, size: 32),
                    onPressed: _openProfilePage,
                    tooltip: 'Profile',
                  ),
                ),
              ],
            ),
          ),
          // Main area for selected tab
          Expanded(
            child: _pages[_selectedIndex],
          ),
        ],
      ),
    );
  }
}

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final List<Map<String, dynamic>> chats = [
    {
      'avatar': 'https://randomuser.me/api/portraits/men/1.jpg',
      'name': 'Shahzaib Khan',
      'time': '10:08 PM',
      'message': 'See you at the meeting!',
      'unread': 1,
      'muted': false,
      'uid': 'user1',
      'messages': [
        {'text': 'Hi!', 'isMe': false},
        {'text': 'See you at the meeting!', 'isMe': false},
      ],
    },
    {
      'avatar': 'https://randomuser.me/api/portraits/women/2.jpg',
      'name': 'Ali Raza',
      'time': '9:52 PM',
      'message': 'Thanks!',
      'unread': 0,
      'muted': true,
      'uid': 'user2',
      'messages': [
        {'text': 'Can you send the file?', 'isMe': true},
        {'text': 'Thanks!', 'isMe': false},
      ],
    },
    {
      'avatar': '',
      'name': 'Family Group',
      'time': '9:51 PM',
      'message': 'Dinner at 8?',
      'unread': 2,
      'muted': false,
      'uid': 'group1',
      'messages': [
        {'text': 'Dinner at 8?', 'isMe': false},
      ],
    },
    {
      'avatar': '',
      'name': 'Work',
      'time': '9:42 PM',
      'message': 'Project deadline extended.',
      'unread': 0,
      'muted': true,
      'uid': 'group2',
      'messages': [
        {'text': 'Project deadline extended.', 'isMe': false},
      ],
    },
  ];

  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _isLoadingSearch = false;
  String _activeFilter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _searchUsers(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _isLoadingSearch = true;
    });

    try {
      // Get current user
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        setState(() {
          _isLoadingSearch = false;
          _searchResults = [];
        });
        return;
      }

      // Search for real Firebase users in Firestore
      List<Map<String, dynamic>> results = [];
      
      // Query Firestore for users
      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('uid', isNotEqualTo: currentUser.uid) // Exclude current user
          .get();

      // Filter users based on search query
      for (var doc in querySnapshot.docs) {
        final userData = doc.data();
        final displayName = userData['displayName'] as String? ?? '';
        final email = userData['email'] as String? ?? '';
        
        if (displayName.toLowerCase().contains(query.toLowerCase()) ||
            email.toLowerCase().contains(query.toLowerCase())) {
          results.add({
            'uid': userData['uid'],
            'email': email,
            'displayName': displayName,
            'photoURL': userData['photoURL'] as String? ?? '',
          });
        }
      }

      setState(() {
        _searchResults = results;
        _isLoadingSearch = false;
      });
    } catch (e) {
      print('Search error: $e');
      setState(() {
        _isLoadingSearch = false;
        _searchResults = [];
      });
      
      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Search failed: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _startChatWithUser(Map<String, dynamic> user) {
    final displayName = user['displayName'] as String? ?? 'Unknown User';
    final email = user['email'] as String? ?? '';
    final photoURL = user['photoURL'] as String? ?? '';
    
    // Check if chat already exists
    final existingChat = chats.where((chat) => 
        chat['name'] == displayName || 
        chat['email'] == email).toList();
    
    if (existingChat.isNotEmpty) {
      // Navigate to existing chat
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ChatDetailScreen(
            name: existingChat.first['name'],
            avatar: existingChat.first['avatar'] ?? '',
            messages: List<Map<String, dynamic>>.from(existingChat.first['messages']),
            receiverId: existingChat.first['uid'],
          ),
        ),
      );
    } else {
      // Create new chat
      final newChat = {
        'name': displayName,
        'email': email,
        'avatar': photoURL,
        'time': 'Now',
        'message': 'Start a new conversation',
        'unread': 0,
        'muted': false,
        'messages': [],
      };
      
      // Add to chats list
      setState(() {
        chats.insert(0, newChat);
      });
      
      // Navigate to new chat
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ChatDetailScreen(
            name: displayName,
            avatar: photoURL,
            messages: [],
            receiverId: 'newChat',
          ),
        ),
      );
    }
    
    // Clear search
    setState(() {
      _searchResults = [];
      _isSearching = false;
      _searchController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return isMobile ? _buildMobileChatView() : _buildDesktopChatView();
  }
  
  Widget _buildDesktopChatView() {
    return Column(
      children: [
        // Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          color: const Color(0xFF202C33),
          child: Row(
            children: [
              const Text(
                'Chats',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.white70),
                onPressed: () {},
                tooltip: 'New Chat',
              ),
              IconButton(
                icon: const Icon(Icons.filter_list, color: Colors.white70),
                onPressed: () {},
                tooltip: 'Filter',
              ),
            ],
          ),
        ),
        // Search bar
        Container(
          color: const Color(0xFF202C33),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: TextField(
            controller: _searchController,
            style: const TextStyle(color: Colors.white),
            onChanged: _searchUsers,
            decoration: InputDecoration(
              hintText: 'Search or start new chat',
              hintStyle: const TextStyle(color: Colors.white54),
              prefixIcon: const Icon(Icons.search, color: Colors.white54),
              suffixIcon: _isSearching
                  ? IconButton(
                      icon: const Icon(Icons.clear, color: Colors.white54),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchResults = [];
                          _isSearching = false;
                        });
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF2A3942),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        // Search results or chat list
        Expanded(
          child: _isSearching
              ? _buildSearchResults()
              : _buildChatList(),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final bool isSelected = _activeFilter == label;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: isSelected ? Colors.white : Colors.white70, fontWeight: FontWeight.bold)),
      selected: isSelected,
      onSelected: (bool selected) {
        if (selected) {
          setState(() {
            _activeFilter = label;
          });
        }
      },
      backgroundColor: const Color(0xFF2A3942),
      selectedColor: const Color(0xFF00A884),
      shape: const StadiumBorder(),
      showCheckmark: false,
    );
  }

  Widget _buildMobileChatView() {
    return Container(
      color: const Color(0xFF0A0E21),
      child: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              onChanged: _searchUsers,
              decoration: InputDecoration(
                hintText: 'Ask Meta AI or Search',
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIcon: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12.0),
                  child: Icon(Icons.search, color: Colors.white54),
                ),
                filled: true,
                fillColor: const Color(0xFF2A3942),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                _buildFilterChip('All'),
                const SizedBox(width: 8),
                _buildFilterChip('Unread'),
                const SizedBox(width: 8),
                _buildFilterChip('Groups'),
              ],
            ),
          ),
          // List
          Expanded(
            child: _isSearching
                ? _buildSearchResults()
                : _buildChatList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isLoadingSearch) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF25D366)),
            ),
            SizedBox(height: 16),
            Text(
              'Searching for users...',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 16,
              ),
            ),
          ],
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off,
              color: Colors.white.withOpacity(0.5),
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'No users found',
              style: TextStyle(
                color: Colors.white.withOpacity(0.7),
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Try searching with a different name or email',
              style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: _searchResults.length,
      itemBuilder: (context, index) {
        final user = _searchResults[index];
        final displayName = user['displayName'] as String? ?? 'Unknown User';
        final email = user['email'] as String? ?? '';
        final photoURL = user['photoURL'] as String? ?? '';
        
        return Container(
          color: Colors.transparent,
          child: ListTile(
            leading: CircleAvatar(
              backgroundImage: photoURL.isNotEmpty
                  ? NetworkImage(photoURL)
                  : null,
              backgroundColor: Colors.grey[700],
              child: photoURL.isEmpty
                  ? const Icon(Icons.person, color: Colors.white)
                  : null,
            ),
            title: Text(
              displayName,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              email,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF25D366),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text(
                'Chat',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            onTap: () => _startChatWithUser(user),
          ),
        );
      },
    );
  }

  Widget _buildChatList() {
    return ListView.builder(
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return chatTile(
          avatar: chat['avatar'],
          name: chat['name'],
          time: chat['time'],
          message: chat['message'],
          unread: chat['unread'],
          muted: chat['muted'],
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => ChatDetailScreen(
                  name: chat['name'],
                  avatar: chat['avatar'],
                  messages: List<Map<String, dynamic>>.from(chat['messages']),
                  receiverId: chat['uid'],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget chatTile({
    required String avatar,
    required String name,
    required String time,
    required String message,
    int unread = 0,
    bool muted = false,
    required VoidCallback onTap,
  }) {
    final Color timeColor = unread > 0 ? const Color(0xFF00A884) : Colors.white54;

    return Container(
      color: Colors.transparent,
      child: ListTile(
        leading: avatar.isNotEmpty
            ? CircleAvatar(
                backgroundImage: NetworkImage(avatar),
                radius: 24,
              )
            : CircleAvatar(
                backgroundColor: Colors.grey[700],
                radius: 24,
                child: const Icon(Icons.person, color: Colors.white),
              ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              time,
              style: TextStyle(
                color: timeColor,
                fontSize: 12,
                fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
        subtitle: Row(
          children: [
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (muted)
              const Padding(
                padding: EdgeInsets.only(left: 4.0),
                child: Icon(Icons.volume_off, color: Colors.white38, size: 16),
              ),
            if (unread > 0)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  unread.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

class ChatDetailScreen extends StatefulWidget {
  final String name;
  final String avatar;
  final List<Map<String, dynamic>> messages;
  final String receiverId;
  const ChatDetailScreen({super.key, required this.name, required this.avatar, required this.messages, required this.receiverId});

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  late List<Map<String, dynamic>> messages;
  final TextEditingController _controller = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _recordedFilePath;

  @override
  void initState() {
    super.initState();
    messages = List<Map<String, dynamic>>.from(widget.messages);
  }

  @override
  void dispose() {
    _controller.dispose();
    _audioRecorder.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        messages.add({'text': text, 'isMe': true});
        _controller.clear();
      });
    }
  }

  Future<void> _startRecording() async {
    if (await _audioRecorder.hasPermission()) {
      final directory = await Directory.systemTemp.createTemp();
      final filePath = '${directory.path}/voice_message_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(const RecordConfig(), path: filePath);
      setState(() {
        _isRecording = true;
        _recordedFilePath = filePath;
      });
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission denied'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _stopRecording() async {
    if (_isRecording) {
      final path = await _audioRecorder.stop();
      setState(() {
        _isRecording = false;
      });
      if (path != null) {
        setState(() {
          messages.add({'text': '[Voice message sent]', 'isMe': true, 'audioPath': path});
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Voice message sent!'), backgroundColor: Colors.green),
          );
        }
      }
    }
  }

  void _playVoiceMessage(String audioPath) async {
    // For demo: open the file with the default player (not in-app playback)
    // In production, use an audio player package for in-app playback
    if (await File(audioPath).exists()) {
      // You can use just_audio or audioplayers for in-app playback
      // For now, just show a snackbar
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Audio file saved at: $audioPath')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.green[800],
        title: Row(
          children: [
            widget.avatar.isNotEmpty
                ? CircleAvatar(
                    backgroundImage: NetworkImage(widget.avatar),
                    backgroundColor: Colors.grey[700],
                  )
                : CircleAvatar(
                    backgroundColor: Colors.grey[700],
                    child: const Icon(Icons.person, color: Colors.white),
                  ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(widget.name, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search Messages',
            onPressed: () {
              showSearch(
                context: context,
                delegate: MessageSearchDelegate(messages),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.call),
            tooltip: 'Voice Call',
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.videocam),
            tooltip: 'Video Call',
            onPressed: () {},
          ),
        ],
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          // WhatsApp-style encryption info banner
          Container(
            width: double.infinity,
            color: const Color(0xFF182C33),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock, color: Color(0xFF25D366), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Messages and calls are end-to-end encrypted. Only people in this chat can read, listen to, or share them.',
                    style: TextStyle(
                      color: Colors.green[200],
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      fontFamily: 'Roboto',
                      letterSpacing: 0.1,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: messages.length,
              itemBuilder: (context, index) {
                final msg = messages[index];
                if (msg.containsKey('audioPath')) {
                  // Voice message
                  return Align(
                    alignment: msg['isMe'] ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => _playVoiceMessage(msg['audioPath']),
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                        decoration: BoxDecoration(
                          color: msg['isMe'] ? Colors.green[100] : Colors.grey[800],
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.play_arrow, color: Colors.black),
                            const SizedBox(width: 8),
                            const Text('Voice message', style: TextStyle(color: Colors.black)),
                          ],
                        ),
                      ),
                    ),
                  );
                } else {
                  // Text message
                  return Align(
                    alignment: msg['isMe'] ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 14),
                      decoration: BoxDecoration(
                        color: msg['isMe']
                            ? Colors.green[100]
                            : Colors.grey[800],
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            msg['text'],
                            style: TextStyle(color: msg['isMe'] ? Colors.black : Colors.white),
                          ),
                          if (msg['isMe'])
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatTime(DateTime.now()),
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    fontSize: 10,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.check, size: 14, color: Colors.black54),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                }
              },
            ),
          ),
          Container(
            color: Colors.grey[900],
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.emoji_emotions, color: Colors.white70),
                      onPressed: () {
                        // TODO: Open emoji picker
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.attach_file, color: Colors.white70),
                      onPressed: () {
                        // TODO: Handle document/file send
                      },
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          hintText: 'Type a message',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) => _sendMessage(),
                        textInputAction: TextInputAction.send,
                      ),
                    ),
                    GestureDetector(
                      onLongPressStart: (_) => _startRecording(),
                      onLongPressEnd: (_) => _stopRecording(),
                      child: Icon(
                        Icons.mic,
                        color: _isRecording ? Colors.red : Colors.white70,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send, color: Colors.green),
                      onPressed: _sendMessage,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    // Format time as HH:mm (24-hour)
    return "${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}";
  }
}

class MessageSearchDelegate extends SearchDelegate<String> {
  final List<Map<String, dynamic>> messages;

  MessageSearchDelegate(this.messages);

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
        },
      ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, '');
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults();
  }

  Widget _buildSearchResults() {
    if (query.isEmpty) {
      return const Center(
        child: Text('Type to search messages'),
      );
    }

    final filteredMessages = messages.where((message) {
      if (message.containsKey('audioPath')) {
        return false; // Skip voice messages in text search
      }
      final text = message['text']?.toLowerCase() ?? '';
      return text.contains(query.toLowerCase());
    }).toList();

    if (filteredMessages.isEmpty) {
      return const Center(
        child: Text('No messages found'),
      );
    }

    return ListView.builder(
      itemCount: filteredMessages.length,
      itemBuilder: (context, index) {
        final message = filteredMessages[index];
        return ListTile(
          leading: Icon(
            message['isMe'] ? Icons.person : Icons.person_outline,
            color: message['isMe'] ? Colors.green : Colors.grey,
          ),
          title: Text(
            message['text'],
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: message['isMe'] ? Colors.green : Colors.black,
            ),
          ),
          subtitle: Text(
            message['isMe'] ? 'You' : 'Other',
            style: TextStyle(
              color: message['isMe'] ? Colors.green : Colors.grey,
            ),
          ),
          onTap: () {
            // You could scroll to this message in the chat
            close(context, message['text']);
          },
        );
      },
    );
  }
}

class UserSearchDelegate extends SearchDelegate<String> {
  final List<Map<String, dynamic>> users;
  final Function(Map<String, dynamic>) onUserSelected;

  UserSearchDelegate(this.users, this.onUserSelected);

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
        },
      ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, '');
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults();
  }

  Widget _buildSearchResults() {
    final filteredUsers = users.where((user) {
      final name = user['displayName']?.toLowerCase() ?? '';
      final about = user['about']?.toLowerCase() ?? '';
      return name.contains(query.toLowerCase()) || about.contains(query.toLowerCase());
    }).toList();

    return ListView.builder(
      itemCount: filteredUsers.length,
      itemBuilder: (context, index) {
        final user = filteredUsers[index];
        final photoURL = user['photoURL'] as String? ?? '';
        return ListTile(
          leading: CircleAvatar(
            backgroundImage: photoURL.isNotEmpty ? NetworkImage(photoURL) : null,
            backgroundColor: Colors.grey[700],
            child: photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
          ),
          title: Text(user['displayName'] ?? 'No Name'),
          subtitle: Text(user['about'] ?? 'No status'),
          onTap: () {
            onUserSelected(user);
            close(context, '');
          },
        );
      },
    );
  }
}

class UpdatesPage extends StatelessWidget {
  const UpdatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Updates (Status) Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
}

class CommunitiesPage extends StatelessWidget {
  const CommunitiesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Communities Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
}

class CallsPage extends StatelessWidget {
  const CallsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Calls Page',
        style: TextStyle(fontSize: 22, color: Colors.white70),
      ),
    );
  }
}

// Screen to show all users to start a new chat
class NewChatScreen extends StatefulWidget {
  const NewChatScreen({super.key});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  List<Map<String, dynamic>> _allUsers = [];
  List<Map<String, dynamic>> _foundUsers = [];
  bool _isLoading = true;
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchUsers();
    _searchController.addListener(_filterUsers);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterUsers);
    _searchController.dispose();
    super.dispose();
  }

  void _filterUsers() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _foundUsers = _allUsers.where((user) {
        final name = user['displayName']?.toLowerCase() ?? '';
        final about = user['about']?.toLowerCase() ?? '';
        return name.contains(query) || about.contains(query);
      }).toList();
    });
  }

  Future<void> _fetchUsers() async {
    try {
      final querySnapshot = await FirebaseFirestore.instance.collection('users').get();
      
      final usersData = querySnapshot.docs
          .map((doc) => doc.data())
          .where((userData) => userData['uid'] != _currentUserId)
          .toList();

      if (mounted) {
        setState(() {
          _allUsers = usersData;
          _foundUsers = usersData;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load users: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _startChatWithUser(Map<String, dynamic> user) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => ChatDetailScreen(
          name: user['displayName'] ?? 'Unknown',
          avatar: user['photoURL'] ?? '',
          messages: const [],
          receiverId: user['uid'],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select contact'),
        backgroundColor: const Color(0xFF202C33),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white70),
            onPressed: () {
              // Show search bar
              showSearch(
                context: context,
                delegate: UserSearchDelegate(_allUsers, _startChatWithUser),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _foundUsers.length,
              itemBuilder: (context, index) {
                final user = _foundUsers[index];
                final photoURL = user['photoURL'] as String? ?? '';
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: photoURL.isNotEmpty ? NetworkImage(photoURL) : null,
                    backgroundColor: Colors.grey[700],
                    child: photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
                  ),
                  title: Text(user['displayName'] ?? 'No Name', style: const TextStyle(color: Colors.white)),
                  subtitle: Text(user['about'] ?? 'No status', style: const TextStyle(color: Colors.white70)),
                  onTap: () => _startChatWithUser(user),
                );
              },
            ),
    );
  }
}

// ProfilePage Widget
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final user = FirebaseAuth.instance.currentUser;
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _aboutController;
  String? _photoURL;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _emailController = TextEditingController(text: user?.email ?? '');
    _aboutController = TextEditingController(text: 'Loading about...');
    _photoURL = user?.photoURL;
    _loadUserAbout();
  }

  Future<void> _loadUserAbout() async {
    if (user != null) {
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(user!.uid).get();
      if (mounted && userDoc.exists) {
        setState(() {
          _aboutController.text = userDoc.data()?['about'] ?? 'Hey there! I am using WhatsApp.';
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    try {
      // Update display name
      await user?.updateDisplayName(_nameController.text.trim());
      
      // Update 'about' in Firestore
      await FirebaseFirestore.instance.collection('users').doc(user!.uid).update({
        'displayName': _nameController.text.trim(),
        'about': _aboutController.text.trim(),
      });

      await user?.reload();
      setState(() => _isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated!'), backgroundColor: Colors.green),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update profile: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        backgroundColor: Colors.green[800],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 48,
                      backgroundColor: Colors.grey[300],
                      backgroundImage: _photoURL != null && _photoURL!.isNotEmpty
                          ? NetworkImage(_photoURL!)
                          : null,
                      child: (_photoURL == null || _photoURL!.isEmpty)
                          ? const Icon(Icons.account_circle, size: 64, color: Colors.grey)
                          : null,
                    ),
                    // Optionally add an edit icon for photo change
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.isEmpty ? 'Enter your name' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                enabled: false, // Email change not supported here
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _aboutController,
                decoration: const InputDecoration(
                  labelText: 'About',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.isEmpty ? 'Enter something about yourself' : null,
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white))
                      : const Text('Save', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}