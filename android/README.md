# Aplikasi Android Kasir POS — Apotek Santosa Farma

Aplikasi Flutter POS & manajemen apotek untuk **Kasir Toko** (`admin_kasir`) dan **Super Admin** (`super_admin`), terhubung realtime ke **Supabase Cloud** dan **Midtrans Core API** (QRIS dinamis).

> Untuk daftar fitur lengkap, skema database, dan arsitektur menyeluruh, lihat [`../README.md`](../README.md) dan [`../DOCUMENTATION.md`](../DOCUMENTATION.md).

## Persiapan & Menjalankan

1. **Siapkan file `.env` dari template:**
   ```bash
   cp .env.example .env
   ```
   Isi `SUPABASE_URL`, `SUPABASE_ANON_KEY`, dan `SUPABASE_PRODUCTS_BUCKET=products`. File `.env` otomatis di-ignore oleh Git.

2. **Install dependensi & jalankan:**
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=.env
   ```

3. **Build APK rilis (Production):**
   ```bash
   flutter build apk --release --dart-define-from-file=.env
   ```
   Output APK: `build/app/outputs/flutter-apk/app-release.apk`.

4. **Jalankan pengujian:**
   ```bash
   flutter test
   ```
