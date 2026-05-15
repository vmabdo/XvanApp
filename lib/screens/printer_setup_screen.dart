import 'package:flutter/material.dart';
import 'package:blue_thermal_printer/blue_thermal_printer.dart';
import 'package:van_sales_app/services/printer_service.dart';

class PrinterSetupScreen extends StatefulWidget {
  const PrinterSetupScreen({super.key});

  @override
  State<PrinterSetupScreen> createState() => _PrinterSetupScreenState();
}

class _PrinterSetupScreenState extends State<PrinterSetupScreen> {
  final PrinterService _printerService = PrinterService();
  List<BluetoothDevice> _devices = [];
  BluetoothDevice? _selectedDevice;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    bool? isConnected = await _printerService.isConnected();
    List<BluetoothDevice> devices = await _printerService.getPairedDevices();
    
    setState(() {
      _devices = devices;
      _connected = isConnected ?? false;
    });

    _printerService.bluetooth.onStateChanged().listen((state) {
      switch (state) {
        case BlueThermalPrinter.CONNECTED:
          setState(() => _connected = true);
          break;
        case BlueThermalPrinter.DISCONNECTED:
          setState(() => _connected = false);
          break;
        default:
          break;
      }
    });
  }

  Future<void> _connect() async {
    if (_selectedDevice == null) return;
    
    bool result = await _printerService.connect(_selectedDevice!);
    if (!mounted) return;

    if (result) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Connected successfully")),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Connection failed")),
      );
    }
  }

  Future<void> _disconnect() async {
    await _printerService.disconnect();
    setState(() => _connected = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Printer Setup'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "Bluetooth Thermal Printer",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text("Status: "),
                Text(
                  _connected ? "CONNECTED" : "DISCONNECTED",
                  style: TextStyle(
                    color: _connected ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            DropdownButton<BluetoothDevice>(
              isExpanded: true,
              hint: const Text('Select Printer'),
              value: _selectedDevice,
              items: _devices.map((device) {
                return DropdownMenuItem(
                  value: device,
                  child: Text(device.name ?? "Unknown Device"),
                );
              }).toList(),
              onChanged: (device) {
                setState(() => _selectedDevice = device);
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _connected ? _disconnect : _connect,
              style: ElevatedButton.styleFrom(
                backgroundColor: _connected ? Colors.red : Colors.blue,
                foregroundColor: Colors.white,
              ),
              child: Text(_connected ? "Disconnect" : "Connect"),
            ),
            const SizedBox(height: 10),
            if (_connected)
              ElevatedButton(
                onPressed: () {
                  _printerService.printInvoice(
                    "Test Customer",
                    "cash",
                    "normal",
                    123.45,
                    [
                      {'name': 'Test Item 1', 'qty': 2, 'price': 50.0, 'subtotal': 100.0},
                      {'name': 'Test Item 2', 'qty': 1, 'price': 23.45, 'subtotal': 23.45},
                    ]
                  );
                },
                child: const Text("Print Test Page"),
              ),
          ],
        ),
      ),
    );
  }
}
