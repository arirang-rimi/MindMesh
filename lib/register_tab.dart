import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'themes/app_page_route.dart';
import 'widgets/app_button.dart';

final TextEditingController nameController =
    TextEditingController();

final TextEditingController emailController =
    TextEditingController();

final TextEditingController passwordController =
    TextEditingController();

final TextEditingController confirmPasswordController =
    TextEditingController();

class RegisterTab extends StatefulWidget {
  const RegisterTab({super.key});

  @override
  State<RegisterTab> createState() => _RegisterTabState();
}

class _RegisterTabState extends State<RegisterTab> {
  bool _registering = false;

  Future<void> register(BuildContext context) async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPasswordController.text;

    if (name.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill all fields'),
        ),
      );
      return;
    }

    if (password != confirmPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Passwords do not match'),
        ),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Password must be at least 6 characters',
          ),
        ),
      );
      return;
    }

    setState(() => _registering = true);

    try {
      await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration successful!'),
        ),
      );

      // Navigate to HomeScreen explicitly instead of only relying on
      // AuthGate's authStateChanges() listener — on some Flutter Web
      // builds that stream doesn't reliably emit a fresh event right
      // after createUserWithEmailAndPassword() completes, which left
      // users stuck on this screen even though the account (and
      // session) was created successfully. This is a safety net on
      // top of AuthGate, not a replacement for it — AuthGate still
      // handles restoring an existing session on page load/refresh.
      Navigator.of(context).pushAndRemoveUntil(
        AppPageRoute(page: const HomeScreen()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      String message = 'Registration failed';

      switch (e.code) {
        case 'email-already-in-use':
          message = 'An account already exists with this email.';
          break;

        case 'invalid-email':
          message = 'Please enter a valid email address.';
          break;

        case 'weak-password':
          message = 'The password is too weak.';
          break;

        case 'network-request-failed':
          message =
              'No internet connection. Please try again.';
          break;

        default:
          message = e.message ?? 'Registration failed';
      }

      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Registration failed: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          TextField(
            controller: nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Full Name',
            ),
          ),

          const SizedBox(height: 20),

          TextField(
            controller: emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Email',
            ),
          ),

          const SizedBox(height: 20),

          TextField(
            controller: passwordController,
            obscureText: true,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Password',
            ),
          ),

          const SizedBox(height: 20),

          TextField(
            controller: confirmPasswordController,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => register(context),
            decoration: const InputDecoration(
              labelText: 'Confirm Password',
            ),
          ),

          const SizedBox(height: 30),

          AppButton(
            label: 'Create Account',
            icon: Icons.auto_stories_rounded,
            isLoading: _registering,
            width: double.infinity,
            onPressed: _registering ? null : () => register(context),
          ),
        ],
      ),
    );
  }
}