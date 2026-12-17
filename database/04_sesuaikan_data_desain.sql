-- =====================================================================
-- 04 - Menyesuaikan data contoh dengan desain RuangKu.
-- Jalankan SETELAH 01_skema_web_reservasi.sql. Aman dijalankan ulang.
-- Jalankan seluruhnya sekaligus (satu kali Run).
-- =====================================================================

-- 1. Kolom nama file foto ruang (gambar ada di folder static/images)
ALTER TABLE ruang ADD COLUMN IF NOT EXISTS foto_url TEXT;

-- 2. Data ruang sesuai desain
UPDATE ruang SET gedung='Gedung Teknik',       lantai=2, kapasitas=40, foto_url='ruang-lab-komputer.jpg',
  deskripsi='Laboratorium komputer dengan 40 unit PC praktikum, jaringan cepat, dan proyektor untuk kuliah serta pelatihan.'
  WHERE nama_ruang='Lab Komputer A';
UPDATE ruang SET gedung='Gedung Kuliah Umum',  lantai=1, kapasitas=50, foto_url='ruang-kelas.jpg',
  deskripsi='Ruang kelas reguler yang nyaman untuk perkuliahan dan kegiatan kelas.'
  WHERE nama_ruang='Ruang Kelas B';
UPDATE ruang SET gedung='Gedung Rektorat',     lantai=3, kapasitas=80, foto_url='ruang-seminar.jpg',
  deskripsi='Ruang seminar berkapasitas besar dengan sound system untuk seminar dan acara kampus.'
  WHERE nama_ruang='Ruang Seminar C';
UPDATE ruang SET gedung='Perpustakaan Pusat',  lantai=2, kapasitas=12, foto_url='ruang-diskusi.jpg',
  deskripsi='Ruang diskusi kecil untuk kerja kelompok dan belajar bersama.'
  WHERE nama_ruang='Ruang Diskusi D';

-- 3. Fasilitas sesuai desain
DELETE FROM ruang_fasilitas;
INSERT INTO ruang_fasilitas (id_ruang, id_fasilitas)
SELECT r.id_ruang, f.id_fasilitas
FROM (VALUES
  ('Lab Komputer A','Proyektor'),('Lab Komputer A','AC'),('Lab Komputer A','Wi-Fi'),('Lab Komputer A','Komputer'),
  ('Ruang Kelas B','Proyektor'),('Ruang Kelas B','AC'),('Ruang Kelas B','Wi-Fi'),
  ('Ruang Seminar C','Proyektor'),('Ruang Seminar C','AC'),('Ruang Seminar C','Wi-Fi'),
  ('Ruang Diskusi D','AC'),('Ruang Diskusi D','Wi-Fi')
) AS x(nr, nf)
JOIN ruang r ON r.nama_ruang = x.nr
JOIN fasilitas f ON f.nama_fasilitas = x.nf;

-- 4. Pengguna sesuai desain
UPDATE pengguna SET nama_lengkap='Siti Rahmawati' WHERE email='admin@kampus.ac.id';
INSERT INTO pengguna (nama_lengkap, email, password_hash, nim_nip, role) VALUES
  ('Dr. Ratna Wijaya', 'ratna@kampus.ac.id',          'GANTI_DENGAN_HASH_BCRYPT', '198502', 'dosen'),
  ('Andi Pratama',     'andi.pratama@kampus.ac.id',   'GANTI_DENGAN_HASH_BCRYPT', '2301003', 'mahasiswa')
ON CONFLICT (email) DO NOTHING;

-- 5. Reservasi contoh (tanggal lampau butuh trigger dimatikan sementara)
ALTER TABLE reservasi DISABLE TRIGGER trg_validasi_reservasi;

INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta, status, diproses_oleh)
SELECT p.id_pengguna, r.id_ruang, s.id_sesi, x.tgl, x.kep, x.jml, x.st,
       CASE WHEN x.st IN ('Disetujui','Ditolak') THEN (SELECT id_pengguna FROM pengguna WHERE email='admin@kampus.ac.id') END
