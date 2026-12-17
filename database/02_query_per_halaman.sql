-- =====================================================================
-- QUERY PER HALAMAN WEB RESERVASI RUANG KELAS
-- $1, $2, ... adalah parameter dari aplikasi (jangan gabung string
-- manual, supaya aman dari SQL injection).
-- =====================================================================

-- ---------- HALAMAN LOGIN ----------
-- Ambil user berdasarkan email, lalu cocokkan hash password di aplikasi.
SELECT id_pengguna, nama_lengkap, password_hash, role
FROM pengguna WHERE email = $1;

-- ---------- HALAMAN REGISTER ----------
INSERT INTO pengguna (nama_lengkap, email, password_hash, nim_nip, role)
VALUES ($1, $2, $3, $4, 'mahasiswa');

-- ---------- DASHBOARD ----------
-- Kartu ringkasan: reservasi saya per status
SELECT status, COUNT(*) AS jumlah
FROM reservasi WHERE id_pengguna = $1
GROUP BY status;

-- Reservasi mendatang milik saya
SELECT * FROM v_reservasi_detail
WHERE id_pengguna = $1 AND tanggal >= CURRENT_DATE
  AND status IN ('Menunggu', 'Disetujui')
ORDER BY tanggal, jam_mulai LIMIT 5;

-- ---------- DAFTAR RUANG (dengan filter) ----------
SELECT r.id_ruang, r.nama_ruang, r.gedung, r.lantai, r.kapasitas,
       STRING_AGG(f.nama_fasilitas, ', ' ORDER BY f.nama_fasilitas) AS fasilitas
FROM ruang r
LEFT JOIN ruang_fasilitas rf ON rf.id_ruang = r.id_ruang
LEFT JOIN fasilitas f        ON f.id_fasilitas = rf.id_fasilitas
WHERE r.aktif = TRUE
  AND r.kapasitas >= COALESCE($1, 0)            -- filter kapasitas minimal (opsional)
GROUP BY r.id_ruang
ORDER BY r.nama_ruang;

-- ---------- DETAIL RUANG + JADWAL ----------
SELECT * FROM ruang WHERE id_ruang = $1;

-- Status tiap sesi pada tanggal tertentu ($1 = id_ruang, $2 = tanggal)
SELECT s.id_sesi, s.nama_sesi, s.jam_mulai, s.jam_selesai,
       CASE WHEN rv.id_reservasi IS NULL THEN 'Tersedia' ELSE rv.status END AS status
FROM sesi s
LEFT JOIN reservasi rv
       ON rv.id_sesi = s.id_sesi AND rv.id_ruang = $1 AND rv.tanggal = $2
      AND rv.status IN ('Menunggu', 'Disetujui')
ORDER BY s.jam_mulai;

-- ---------- FORM RESERVASI ----------
-- Dropdown ruang & sesi
SELECT id_ruang, nama_ruang, kapasitas FROM ruang WHERE aktif = TRUE ORDER BY nama_ruang;
SELECT id_sesi, nama_sesi, jam_mulai, jam_selesai FROM sesi ORDER BY jam_mulai;

-- Simpan reservasi. Jika bentrok -> error 23505, kapasitas/tanggal -> error 23514.
-- Tangkap error ini di aplikasi dan tampilkan pesan ramah.
INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta)
VALUES ($1, $2, $3, $4, $5, $6)
RETURNING id_reservasi;

-- ---------- RIWAYAT RESERVASI SAYA ----------
SELECT id_reservasi, nama_ruang, tanggal, nama_sesi, jam_mulai, jam_selesai,
       keperluan, jumlah_peserta, status, catatan_admin
FROM v_reservasi_detail
WHERE id_pengguna = $1
ORDER BY tanggal DESC, jam_mulai;

-- Batalkan reservasi (hanya milik sendiri & belum final)
UPDATE reservasi SET status = 'Dibatalkan'
WHERE id_reservasi = $1 AND id_pengguna = $2
  AND status IN ('Menunggu', 'Disetujui');

-- ---------- ADMIN: DAFTAR PERMINTAAN ----------
SELECT * FROM v_reservasi_detail
WHERE status = COALESCE($1, 'Menunggu')
ORDER BY tanggal, jam_mulai;

-- Setujui / tolak ($1 = status baru, $2 = catatan, $3 = id admin, $4 = id_reservasi)
UPDATE reservasi
SET status = $1, catatan_admin = $2, diproses_oleh = $3
WHERE id_reservasi = $4 AND status = 'Menunggu';

-- ---------- ADMIN: KELOLA RUANG ----------
INSERT INTO ruang (nama_ruang, gedung, lantai, kapasitas, deskripsi)
VALUES ($1, $2, $3, $4, $5);

UPDATE ruang
SET nama_ruang = $2, gedung = $3, lantai = $4, kapasitas = $5, aktif = $6
WHERE id_ruang = $1;

-- ---------- ADMIN: LAPORAN / STATISTIK ----------
SELECT r.nama_ruang, COUNT(rv.id_reservasi) AS total_reservasi
FROM ruang r
LEFT JOIN reservasi rv ON rv.id_ruang = r.id_ruang AND rv.status = 'Disetujui'
GROUP BY r.id_ruang, r.nama_ruang
ORDER BY total_reservasi DESC;
