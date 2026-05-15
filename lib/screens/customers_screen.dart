import 'package:flutter/material.dart';
import 'package:van_sales_app/models/res_partner.dart';
import 'package:van_sales_app/services/database_helper.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<ResPartner> _customers = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _refreshCustomerList();
  }

  Future<void> _refreshCustomerList() async {
    setState(() {
      _isLoading = true;
    });

    final db = await DatabaseHelper().database;
    final List<Map<String, dynamic>> maps = await db.query('res_partner');

    setState(() {
      _customers = List.generate(maps.length, (i) {
        return ResPartner.fromMap(maps[i]);
      });
      _isLoading = false;
    });
  }

  Future<void> _addDummyCustomer() async {
    final db = await DatabaseHelper().database;
    final dummyCustomer = ResPartner(
      name: 'Test Customer ${DateTime.now().millisecondsSinceEpoch}',
      creditLimit: 5000.0,
      creditBalance: 0.0,
      syncStatus: 'pending',
    );

    await db.insert('res_partner', dummyCustomer.toMap());
    _refreshCustomerList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers & Routes'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _customers.isEmpty
              ? const Center(child: Text('No customers found.'))
              : ListView.builder(
                  itemCount: _customers.length,
                  itemBuilder: (context, index) {
                    final customer = _customers[index];
                    return ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person)),
                      title: Text(customer.name ?? 'Unknown'),
                      subtitle: Text('Limit: \$${customer.creditLimit?.toStringAsFixed(2) ?? "0.00"}'),
                      trailing: Text(
                        customer.syncStatus ?? '',
                        style: TextStyle(
                          color: customer.syncStatus == 'pending' ? Colors.orange : Colors.green,
                          fontSize: 12,
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addDummyCustomer,
        tooltip: 'Add Dummy Customer',
        child: const Icon(Icons.add),
      ),
    );
  }
}
