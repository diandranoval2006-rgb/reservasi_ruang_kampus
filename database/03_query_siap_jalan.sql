-- =====================================================================
-- VERSI SIAP JALAN untuk SQL Editor Neon (tanpa $1, $2, ...)
-- Nilai contoh: pengguna id 2 = Budi, ruang id 1 = Lab Komputer A,
-- tanggal 2027-01-12. Ganti angka/tanggal sesuai kebutuhan.
-- Jalankan SATU query per klik (blok-blok dipisah komentar).
-- =====================================================================

-- 1. Dashboard: jumlah reservasi Budi per status
SELECT status, COUNT(*) AS jumlah
FROM reservasi WHERE id_pengguna = 2
GROUP BY status;

-- 2. Dashboard: reservasi mendatang milik Budi
SELECT * FROM v_reservasi_detail
WHERE id_pengguna = 2 AND tanggal >= CURRENT_DATE
  AND status IN ('Menunggu', 'Disetujui')
ORDER BY tanggal, jam_mulai LIMIT 5;

-- 3. Daftar ruang + fasilitas (kapasitas minimal 20)
SELECT r.id_ruang, r.nama_ruang, r.gedung, r.lantai, r.kapasitas,
       STRING_AGG(f.nama_fasilitas, ', ' ORDER BY f.nama_fasilitas) AS fasilitas
FROM ruang r
LEFT JOIN ruang_fasilitas rf ON rf.id_ruang = r.id_ruang
LEFT JOIN fasilitas f        ON f.id_fasilitas = rf.id_fasilitas
WHERE r.aktif = TRUE AND r.kapasitas >= 20
GROUP BY r.id_ruang
ORDER BY r.nama_ruang;

-- 4. Detail ruang: jadwal sesi Lab Komputer A pada 12 Jan 2027
SELECT s.id_sesi, s.nama_sesi, s.jam_mulai, s.jam_selesai,
       CASE WHEN rv.id_reservasi IS NULL THEN 'Tersedia' ELSE rv.status END AS status
FROM sesi s
LEFT JOIN reservasi rv
       ON rv.id_sesi = s.id_sesi AND rv.id_ruang = 1 AND rv.tanggal = DATE '2027-01-12'
      AND rv.status IN ('Menunggu', 'Disetujui')
ORDER BY s.jam_mulai;

-- 5. Riwayat reservasi Budi
SELECT id_reservasi, nama_ruang, tanggal, nama_sesi, jam_mulai, jam_selesai,
       keperluan, jumlah_peserta, status, catatan_admin
FROM v_reservasi_detail
WHERE id_pengguna = 2
ORDER BY tanggal DESC, jam_mulai;

-- 6. Admin: daftar permintaan yang menunggu persetujuan
SELECT * FROM v_reservasi_detail
WHERE status = 'Menunggu'
ORDER BY tanggal, jam_mulai;

-- 7. Admin: setujui reservasi id 2 (oleh admin id 1)
UPDATE reservasi
SET status = 'Disetujui', catatan_admin = 'Disetujui', diproses_oleh = 1
WHERE id_reservasi = 2 AND status = 'Menunggu';

-- 8. Laporan: ruang paling sering dipakai
SELECT r.nama_ruang, COUNT(rv.id_reservasi) AS total_reservasi
FROM ruang r
LEFT JOIN reservasi rv ON rv.id_ruang = r.id_ruang AND rv.status = 'Disetujui'
GROUP BY r.id_ruang, r.nama_ruang
ORDER BY total_reservasi DESC;

-- 9. Tes tambah reservasi baru (sukses). Jalankan sekali saja.
INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta)
VALUES (2, 4, 2, DATE '2027-01-20', 'Diskusi kelompok tugas akhir', 10)
RETURNING id_reservasi;

-- 10. Tes bentrok: jalankan query 9 DUA KALI -> error 23505 (jadwal bentrok)
-- 11. Tes kapasitas: peserta 99 di Ruang Diskusi D (maks 15) -> error 23514
-- INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta)
-- VALUES (2, 4, 3, DATE '2027-01-21', 'Tes kapasitas', 99);
