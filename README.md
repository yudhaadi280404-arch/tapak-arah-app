# Tapak Arah (Flutter)

Aplikasi navigasi pendakian offline untuk gunung di Indonesia. Gunung pertama: Merbabu.

- **Unduh APK terbaru:** halaman [Releases](../../releases/latest).
- Setiap perubahan di cabang `main` dibangun otomatis oleh GitHub Actions (`.github/workflows/build.yml`).
- Folder `android/` dibuat ulang saat build oleh `flutter create`, lalu disesuaikan oleh `tool/patch_android.py`.
- `tool/debug.keystore` hanya kunci uji (password `android`), supaya APK uji bisa diperbarui tanpa hapus aplikasi. Jangan dipakai untuk Google Play.

Data: jalur © kontributor OpenStreetMap (ODbL) · elevasi DEMNAS BIG. Jalur belum diverifikasi Balai TN Gunung Merbabu.
