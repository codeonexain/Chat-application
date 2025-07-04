import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'otp_verification_screen.dart';
import 'home_screen.dart';
import 'package:flutter/services.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;

  // Add this state for Remember Me
  bool _rememberMe = false;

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
  bool _loginPasswordVisible = false;

  // SignUp controllers and errors
  final _signUpNameController = TextEditingController();
  final _signUpEmailController = TextEditingController();
  final _signUpPasswordController = TextEditingController();
  final _signUpConfirmPasswordController = TextEditingController();
  String? _signUpNameError;
  String? _signUpEmailError;
  String? _signUpPasswordError;
  String? _signUpConfirmPasswordError;
  bool _signUpPasswordVisible = false;
  bool _signUpConfirmPasswordVisible = false;

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: Color(0xFF075E54),
        systemNavigationBarIconBrightness: Brightness.light,
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );
    final isSignUp = _tabController.index == 1;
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
                          'assets/whatsapp.png',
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
                      isSignUp
                        ? 'Sign up to continue your conversations'
                        : 'Sign in to continue your conversations',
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
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Email Field
          _buildTextField(
            controller: _loginEmailController,
            label: 'Email',
            icon: Icons.email,
            errorText: _loginEmailError,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),
          // Password Field
          _buildTextField(
            controller: _loginPasswordController,
            label: 'Password',
            icon: Icons.lock,
            errorText: _loginPasswordError,
            isPassword: true,
            isPasswordVisible: _loginPasswordVisible,
            onPasswordVisibilityChanged: (visible) {
              setState(() {
                _loginPasswordVisible = visible;
              });
            },
          ),
          const SizedBox(height: 10),
          // Remember Me and Forgot Password Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.0, vertical: 2.0),
            child: Row(
              children: [
                Row(
                  children: [
                    Checkbox(
                      value: _rememberMe,
                      onChanged: (value) {
                        setState(() {
                          _rememberMe = value ?? false;
                        });
                      },
                      activeColor: Color(0xFF25D366),
                    ),
                    const SizedBox(width: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Remember Me', style: TextStyle(color: Colors.white70, fontSize: 12)),
                    ),
                  ],
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: TextButton(
                    onPressed: () async {
                      // Dismiss keyboard
                      FocusScope.of(context).unfocus();
                      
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
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Login Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.0, vertical: 2.0),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : () async {
                  // Dismiss keyboard
                  FocusScope.of(context).unfocus();
                  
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
                    
                    // Show generic error for wrong email or password
                    if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-email') {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Invalid email or password'),
                            backgroundColor: Colors.red,
                            duration: Duration(seconds: 5),
                          ),
                        );
                      }
                    } else {
                      String errorMessage = 'An error occurred. Please try again.';
                      if (e.code == 'user-disabled') {
                        errorMessage = 'This account has been disabled.';
                      } else if (e.code == 'too-many-requests') {
                        errorMessage = 'Too many failed attempts. Please try again later.';
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(errorMessage),
                            backgroundColor: Colors.red,
                            duration: const Duration(seconds: 5),
                          ),
                        );
                      }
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
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Login',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
            isPasswordVisible: _signUpPasswordVisible,
            onPasswordVisibilityChanged: (visible) {
              setState(() {
                _signUpPasswordVisible = visible;
              });
            },
          ),
          const SizedBox(height: 20),

          // Confirm Password Field
          _buildTextField(
            controller: _signUpConfirmPasswordController,
            label: 'Confirm Password',
            icon: Icons.lock_outline,
            errorText: _signUpConfirmPasswordError,
            isPassword: true,
            isPasswordVisible: _signUpConfirmPasswordVisible,
            onPasswordVisibilityChanged: (visible) {
              setState(() {
                _signUpConfirmPasswordVisible = visible;
              });
            },
          ),
          const SizedBox(height: 24),

          // Sign Up Button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : () async {
                // Dismiss keyboard
                FocusScope.of(context).unfocus();
                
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
    bool isPasswordVisible = false,
    Function(bool)? onPasswordVisibilityChanged,
  }) {
    return TextField(
      controller: controller,
      obscureText: isPassword && !isPasswordVisible,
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
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                  color: Colors.white70,
                ),
                onPressed: () {
                  onPasswordVisibilityChanged?.call(!isPasswordVisible);
                },
              )
            : null,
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