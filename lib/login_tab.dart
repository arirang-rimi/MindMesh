import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'themes/app_page_route.dart';
import 'widgets/app_button.dart';

final TextEditingController loginEmailController =
    TextEditingController();

final TextEditingController loginPasswordController =
    TextEditingController();

class LoginTab extends StatefulWidget {
  const LoginTab({super.key});

  @override
  State<LoginTab> createState() => _LoginTabState();
}

class _LoginTabState extends State<LoginTab> {
  bool _loggingIn = false;

  Future<void> login(BuildContext context) async {
    if (loginEmailController.text.trim().isEmpty ||
        loginPasswordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please fill all fields"),
        ),
      );
      return;
    }

    setState(() => _loggingIn = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: loginEmailController.text.trim(),
        password: loginPasswordController.text.trim(),
      );

      if (!context.mounted) return;

      // Navigate explicitly rather than only relying on AuthGate's
      // authStateChanges() listener — see the matching note in
      // register_tab.dart for why.
      Navigator.of(context).pushAndRemoveUntil(
        AppPageRoute(page: const HomeScreen()),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.message ?? "Login failed",
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          TextField(
            controller: loginEmailController,
            decoration: const InputDecoration(
              labelText: "Email",
            ),
          ),

          const SizedBox(height: 20),

          TextField(
            controller: loginPasswordController,
            obscureText: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => login(context),
            decoration: const InputDecoration(
              labelText: "Password",
            ),
          ),

          const SizedBox(height: 30),

          AppButton(
            label: "Login",
            icon: Icons.arrow_forward_rounded,
            isLoading: _loggingIn,
            width: double.infinity,
            onPressed: _loggingIn ? null : () => login(context),
          ),
        ],
      ),
    );
  }
}
