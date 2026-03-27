import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'database_helper.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kazan Akıllı Monitör',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: Colors.teal,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  // UUIDs
  static const String serviceUuid = "ff00"; 
  static const String sensorCharUuid = "ff01";

  // BLE State
  bool isScanning = false;
  bool isConnecting = false;
  bool isConnected = false;

  // Data
  String currentTemp = "--";
  String currentHum = "--";
  List<String> logs = ["Uygulama hazır."];
  Map<String, dynamic> stats = {};
  List<Map<String, dynamic>> historyLogs = [];

  // BLE Controllers
  List<BluetoothDevice> discoveredDevices = [];
  BluetoothDevice? selectedDevice;
  BluetoothCharacteristic? sensorChar;
  
  final DatabaseHelper _dbHelper = DatabaseHelper();
  StreamSubscription<List<int>>? _charSubscription;

  void _addLog(String msg) {
    debugPrint(msg);
    if (!mounted) return;
    setState(() {
      logs.insert(0, "${DateTime.now().hour}:${DateTime.now().minute}:${DateTime.now().second} -> $msg");
      if (logs.length > 50) logs.removeLast();
    });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _requestPermissions();
    _refreshData();
  }

  Future<void> _refreshData() async {
    final h = await _dbHelper.getLatestData(limit: 50);
    final s = await _dbHelper.getStats();
    if (mounted) {
      setState(() {
        historyLogs = h;
        stats = s;
      });
    }
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
    ].request();
    
    FlutterBluePlus.adapterState.listen((state) {
      if (state == BluetoothAdapterState.on && !isConnected && !isScanning) {
        _startScan();
      }
    });
  }

  Future<void> _startScan() async {
    if (isScanning) return;
    setState(() {
      isScanning = true;
      discoveredDevices.clear();
    });
    _addLog("Tarama başladı...");

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
      FlutterBluePlus.scanResults.listen((results) {
        for (var r in results) {
          if (!discoveredDevices.contains(r.device) && 
              (r.device.platformName.isNotEmpty || r.advertisementData.advName.isNotEmpty)) {
            setState(() {
              discoveredDevices.add(r.device);
              if (r.device.platformName.contains("ESP32") || r.advertisementData.advName.contains("ESP32")) {
                selectedDevice = r.device;
              }
            });
          }
        }
      });
    } catch (e) {
      _addLog("Tarama Hatası: $e");
    } finally {
      Future.delayed(const Duration(seconds: 10), () {
        if (mounted) setState(() => isScanning = false);
      });
    }
  }

  void _connectToDevice() async {
    if (selectedDevice == null) return;
    _addLog("Cihaza bağlanıyor...");
    await FlutterBluePlus.stopScan();

    setState(() => isConnecting = true);

    try {
      await selectedDevice!.connect(autoConnect: false, timeout: const Duration(seconds: 10));
      _addLog("Bağlandı, servisler okunuyor...");

      List<BluetoothService> services = await selectedDevice!.discoverServices();
      bool charFound = false;

      for (var s in services) {
        if (s.uuid.toString().toLowerCase().contains(serviceUuid)) {
          for (var c in s.characteristics) {
            if (c.uuid.toString().toLowerCase().contains(sensorCharUuid)) {
              sensorChar = c;
              await c.setNotifyValue(true);
              _setupListen();
              charFound = true;
              break;
            }
          }
        }
      }

      if (charFound) {
        _addLog("Akış başlatıldı.");
        setState(() {
          isConnected = true;
          isConnecting = false;
        });
      } else {
        _addLog("HATA: Sensör karakteristiği yok.");
        setState(() => isConnecting = false);
      }

      selectedDevice!.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected && mounted) {
          _addLog("Bağlantı koptu.");
          setState(() {
            isConnected = false;
            sensorChar = null;
          });
        }
      });

    } catch (e) {
      _addLog("Bağlantı Hatası: $e");
      setState(() => isConnecting = false);
    }
  }

  void _setupListen() {
    _charSubscription?.cancel();
    _charSubscription = sensorChar!.onValueReceived.listen((value) {
      if (value.length < 8) return;
      try {
        final byteData = ByteData.sublistView(Uint8List.fromList(value));
        double t = byteData.getFloat32(0, Endian.little);
        double h = byteData.getFloat32(4, Endian.little);
        
        setState(() {
          currentTemp = t.toStringAsFixed(1);
          currentHum = h.toStringAsFixed(1);
        });
        
        _dbHelper.insertData(currentTemp, currentHum);
        _refreshData();
      } catch (e) {
        _addLog("Hata: $e");
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Akıllı Kazan Monitör'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.teal,
          tabs: const [
            Tab(icon: Icon(Icons.flash_on), text: "Canlı"),
            Tab(icon: Icon(Icons.analytics), text: "İstatistik"),
            Tab(icon: Icon(Icons.history), text: "Geçmiş"),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildLiveTab(),
          _buildStatsTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildLiveTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              _buildMetricCard("Sıcaklık", "$currentTemp°C", Icons.thermostat, Colors.orange),
              const SizedBox(width: 12),
              _buildMetricCard("Nem", "%$currentHum", Icons.water_drop, Colors.blue),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: Icon(isConnected ? Icons.check_circle : Icons.error_outline, 
                           color: isConnected ? Colors.green : Colors.grey),
              title: Text(selectedDevice?.platformName ?? "Cihaz Bulunmadı"),
              subtitle: Text(isConnected ? "Veri Akıyor" : "Bağlantı Bekleniyor"),
              trailing: isConnecting ? const CircularProgressIndicator() : null,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: ElevatedButton(onPressed: _startScan, child: const Text("TARA"))),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: isConnected ? Colors.red : Colors.teal),
                  onPressed: isConnected ? () => selectedDevice?.disconnect() : _connectToDevice, 
                  child: Text(isConnected ? "KES" : "BAĞLAN")
                )
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildLogConsole(),
        ],
      ),
    );
  }

  Widget _buildStatsTab() {
    if (stats.isEmpty || stats['totalCount'] == 0) {
      return const Center(child: Text("Yeterli veri yok."));
    }
    
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildStatGroup("SICAKLIK İSTATİSTİKLERİ", [
          _statRow("En Yüksek", "${stats['maxTemp']}°C", Colors.redAccent),
          _statRow("En Düşük", "${stats['minTemp']}°C", Colors.blueAccent),
          _statRow("Ortalama", "${(stats['avgTemp'] as double).toStringAsFixed(1)}°C", Colors.tealAccent),
        ]),
        const SizedBox(height: 20),
        _buildStatGroup("NEM İSTATİSTİKLERİ", [
          _statRow("En Yüksek", "%${stats['maxHum']}", Colors.blue),
          _statRow("En Düşük", "%${stats['minHum']}", Colors.lightBlue),
          _statRow("Ortalama", "%${(stats['avgHum'] as double).toStringAsFixed(1)}", Colors.cyanAccent),
        ]),
        const SizedBox(height: 20),
        Center(child: Text("Toplam Kayıt Sayısı: ${stats['totalCount']}", style: const TextStyle(color: Colors.grey))),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: () async {
            await _dbHelper.clearAllLogs();
            _refreshData();
          }, 
          icon: const Icon(Icons.delete_sweep, color: Colors.grey),
          label: const Text("Logları Temizle", style: TextStyle(color: Colors.grey))
        )
      ],
    );
  }

  Widget _buildHistoryTab() {
    return ListView.builder(
      itemCount: historyLogs.length,
      padding: const EdgeInsets.all(8),
      itemBuilder: (context, index) {
        final item = historyLogs[index];
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          child: ListTile(
            leading: const Icon(Icons.access_time, size: 20),
            title: Text("${item['temp']}°C  |  %${item['hum']}"),
            subtitle: Text("${item['time']}"),
            dense: true,
          ),
        );
      },
    );
  }

  Widget _buildMetricCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Icon(icon, color: color, size: 32),
              const SizedBox(height: 12),
              Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
              Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatGroup(String title, List<Widget> children) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _statRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 16)),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildLogConsole() {
    return Container(
      height: 180,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("SİSTEM GÜNLÜĞÜ", style: TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
          const Divider(color: Colors.grey, height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: logs.length,
              itemBuilder: (_, i) => Text(logs[i], style: const TextStyle(color: Colors.greenAccent, fontSize: 11, fontFamily: 'monospace')),
            ),
          ),
        ],
      ),
    );
  }
}
