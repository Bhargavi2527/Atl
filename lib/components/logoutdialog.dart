import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:atl_membership/controllers/AuthController.dart';
import 'package:flutter/material.dart';

void logoutDialog(AuthController authController, BuildContext context) {
  showDialog(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: Text('Logout'),
        content: Text('${authController.userController.userName.value}!! \n Are you sure you want to logout?'),
        actions: [
          TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text('Cancel')
          ),
          TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Amplify.Auth.signOut();
              },
              child: Text('Logout')
          )
        ],
      );
    },
  );
}