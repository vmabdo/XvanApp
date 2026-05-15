import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:intl/intl.dart';

class PrinterService {
  static final PrinterService _instance = PrinterService._internal();
  factory PrinterService() => _instance;
  PrinterService._internal();

  BlueThermalPrinter bluetooth = BlueThermalPrinter.instance;

  Future<List<BluetoothDevice>> getPairedDevices() async {
    return await bluetooth.getBondedDevices();
  }

  Future<bool> connect(BluetoothDevice device) async {
    try {
      await bluetooth.connect(device);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<void> disconnect() async {
    await bluetooth.disconnect();
  }

  Future<bool?> isConnected() async {
    return await bluetooth.isConnected;
  }

  Future<void> printInvoice(
      String customerName, 
      String saleType, 
      String invoiceType, 
      double totalAmount,
      List<Map<String, dynamic>> cartItems) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("Al-Saleheen Stores", 3, 1); 
      // Bluetooth thermal printer supports custom encoding, some models might need special Arabic handling,
      // but if the device supports utf8 it'll work:
      bluetooth.printCustom("محلات الصالحين", 2, 1);
      bluetooth.printNewLine();
      
      bluetooth.printLeftRight("Customer:", customerName, 1);
      bluetooth.printLeftRight("Date:", date, 1);
      
      bluetooth.printCustom("--------------------------------", 1, 1);
      
      // Items loop
      for (var item in cartItems) {
        String name = item['name'].toString();
        int qty = item['qty'] as int;
        double price = item['price'] as double;
        double subtotal = item['subtotal'] as double;

        bluetooth.printCustom(name, 1, 0); // Left align name
        bluetooth.printLeftRight("$qty x \$${price.toStringAsFixed(2)}", "\$${subtotal.toStringAsFixed(2)}", 1);
      }
      
      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printCustom("GRAND TOTAL", 2, 1);
      bluetooth.printCustom("\$${totalAmount.toStringAsFixed(2)}", 3, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);
      
      bluetooth.printNewLine();
      bluetooth.printCustom("Thank you for your visit!", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }

  Future<void> printPaymentReceipt(String customerName, double amount, String paymentUuid) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("VAN SALES APP", 3, 1);
      bluetooth.printCustom("PAYMENT RECEIPT", 1, 1);
      bluetooth.printNewLine();

      bluetooth.printLeftRight("Receipt #:", paymentUuid.substring(0, 8).toUpperCase(), 1);
      bluetooth.printLeftRight("Customer:", customerName, 1);
      bluetooth.printLeftRight("Date:", date, 1);

      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printCustom("AMOUNT COLLECTED", 2, 1);
      bluetooth.printCustom("\$${amount.toStringAsFixed(2)}", 3, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);

      bluetooth.printNewLine();
      bluetooth.printCustom("Payment Received with Thanks!", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }

  Future<void> printZReport(double totalSales, double totalCash, int totalStops) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("VAN SALES APP", 3, 1);
      bluetooth.printCustom("END OF DAY / Z-REPORT", 2, 1);
      bluetooth.printNewLine();

      bluetooth.printLeftRight("Date:", date, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);

      bluetooth.printLeftRight("TOTAL SALES:", "\$${totalSales.toStringAsFixed(2)}", 1);
      bluetooth.printLeftRight("CASH COLLECTED:", "\$${totalCash.toStringAsFixed(2)}", 1);
      bluetooth.printLeftRight("VISITED STOPS:", "$totalStops", 1);

      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.printCustom("Driver Signature:", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printCustom("_________________________", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }

  Future<void> printReturnReceipt(
      String customerName, 
      String reason,
      List<Map<String, dynamic>> returnItems,
      double totalAmount) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("VAN SALES APP", 3, 1);
      bluetooth.printCustom("RETURN RECEIPT / إشعار مرتجع", 2, 1);
      bluetooth.printNewLine();

      bluetooth.printLeftRight("Customer:", customerName, 1);
      bluetooth.printLeftRight("Date:", date, 1);
      bluetooth.printLeftRight("Reason:", reason, 1);

      bluetooth.printCustom("--------------------------------", 1, 1);
      
      for (var item in returnItems) {
        String name = item['name'].toString();
        int qty = item['qty'] as int;
        double price = item['price'] as double;
        double subtotal = item['subtotal'] as double;

        bluetooth.printCustom(name, 1, 0); 
        bluetooth.printLeftRight("RETURN: $qty x \$${price.toStringAsFixed(2)}", "-\$${subtotal.toStringAsFixed(2)}", 1);
      }
      
      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printCustom("TOTAL REFUND", 2, 1);
      bluetooth.printCustom("\$${totalAmount.toStringAsFixed(2)}", 3, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);

      bluetooth.printNewLine();
      bluetooth.printCustom("Returns Processed Successfully", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }

  Future<void> printStockRequest(List<Map<String, dynamic>> requestedItems) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("VAN SALES APP", 3, 1);
      bluetooth.printCustom("STOCK REQUEST / إذن طلب بضاعة", 2, 1);
      bluetooth.printNewLine();

      bluetooth.printLeftRight("Date:", date, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);
      
      for (var item in requestedItems) {
        String name = item['name'].toString();
        int qty = item['qty'] as int;

        bluetooth.printCustom(name, 1, 0); 
        bluetooth.printCustom("REQUESTED QTY: $qty", 1, 2); 
      }
      
      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printCustom("Driver Signature:", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printCustom("_________________________", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printCustom("Warehouse Signature:", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printCustom("_________________________", 1, 0);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }

  Future<void> printCustomerStatement(String customerName, double currentBalance, List<Map<String, dynamic>> ledgerRecords) async {
    bool? connected = await bluetooth.isConnected;
    if (connected == true) {
      String date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      bluetooth.printNewLine();
      bluetooth.printCustom("VAN SALES APP", 3, 1);
      bluetooth.printCustom("CUSTOMER STATEMENT", 1, 1);
      bluetooth.printCustom("كشف حساب عميل", 2, 1);
      bluetooth.printNewLine();

      bluetooth.printLeftRight("Customer:", customerName, 1);
      bluetooth.printLeftRight("Date:", date, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);
      
      for (var record in ledgerRecords) {
        String type = record['type'].toString();
        String recDate = '';
        if (record['date'].toString().length >= 10) {
           recDate = record['date'].toString().substring(0, 10);
        }
        double amount = (record['amount'] as num).abs().toDouble(); // Use absolute to prevent double minus
        String prefix = type == 'Payment' || type == 'Return' ? '-' : '+';
        
        bluetooth.printCustom("$type ($recDate)", 1, 0); 
        bluetooth.printLeftRight("Amount:", "$prefix\$${amount.toStringAsFixed(2)}", 1);
      }
      
      bluetooth.printCustom("--------------------------------", 1, 1);
      bluetooth.printCustom("CURRENT BALANCE", 2, 1);
      bluetooth.printCustom("\$${currentBalance.toStringAsFixed(2)}", 3, 1);
      bluetooth.printCustom("--------------------------------", 1, 1);

      bluetooth.printNewLine();
      bluetooth.printCustom("Thank you for your business!", 1, 1);
      bluetooth.printNewLine();
      bluetooth.printNewLine();
      bluetooth.paperCut();
    }
  }
}

