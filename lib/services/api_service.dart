import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:van_sales_app/models/res_partner.dart';
import 'package:van_sales_app/models/product_template.dart';
import 'package:van_sales_app/models/stock_location.dart';
import 'package:van_sales_app/models/van_route_stop.dart';
import 'package:van_sales_app/services/database_helper.dart';
import 'package:sqflite/sqflite.dart';

class ApiService {
  final String baseUrl = 'https://api.your-company.com';

  Future<List<dynamic>> fetchCustomers() async {
    // Simulate network delay
    await Future.delayed(const Duration(seconds: 1));
    
    // Mock data for res_partner
    return [
      {
        'odoo_id': 101,
        'name': 'Odoo Client 1',
        'credit_limit': 15000.0,
        'credit_balance': 500.0,
        'is_active': 1,
        'offline_created': 0,
        'sync_status': 'synced'
      },
      {
        'odoo_id': 102,
        'name': 'Odoo Client 2',
        'credit_limit': 20000.0,
        'credit_balance': 0.0,
        'is_active': 1,
        'offline_created': 0,
        'sync_status': 'synced'
      },
    ];
  }

  Future<List<dynamic>> fetchProducts() async {
    // Simulate network delay
    await Future.delayed(const Duration(seconds: 1));

    // Mock data for product_template
    return [
      {
        'odoo_id': 201,
        'name': 'Mock Product 1',
        'default_code': 'PROD-001',
        'list_price': 350.0,
        'sync_status': 'synced'
      },
      {
        'odoo_id': 202,
        'name': 'Mock Product 2',
        'default_code': 'PROD-002',
        'list_price': 450.0,
        'sync_status': 'synced'
      },
    ];
  }

  Future<List<dynamic>> fetchLocations() async {
    // Simulate network delay
    await Future.delayed(const Duration(seconds: 1));

    // Mock data for stock_location
    return [
      {
        'odoo_id': 301,
        'name': 'Van 01',
        'complete_name': 'WH/Stock/Van 01',
        'usage': 'internal',
        'sync_status': 'synced'
      },
    ];
  }

  Future<void> syncMasterData(DatabaseHelper dbHelper) async {
    final db = await dbHelper.database;

    try {
      final customersData = await fetchCustomers();
      final productsData = await fetchProducts();
      final locationsData = await fetchLocations();

      await db.transaction((txn) async {
        // Insert Mock Stock Picking for testing StockTransfersScreen
        await txn.insert(
          'stock_picking',
          {
            'odoo_id': 1001,
            'name': 'Transfer #101 (Main WH -> Van)',
            'state': 'assigned',
            'rep_accepted': 0,
            'sync_status': 'synced'
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        // Sync Customers
        for (var item in customersData) {
          final partner = ResPartner.fromMap(item);
          await txn.insert(
            'res_partner',
            partner.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        // Sync Products
        for (var item in productsData) {
          final product = ProductTemplate.fromMap(item);
          await txn.insert(
            'product_template',
            product.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        // Sync Locations
        for (var item in locationsData) {
          final location = StockLocation.fromMap(item);
          await txn.insert(
            'stock_location',
            location.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        // Insert Mock Route Stops for testing Daily Route & Visits
        final mockRouteStops = [
          VanRouteStop(routeId: 1, partnerId: 101, status: 'pending', syncStatus: 'synced'),
          VanRouteStop(routeId: 1, partnerId: 102, status: 'pending', syncStatus: 'synced'),
        ];

        for (var stop in mockRouteStops) {
          await txn.insert(
            'van_route_stop',
            stop.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
    } catch (e) {
      debugPrint('Error during master data sync: $e');
      rethrow;
    }
  }

  Future<void> uploadOfflineData(DatabaseHelper dbHelper) async {
    final db = await dbHelper.database;

    // 1. Fetch pending records
    final pendingSales = await db.query('sale_order', where: 'sync_status = ?', whereArgs: ['pending']);
    final pendingPayments = await db.query('account_payment', where: 'sync_status = ?', whereArgs: ['pending']);
    final pendingPreOrders = await db.query('pre_order', where: 'sync_status = ?', whereArgs: ['pending']);
    final pendingPickings = await db.query('stock_picking', where: 'rep_accepted = 1 AND sync_status = ?', whereArgs: ['pending']);

    debugPrint('Uploading ${pendingSales.length} sales, ${pendingPayments.length} payments, ${pendingPreOrders.length} pre-orders, ${pendingPickings.length} pickings...');

    // 2. Simulate API POST requests
    await Future.delayed(const Duration(seconds: 2));

    // 3. Update sync_status to 'synced'
    await db.transaction((txn) async {
      if (pendingSales.isNotEmpty) {
        await txn.update('sale_order', {'sync_status': 'synced'}, where: 'sync_status = ?', whereArgs: ['pending']);
      }
      if (pendingPayments.isNotEmpty) {
        await txn.update('account_payment', {'sync_status': 'synced'}, where: 'sync_status = ?', whereArgs: ['pending']);
      }
      if (pendingPreOrders.isNotEmpty) {
        await txn.update('pre_order', {'sync_status': 'synced'}, where: 'sync_status = ?', whereArgs: ['pending']);
      }
      if (pendingPickings.isNotEmpty) {
        await txn.update('stock_picking', {'sync_status': 'synced'}, where: 'rep_accepted = 1 AND sync_status = ?', whereArgs: ['pending']);
      }
    });
  }
}
