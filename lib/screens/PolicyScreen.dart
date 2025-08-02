import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:atl_membership/controllers/AuthController.dart';
import 'package:atl_membership/controllers/UserTableController.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../services/user_table_amplify_service.dart';
import '../utils/routes.dart';

class Policyscreen extends StatefulWidget {
  const Policyscreen({super.key});

  @override
  State<Policyscreen> createState() => _PolicyscreenState();
}

class _PolicyscreenState extends State<Policyscreen> {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
        child: Scaffold(
            appBar: AppBar(
              backgroundColor: Colors.blue,
              leading: IconButton(
                  onPressed: () {
                    Get.back();
                  },
                  icon: const Icon(
                    Icons.arrow_back,
                    color: Colors.white,
                    size: 30,
                  )),
              title: const Text(
                'About ATL Mentorship',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    color: Colors.white),
              ),
            ),
            body: const PolicyDialog()));
  }
}

class PolicyDialog extends StatefulWidget {
  const PolicyDialog({super.key});

  @override
  State<PolicyDialog> createState() => _PolicyDialogState();
}

class _PolicyDialogState extends State<PolicyDialog> {
  final PdfViewerController _pdfViewerController = PdfViewerController();
  late UserController _userController;
  late AuthController _authController;

  @override
  void initState() {
    super.initState();
    _userController = Get.find<UserController>();
    _authController = Get.find<AuthController>();
  }

  @override
  void dispose() {
    super.dispose();
    _pdfViewerController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        SizedBox(
            height: Get.height / 1.5,
            width: Get.width,
            child: SfPdfViewer.asset('assets/pdfs/ChildProtectionPolicy.pdf',
                controller: _pdfViewerController)),
        Obx(
              () => OutlinedButton(
              onPressed: _userController.isPolicyAccepted.value == true
                  ? null
                  : () async {
                await _handlePolicyAcceptance();
              },
              style: OutlinedButton.styleFrom(
                  backgroundColor:
                  _userController.isPolicyAccepted.value == false
                      ? Colors.blue
                      : Colors.grey),
              child: Text(
                _userController.isPolicyAccepted.value == false
                    ? "I Agree"
                    : "Accepted",
                style: const TextStyle(color: Colors.white),
              )),
        )
      ],
    );
  }

  Future<void> _handlePolicyAcceptance() async {
    try {
      if (_userController.isPolicyAccepted.value != true) {
        print('Starting policy acceptance...');

        final success = await _userController.acceptPolicy();
        print('Policy acceptance result: $success');

        if (success) {
          _userController.shouldShowDialog.value = false;
          print('Dialog should close now');

          // Add try-catch around each controller method
          try {
            await _authController.onPolicyAccepted();
            print('onPolicyAccepted completed');
          } catch (e) {
            print('Error in onPolicyAccepted: $e');
          }

          try {
            await _authController.onPersonalDetailsCompleted();
            print('onPersonalDetailsCompleted completed');
          } catch (e) {
            print('Error in onPersonalDetailsCompleted: $e');
          }

          // Try different navigation approaches
          print('Attempting navigation...');

          // Option 1: Use named route
          Get.offNamed('/home'); // This replaces current route

          // OR Option 2: Use direct route (if above doesn't work)
          // Get.offAllNamed('/home'); // This clears navigation stack

          // OR Option 3: Use Get.to with route name from your routes file
          // Get.toNamed(Routes.HOME); // If you have Routes class

          print('Navigation command executed');

          Get.snackbar(
            'Success',
            'Welcome! Your profile has been completed.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.green.withOpacity(0.7),
            colorText: Colors.white,
            duration: const Duration(seconds: 3),
          );
        } else {
          print('Policy acceptance failed');
          Get.snackbar(
            'Error',
            'Failed to accept policy. Please try again.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.red.withOpacity(0.7),
            colorText: Colors.white,
          );
        }
      }
    } catch (e) {
      print('Error in _handlePolicyAcceptance: $e');
      safePrint('Error accepting policy: $e');
      Get.snackbar(
        'Error',
        'An error occurred. Please try again.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.withOpacity(0.7),
        colorText: Colors.white,
      );
    }
  }
}