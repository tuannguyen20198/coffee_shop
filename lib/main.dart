import 'package:flutter/material.dart';

import 'models.dart';
import 'screens/menu_screen.dart';

void main() {
  runApp(CoffeeShopApp(cart: Cart()));
}

const coffeeBrown = Color(0xFF6F4E37);
const cream = Color(0xFFFAF6F1);

class CoffeeShopApp extends StatelessWidget {
  const CoffeeShopApp({super.key, required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: coffeeBrown,
      primary: coffeeBrown,
      surface: cream,
    );
    return MaterialApp(
      title: 'Nhà Cà Phê',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: cream,
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
      home: MenuScreen(cart: cart),
    );
  }
}
