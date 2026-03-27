import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static Database? _db;

  Future<Database> get db async => _db ??= await initDb();

  Future<Database> initDb() async {
    String path = join(await getDatabasesPath(), "sensor_data.db");
    return await openDatabase(path, version: 1, onCreate: (db, version) {
      return db.execute(
        "CREATE TABLE logs(id INTEGER PRIMARY KEY AUTOINCREMENT, temp TEXT, hum TEXT, time DATETIME DEFAULT CURRENT_TIMESTAMP)",
      );
    });
  }

  Future<void> insertData(String temp, String hum) async {
    final dbClient = await db;
    await dbClient.insert("logs", {'temp': temp, 'hum': hum});
  }

  Future<List<Map<String, dynamic>>> getLatestData({int limit = 50}) async {
    final dbClient = await db;
    return await dbClient.query('logs', orderBy: 'id DESC', limit: limit);
  }

  // İstatistikleri hesaplayan yeni metod
  Future<Map<String, dynamic>> getStats() async {
    final dbClient = await db;
    
    // SQLite üzerinden doğrudan min, max ve average hesaplıyoruz
    var result = await dbClient.rawQuery('''
      SELECT 
        MIN(CAST(temp AS REAL)) as minTemp, 
        MAX(CAST(temp AS REAL)) as maxTemp, 
        AVG(CAST(temp AS REAL)) as avgTemp,
        MIN(CAST(hum AS REAL)) as minHum, 
        MAX(CAST(hum AS REAL)) as maxHum, 
        AVG(CAST(hum AS REAL)) as avgHum,
        COUNT(*) as totalCount
      FROM logs
    ''');
    
    if (result.isNotEmpty) {
      return result.first;
    }
    return {};
  }

  Future<void> clearAllLogs() async {
    final dbClient = await db;
    await dbClient.delete('logs');
  }
}
