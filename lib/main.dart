import 'package:material_ui/material_ui.dart';

import 'features/billing/billing_screen.dart';
import 'data/bill_repository.dart';
import 'data/customer_repository.dart';
import 'features/khata/khata_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/reports/reports_screen.dart';
import 'data/report_repository.dart';
import 'data/database.dart';
import 'data/product_repository.dart';
import 'features/inventory/inventory_screen.dart';
import 'data/settings_repository.dart';
import 'data/ledger_repository.dart';
import 'data/overdue_repository.dart';
import 'data/pin_repository.dart';
import 'features/lock/lock_gate.dart';

void main() {
  runApp(ShopApp(database: AppDatabase()));
}

class ShopApp extends StatefulWidget {
  const ShopApp({super.key, required this.database});
  final AppDatabase database;

  @override
  State<ShopApp> createState() => _ShopAppState();
}

class _ShopAppState extends State<ShopApp> {
  late AppDatabase _db = widget.database;
  late PinRepository _pin = PinRepository(_db);

  /// After a restore: rebuild every screen on the new database.
  void _replaceDatabase(AppDatabase db) => setState(() {
        _db = db;
        _pin = PinRepository(db);
      });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Shop Manager',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
      ),
      builder: (context, child) => LockGate(
        pin: _pin,
        child: child ?? const SizedBox.shrink(),
      ),
      home: MainNavigation(
        key: ObjectKey(_db),
        database: _db,
        onDatabaseReplaced: _replaceDatabase,
      ),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({
    super.key,
    required this.database,
    this.onDatabaseReplaced,
  });
  final AppDatabase database;
  final void Function(AppDatabase db)? onDatabaseReplaced;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int selectedIndex = 0;
  final reportsTick = ValueNotifier<int>(0);

  late final List<Widget> pages = [
    BillingScreen(
      products: ProductRepository(widget.database),
      bills: BillRepository(widget.database),
      settings: SettingsRepository(widget.database),
      customers: CustomerRepository(widget.database),
    ),
    InventoryScreen(
      repo: ProductRepository(widget.database),
      settings: SettingsRepository(widget.database),
    ),
    KhataScreen(
      repo: CustomerRepository(widget.database),
      ledger: LedgerRepository(widget.database),
      bills: BillRepository(widget.database),
      settings: SettingsRepository(widget.database),
      overdue: OverdueRepository(widget.database),
    ),
    ReportsScreen(
      reports: ReportRepository(widget.database),
      settings: SettingsRepository(widget.database),
      refresh: reportsTick,
    ),
    SettingsScreen(
      bills: BillRepository(widget.database),
      settings: SettingsRepository(widget.database),
      onDatabaseReplaced: widget.onDatabaseReplaced,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: selectedIndex, children: pages),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (i) {
          setState(() => selectedIndex = i);
          if (i == 3) reportsTick.value++;
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Billing',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Khata',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Reports',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
