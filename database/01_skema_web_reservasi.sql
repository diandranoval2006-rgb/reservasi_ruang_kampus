-- =====================================================================
-- DATABASE WEB RESERVASI RUANG KELAS (Neon PostgreSQL)
-- Halaman yang didukung: Login/Register, Dashboard, Daftar Ruang,
-- Detail Ruang + Jadwal, Form Reservasi, Riwayat Saya, Admin (kelola
-- ruang & persetujuan reservasi).
--
-- CATATAN: skema ini menggantikan tabel praktikum sebelumnya.
-- Jalankan di database/branch BARU, atau hapus tabel lama dulu:
--   DROP TABLE IF EXISTS pemesanan, ruang CASCADE;
-- =====================================================================

-- 1. PENGGUNA (untuk halaman login/register & hak akses)
CREATE TABLE IF NOT EXISTS pengguna (
    id_pengguna    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nama_lengkap   VARCHAR(100) NOT NULL,
    email          VARCHAR(120) NOT NULL UNIQUE,
    password_hash  TEXT NOT NULL,              -- simpan hash (bcrypt), BUKAN password asli
    nim_nip        VARCHAR(30) UNIQUE,
    role           VARCHAR(12) NOT NULL DEFAULT 'mahasiswa'
                   CHECK (role IN ('mahasiswa', 'dosen', 'admin')),
    dibuat_pada    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. RUANG (halaman Daftar Ruang & Detail Ruang)
CREATE TABLE IF NOT EXISTS ruang (
    id_ruang     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nama_ruang   VARCHAR(80) NOT NULL UNIQUE,
    gedung       VARCHAR(80) NOT NULL,
    lantai       INTEGER NOT NULL DEFAULT 1,
    kapasitas    INTEGER NOT NULL CHECK (kapasitas > 0),
    deskripsi    TEXT,
    foto_url     TEXT,
    aktif        BOOLEAN NOT NULL DEFAULT TRUE   -- FALSE = ruang tidak bisa dipesan
);

-- 3. FASILITAS (proyektor, AC, dll) + relasi many-to-many ke ruang
CREATE TABLE IF NOT EXISTS fasilitas (
    id_fasilitas   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nama_fasilitas VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS ruang_fasilitas (
    id_ruang     BIGINT NOT NULL REFERENCES ruang(id_ruang) ON DELETE CASCADE,
    id_fasilitas BIGINT NOT NULL REFERENCES fasilitas(id_fasilitas) ON DELETE CASCADE,
    PRIMARY KEY (id_ruang, id_fasilitas)
);

-- 4. SESI (slot waktu yang bisa dipilih di form)
CREATE TABLE IF NOT EXISTS sesi (
    id_sesi      SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nama_sesi    VARCHAR(20) NOT NULL UNIQUE,
    jam_mulai    TIME NOT NULL,
    jam_selesai  TIME NOT NULL,
    CHECK (jam_selesai > jam_mulai)
);

-- 5. RESERVASI (form reservasi, riwayat, persetujuan admin)
CREATE TABLE IF NOT EXISTS reservasi (
    id_reservasi   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pengguna    BIGINT NOT NULL REFERENCES pengguna(id_pengguna) ON DELETE RESTRICT,
    id_ruang       BIGINT NOT NULL REFERENCES ruang(id_ruang)       ON DELETE RESTRICT,
    id_sesi        SMALLINT NOT NULL REFERENCES sesi(id_sesi)       ON DELETE RESTRICT,
    tanggal        DATE NOT NULL,
    keperluan      VARCHAR(200) NOT NULL,
    jumlah_peserta INTEGER NOT NULL CHECK (jumlah_peserta > 0),
    status         VARCHAR(12) NOT NULL DEFAULT 'Menunggu'
                   CHECK (status IN ('Menunggu', 'Disetujui', 'Ditolak', 'Dibatalkan')),
    catatan_admin  TEXT,
    diproses_oleh  BIGINT REFERENCES pengguna(id_pengguna) ON DELETE SET NULL,
    dibuat_pada    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    diperbarui_pada TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Anti-bentrok: ruang+tanggal+sesi hanya boleh satu reservasi AKTIF.
-- Reservasi yang Ditolak/Dibatalkan tidak mengunci slot, jadi slot bisa dipesan lagi.
CREATE UNIQUE INDEX IF NOT EXISTS uq_reservasi_slot_aktif
    ON reservasi (id_ruang, tanggal, id_sesi)
    WHERE status IN ('Menunggu', 'Disetujui');

CREATE INDEX IF NOT EXISTS idx_reservasi_pengguna ON reservasi (id_pengguna, tanggal DESC);
CREATE INDEX IF NOT EXISTS idx_reservasi_status   ON reservasi (status);

-- 6. TRIGGER validasi: kapasitas, ruang aktif, dan tanggal tidak boleh lampau
CREATE OR REPLACE FUNCTION validasi_reservasi()
RETURNS TRIGGER AS $$
DECLARE
    v_kapasitas INTEGER;
    v_aktif     BOOLEAN;
BEGIN
    SELECT kapasitas, aktif INTO v_kapasitas, v_aktif
    FROM ruang WHERE id_ruang = NEW.id_ruang;

    IF NEW.jumlah_peserta > v_kapasitas THEN
        RAISE EXCEPTION 'Jumlah peserta (%) melebihi kapasitas ruang (%)',
                        NEW.jumlah_peserta, v_kapasitas
              USING ERRCODE = '23514';
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF NOT v_aktif THEN
            RAISE EXCEPTION 'Ruang sedang tidak tersedia untuk dipesan'
                  USING ERRCODE = '23514';
        END IF;
        IF NEW.tanggal < CURRENT_DATE THEN
            RAISE EXCEPTION 'Tanggal reservasi tidak boleh di masa lalu'
                  USING ERRCODE = '23514';
        END IF;
    END IF;

    NEW.diperbarui_pada := NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_validasi_reservasi ON reservasi;
CREATE TRIGGER trg_validasi_reservasi
    BEFORE INSERT OR UPDATE ON reservasi
    FOR EACH ROW EXECUTE FUNCTION validasi_reservasi();

-- 7. VIEW (memudahkan query di aplikasi)
CREATE OR REPLACE VIEW v_reservasi_detail AS
SELECT rv.id_reservasi, rv.tanggal, rv.status, rv.keperluan, rv.jumlah_peserta,
       rv.catatan_admin, rv.dibuat_pada,
       p.id_pengguna, p.nama_lengkap AS nama_pemesan, p.email, p.role,
       r.id_ruang, r.nama_ruang, r.gedung, r.lantai, r.kapasitas,
       s.id_sesi, s.nama_sesi, s.jam_mulai, s.jam_selesai
FROM reservasi rv
JOIN pengguna p ON p.id_pengguna = rv.id_pengguna
JOIN ruang    r ON r.id_ruang    = rv.id_ruang
JOIN sesi     s ON s.id_sesi     = rv.id_sesi;

-- =====================================================================
-- DATA AWAL
-- =====================================================================
INSERT INTO sesi (nama_sesi, jam_mulai, jam_selesai) VALUES
    ('Sesi 1', '07:30', '09:30'),
    ('Sesi 2', '09:30', '11:30'),
    ('Sesi 3', '12:30', '14:30'),
    ('Sesi 4', '14:30', '16:30')
ON CONFLICT (nama_sesi) DO NOTHING;

INSERT INTO fasilitas (nama_fasilitas) VALUES
    ('Proyektor'), ('AC'), ('Whiteboard'), ('Wi-Fi'), ('Sound System'), ('Komputer')
ON CONFLICT (nama_fasilitas) DO NOTHING;

INSERT INTO ruang (nama_ruang, gedung, lantai, kapasitas, deskripsi) VALUES
    ('Lab Komputer A',  'Gedung Teknik',   2, 30, 'Laboratorium dengan 30 unit komputer.'),
    ('Ruang Kelas B',   'Gedung Utama',    1, 40, 'Ruang kelas reguler.'),
    ('Ruang Seminar C', 'Gedung Rektorat', 3, 80, 'Ruang seminar untuk acara besar.'),
    ('Ruang Diskusi D', 'Gedung Utama',    2, 15, 'Ruang kecil untuk diskusi kelompok.')
ON CONFLICT (nama_ruang) DO NOTHING;

INSERT INTO ruang_fasilitas (id_ruang, id_fasilitas)
SELECT r.id_ruang, f.id_fasilitas
FROM (VALUES
    ('Lab Komputer A',  'Proyektor'), ('Lab Komputer A',  'AC'),
    ('Lab Komputer A',  'Komputer'),  ('Lab Komputer A',  'Wi-Fi'),
    ('Ruang Kelas B',   'Proyektor'), ('Ruang Kelas B',   'Whiteboard'),
    ('Ruang Kelas B',   'AC'),
    ('Ruang Seminar C', 'Proyektor'), ('Ruang Seminar C', 'Sound System'),
    ('Ruang Seminar C', 'AC'),        ('Ruang Seminar C', 'Wi-Fi'),
    ('Ruang Diskusi D', 'Whiteboard'),('Ruang Diskusi D', 'Wi-Fi')
) AS x(nama_ruang, nama_fasilitas)
JOIN ruang r     ON r.nama_ruang = x.nama_ruang
JOIN fasilitas f ON f.nama_fasilitas = x.nama_fasilitas
ON CONFLICT DO NOTHING;

-- Akun contoh. password_hash di bawah hanya PLACEHOLDER.
-- Di aplikasi, buat hash asli dengan bcrypt saat register.
INSERT INTO pengguna (nama_lengkap, email, password_hash, nim_nip, role) VALUES
    ('Admin Kampus',  'admin@kampus.ac.id',  'GANTI_DENGAN_HASH_BCRYPT', 'ADM001', 'admin'),
    ('Budi Santoso',  'budi@kampus.ac.id',   'GANTI_DENGAN_HASH_BCRYPT', '2301001', 'mahasiswa'),
    ('Siti Rahma',    'siti@kampus.ac.id',   'GANTI_DENGAN_HASH_BCRYPT', '2301002', 'mahasiswa'),
    ('Dr. Andi Wijaya','andi@kampus.ac.id',  'GANTI_DENGAN_HASH_BCRYPT', '198001', 'dosen')
ON CONFLICT (email) DO NOTHING;

-- Reservasi contoh (tanggal di masa depan agar lolos validasi)
INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta, status)
SELECT p.id_pengguna, r.id_ruang, s.id_sesi, x.tanggal, x.keperluan, x.peserta, x.status
FROM (VALUES
    ('budi@kampus.ac.id', 'Lab Komputer A',  'Sesi 1', DATE '2027-01-12', 'Praktikum basis data kelompok', 25, 'Disetujui'),
    ('siti@kampus.ac.id', 'Ruang Kelas B',   'Sesi 3', DATE '2027-01-13', 'Belajar bersama UAS',          35, 'Menunggu'),
    ('andi@kampus.ac.id', 'Ruang Seminar C', 'Sesi 2', DATE '2027-01-14', 'Seminar proposal skripsi',     60, 'Disetujui')
) AS x(email, nama_ruang, nama_sesi, tanggal, keperluan, peserta, status)
JOIN pengguna p ON p.email = x.email
JOIN ruang r    ON r.nama_ruang = x.nama_ruang
JOIN sesi s     ON s.nama_sesi = x.nama_sesi
WHERE NOT EXISTS (
    SELECT 1 FROM reservasi rv
    WHERE rv.id_ruang = r.id_ruang AND rv.tanggal = x.tanggal
      AND rv.id_sesi = s.id_sesi AND rv.status IN ('Menunggu','Disetujui')
);

SELECT (SELECT COUNT(*) FROM pengguna)  AS pengguna,
       (SELECT COUNT(*) FROM ruang)     AS ruang,
       (SELECT COUNT(*) FROM reservasi) AS reservasi;
