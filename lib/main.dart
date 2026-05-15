import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:van_sales_app/screens/login_screen.dart';
import 'package:van_sales_app/main_wrapper.dart';
import 'package:van_sales_app/theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final bool isLoggedIn = prefs.getBool('isLoggedIn') ?? false;

  runApp(MyApp(isLoggedIn: isLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  
  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Van Sales App',
      theme: AppTheme.lightTheme,
      home: isLoggedIn ? const MainWrapper() : const LoginScreen(),
    );
  }
}
