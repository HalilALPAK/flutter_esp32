# ESP32 & Flutter DHT11 BLE Veri Takip Sistemi

Bu proje, bir ESP32 (DHT11 sensörü ile) ve bir Flutter mobil uygulamasının Bluetooth Low Energy (BLE) üzerinden haberleşmesini, verilerin gerçek zamanlı görüntülenmesini ve SQLite veritabanında saklanmasını sağlar.

## 🚀 Öne Çıkan Özellikler

- **Kararlı BLE Bağlantısı:** Karşılaşılan bağlantı sorunlarını gidermek için `PROPERTY_INDICATE` ve `GATT Cache Clearing` mekanizmaları uygulanmıştır.
- **İkili Veri Formatı (Binary):** Veriler String yerine 8-byte'lık (2 adet float) ikili paketler halinde gönderilir, bu sayede iletim hataları minimize edilir.
- **SQLite Entegrasyonu:** Her ölçüm otomatik olarak yerel veritabanına kaydedilir.
- **İstatistik Ekranı:** Veritabanındaki tüm kayıtlar üzerinden anlık Min, Max ve Ortalama (Sıcaklık/Nem) hesaplaması yapılır.
- **Teşhis Günlüğü:** Uygulama içerisindeki log ekranı sayesinde Bluetooth süreçleri anlık olarak izlenebilir.

## 🛠️ Kurulum ve Hazırlık

### 1. ESP32 (Arduino) Tarafı
- `esp32_dht11/esp32_dht11.ino` dosyasını Arduino IDE ile açın.
- Gerekli kütüphaneleri yükleyin: `DHT sensor library`, `Adafruit Unified Sensor`.
- ESP32 kartınıza kodu yükleyin.
- Seri port ekranından "Hazır..." mesajını bekleyin.

### 2. Flutter Tarafı
- Proje dizinine gidin: `cd flutter_esp32`
- Bağımlılıkları yükleyin: `flutter pub get`
- Uygulamayı çalıştırın: `flutter run` veya derleyin: `flutter build apk`

## 🔒 Önemli İzinler (Permissions)

BLE taraması ve bağlantısı için Android tarafında şu izinler hayati önem taşır ve `AndroidManifest.xml` içerisinde tanımlanmıştır:
- `BLUETOOTH_SCAN`: Çevredeki cihazları bulmak için.
- `BLUETOOTH_CONNECT`: Cihaza bağlanmak için.
- `ACCESS_FINE_LOCATION`: Bazı Android sürümlerinde BLE taraması için zorunludur.

Uygulama ilk açılışta bu izinleri otomatik olarak kullanıcıdan talep eder.

## 📊 Veri Yapısı ve SQLite

Veritabanı Tablosu (`logs`):
- `id`: Otomatik artan anahtar.
- `temp`: Sıcaklık (TEXT).
- `hum`: Nem (TEXT).
- `time`: Kayıt zamanı (DEFAULT CURRENT_TIMESTAMP).

### İkili Veri Paketi (Binary Payload)
ESP32'den gönderilen her paket 8 byte uzunluğundadır:
- `Byte 0-3`: Sıcaklık (Float32, Little Endian)
- `Byte 4-7`: Nem (Float32, Little Endian)

## 📡 UUID Bilgileri
Uygulama, `boiler_monitor_app` standartlarıyla uyumlu çalışır:
- **Service UUID:** `0000FF00-0000-1000-8000-00805F9B34FB`
- **Characteristic UUID:** `0000FF01-0000-1000-8000-00805F9B34FB`

## 📝 Notlar
- Cihazı bulmakta zorlanırsanız uygulamanın altındaki **"Yeniden Tara"** butonunu kullanın.
- Siyah log ekranında **"HEDEF KARAKTERİSTİK BULUNDU"** yazısını görmeniz bağlantının tam başarılı olduğu anlamına gelir.