FROM (VALUES
  ('budi@kampus.ac.id',         'Lab Komputer A',  'Sesi 1', DATE '2026-12-18', 'Praktikum Pemrograman Web',       35, 'Disetujui'),
  ('budi@kampus.ac.id',         'Ruang Seminar C', 'Sesi 3', DATE '2026-12-21', 'Seminar Proposal Tugas Akhir',    60, 'Menunggu'),
  ('budi@kampus.ac.id',         'Ruang Diskusi D', 'Sesi 2', DATE '2026-12-23', 'Diskusi Kelompok Basis Data',      8, 'Disetujui'),
  ('budi@kampus.ac.id',         'Ruang Kelas B',   'Sesi 2', DATE '2026-12-10', 'Rapat Himpunan Mahasiswa',        28, 'Ditolak'),
  ('budi@kampus.ac.id',         'Ruang Diskusi D', 'Sesi 4', DATE '2026-12-05', 'Kelompok Belajar Basis Data',      8, 'Dibatalkan'),
  ('ratna@kampus.ac.id',        'Lab Komputer A',  'Sesi 1', DATE '2026-12-22', 'Ujian Praktikum Kecerdasan Buatan',30, 'Menunggu'),
  ('andi.pratama@kampus.ac.id', 'Ruang Kelas B',   'Sesi 2', DATE '2026-12-24', 'Workshop Desain Antarmuka',       40, 'Menunggu')
) AS x(email, nr, ns, tgl, kep, jml, st)
JOIN pengguna p ON p.email = x.email
JOIN ruang r    ON r.nama_ruang = x.nr
JOIN sesi s     ON s.nama_sesi = x.ns
WHERE NOT EXISTS (SELECT 1 FROM reservasi v WHERE v.id_ruang = r.id_ruang AND v.id_sesi = s.id_sesi
                  AND v.tanggal = x.tgl AND v.status = x.st);

-- Data pemakaian Desember 2026 (hari kerja) agar halaman Laporan ada isinya
INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta, status, diproses_oleh)
SELECT (SELECT id_pengguna FROM pengguna WHERE email = x.email),
       (SELECT id_ruang FROM ruang WHERE nama_ruang = x.nr),
       (SELECT id_sesi FROM sesi WHERE nama_sesi = x.ns),
       d::date, 'Kegiatan perkuliahan', x.jml, 'Disetujui',
       (SELECT id_pengguna FROM pengguna WHERE email='admin@kampus.ac.id')
FROM generate_series(DATE '2026-12-01', DATE '2026-12-16', INTERVAL '1 day') AS d
JOIN (VALUES
  ('Lab Komputer A',  'Sesi 1', 'andi@kampus.ac.id', 30, ARRAY[1,2,3,4,5]),
  ('Lab Komputer A',  'Sesi 3', 'andi@kampus.ac.id', 30, ARRAY[1,2,3,4,5]),
  ('Ruang Kelas B',   'Sesi 2', 'siti@kampus.ac.id', 35, ARRAY[1,2,3,4,5]),
  ('Ruang Seminar C', 'Sesi 3', 'andi@kampus.ac.id', 50, ARRAY[1,3,5]),
  ('Ruang Diskusi D', 'Sesi 1', 'siti@kampus.ac.id',  8, ARRAY[2,4])
) AS x(nr, ns, email, jml, hari) ON EXTRACT(ISODOW FROM d)::int = ANY (x.hari)
WHERE d::date <> DATE '2026-12-10'
ON CONFLICT DO NOTHING;

ALTER TABLE reservasi ENABLE TRIGGER trg_validasi_reservasi;

SELECT (SELECT COUNT(*) FROM ruang) AS ruang, (SELECT COUNT(*) FROM pengguna) AS pengguna,
       (SELECT COUNT(*) FROM reservasi) AS reservasi;
