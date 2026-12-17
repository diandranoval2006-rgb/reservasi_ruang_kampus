# RuangKu - Web Reservasi Ruang Kelas (Flask + Neon PostgreSQL)

## 1. Siapkan database di Neon (SQL Editor, jalankan berurutan, tiap file sekali Run)
1. `database/01_skema_web_reservasi.sql`  -> tabel, trigger, view, data awal
2. `database/04_sesuaikan_data_desain.sql` -> menyesuaikan data dengan desain (ruang, foto, reservasi contoh)

`02_query_per_halaman.sql` hanya referensi (berisi `$1`, jangan dijalankan langsung).
`03_query_siap_jalan.sql` untuk latihan query di SQL Editor.

## 2. Siapkan aplikasi (di terminal VS Code)
```bash
python -m venv venv
venv\Scripts\activate          # Windows   (Mac/Linux: source venv/bin/activate)
pip install -r requirements.txt
copy .env.example .env         # Mac/Linux: cp .env.example .env
```
Buka `.env`, isi `DATABASE_URL` dengan connection string dari Neon (Dashboard > Connect) dan `SECRET_KEY` bebas.

## 3. Isi password akun contoh (sekali saja)
```bash
python set_password_contoh.py
```
## 4. Jalankan
```bash
python app.py
```
Buka http://127.0.0.1:5000

## Akun contoh (password semuanya: `password123`)
| Peran | Email |
|---|---|
| Admin | admin@kampus.ac.id |
| Mahasiswa | budi@kampus.ac.id |
| Dosen | ratna@kampus.ac.id |

## Struktur
```
app.py                 -> semua route + query ke Neon
templates/             -> halaman HTML (Jinja2) dari desain Stitch
static/images/         -> gambar
database/              -> skema SQL
set_password_contoh.py -> mengisi hash password akun contoh
```
## Catatan keamanan
- Jangan unggah file `.env` (sudah ada di `.gitignore`).
- Password disimpan sebagai hash. Form belum memakai proteksi CSRF (cukup untuk tugas; untuk produksi pasang Flask-WTF).
