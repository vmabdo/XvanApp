import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'vansales.db');
    return await openDatabase(
      path,
      version: 11,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Drop all old tables to refactor with the new Odoo-aligned structure
      await db.execute("DROP TABLE IF EXISTS res_partner");
      await db.execute("DROP TABLE IF EXISTS product_product");
      await db.execute("DROP TABLE IF EXISTS sale_order");
      await db.execute("DROP TABLE IF EXISTS mobile_sync_log");
      await _onCreate(db, newVersion);
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE account_payment (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          mobile_uuid VARCHAR UNIQUE,
          partner_id INTEGER,
          amount DECIMAL,
          payment_date DATETIME,
          sync_status VARCHAR
        )
      ''');
    }
    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE van_route_stop (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          route_id INTEGER,
          partner_id INTEGER,
          status VARCHAR,
          sync_status VARCHAR
        )
      ''');
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE sale_order ADD COLUMN date_order DATETIME');
      await db.execute('''
        CREATE TABLE sale_order_line (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_mobile_uuid VARCHAR,
          product_id INTEGER,
          quantity INTEGER,
          price_unit DECIMAL,
          price_subtotal DECIMAL,
          sync_status VARCHAR
        )
      ''');
    }
    if (oldVersion < 6) {
      await db.execute('ALTER TABLE account_payment ADD COLUMN notes TEXT');
    }
    if (oldVersion < 7) {
      await db.execute('ALTER TABLE res_partner ADD COLUMN phone VARCHAR');
      await db.execute('ALTER TABLE res_partner ADD COLUMN address TEXT');
    }
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE sale_order ADD COLUMN return_reason TEXT');
    }
    if (oldVersion < 9) {
      await db.execute('''
        CREATE TABLE driver_expense (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          category VARCHAR,
          amount DECIMAL,
          date DATETIME,
          notes TEXT,
          sync_status VARCHAR
        )
      ''');
    }
    if (oldVersion < 10) {
      await db.execute('''
        CREATE TABLE transfer_request (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          mobile_uuid VARCHAR UNIQUE,
          date DATETIME,
          sync_status VARCHAR
        )
      ''');
      await db.execute('''
        CREATE TABLE transfer_request_line (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          request_mobile_uuid VARCHAR,
          product_id INTEGER,
          product_name VARCHAR,
          quantity INTEGER,
          sync_status VARCHAR
        )
      ''');
    }
    if (oldVersion < 11) {
      await db.execute('ALTER TABLE van_route_stop ADD COLUMN latitude REAL');
      await db.execute('ALTER TABLE van_route_stop ADD COLUMN longitude REAL');
      await db.execute('ALTER TABLE sale_order ADD COLUMN latitude REAL');
      await db.execute('ALTER TABLE sale_order ADD COLUMN longitude REAL');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. res_partner
    await db.execute('''
      CREATE TABLE res_partner (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER UNIQUE,
        name VARCHAR,
        phone VARCHAR,
        address TEXT,
        credit_limit DECIMAL,
        credit_balance DECIMAL,
        is_active BOOLEAN,
        offline_created BOOLEAN,
        sync_status VARCHAR
      )
    ''');
    
    // ... rest of the tables ...
    // I should probably just add it to the end of _onCreate as well for new installs.

    // 2. product_template
    await db.execute('''
      CREATE TABLE product_template (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER UNIQUE,
        name VARCHAR,
        default_code VARCHAR,
        list_price DECIMAL,
        sync_status VARCHAR
      )
    ''');

    // 3. stock_location
    await db.execute('''
      CREATE TABLE stock_location (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER UNIQUE,
        name VARCHAR,
        complete_name VARCHAR,
        usage VARCHAR,
        sync_status VARCHAR
      )
    ''');

    // 4. stock_picking
    await db.execute('''
      CREATE TABLE stock_picking (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER UNIQUE,
        mobile_uuid VARCHAR UNIQUE,
        name VARCHAR,
        state VARCHAR,
        rep_accepted BOOLEAN DEFAULT 0,
        sync_status VARCHAR
      )
    ''');

    // 5. stock_quant
    await db.execute('''
      CREATE TABLE stock_quant (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER UNIQUE,
        product_id INTEGER,
        location_id INTEGER,
        quantity DECIMAL,
        sync_status VARCHAR
      )
    ''');

    // 6. sale_order
    await db.execute('''
      CREATE TABLE sale_order (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        odoo_id INTEGER,
        mobile_uuid VARCHAR UNIQUE,
        partner_id INTEGER,
        amount_total DECIMAL,
        sale_type VARCHAR,
        invoice_type VARCHAR,
        state VARCHAR,
        sync_status VARCHAR,
        offline_created BOOLEAN,
        date_order DATETIME,
        return_reason TEXT,
        latitude REAL,
        longitude REAL
      )
    ''');

    await db.execute('''
      CREATE TABLE sale_order_line (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_mobile_uuid VARCHAR,
        product_id INTEGER,
        quantity INTEGER,
        price_unit DECIMAL,
        price_subtotal DECIMAL,
        sync_status VARCHAR
      )
    ''');

    // 7. pre_order
    await db.execute('''
      CREATE TABLE pre_order (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mobile_uuid VARCHAR UNIQUE,
        partner_id INTEGER,
        required_products_notes TEXT,
        sync_status VARCHAR,
        created_at DATETIME
      )
    ''');

    // Keep mobile_sync_log for system operations
    await db.execute('''
      CREATE TABLE mobile_sync_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        table_name TEXT,
        record_uuid TEXT,
        operation_type TEXT,
        sync_status TEXT,
        error_message TEXT
      )
    ''');

    // 8. account_payment
    await db.execute('''
      CREATE TABLE account_payment (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mobile_uuid VARCHAR UNIQUE,
        partner_id INTEGER,
        amount DECIMAL,
        payment_date DATETIME,
        notes TEXT,
        sync_status VARCHAR
      )
    ''');

    // 9. van_route_stop
    await db.execute('''
      CREATE TABLE van_route_stop (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route_id INTEGER,
        partner_id INTEGER,
        status VARCHAR,
        sync_status VARCHAR,
        latitude REAL,
        longitude REAL
      )
    ''');

    // 10. driver_expense
    await db.execute('''
      CREATE TABLE driver_expense (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category VARCHAR,
        amount DECIMAL,
        date DATETIME,
        notes TEXT,
        sync_status VARCHAR
      )
    ''');

    // 11. transfer_request
    await db.execute('''
      CREATE TABLE transfer_request (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        mobile_uuid VARCHAR UNIQUE,
        date DATETIME,
        sync_status VARCHAR
      )
    ''');
    await db.execute('''
      CREATE TABLE transfer_request_line (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        request_mobile_uuid VARCHAR,
        product_id INTEGER,
        product_name VARCHAR,
        quantity INTEGER,
        sync_status VARCHAR
      )
    ''');
  }
}
