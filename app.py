import os
import calendar
from datetime import date, datetime
from functools import wraps

import psycopg2
import psycopg2.extras
from dotenv import load_dotenv
from flask import (Flask, render_template, request, redirect, url_for,
                   session, flash, g, abort)
from werkzeug.security import generate_password_hash, check_password_hash

load_dotenv()

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "ganti-di-file-env")
DATABASE_URL = os.environ.get("DATABASE_URL")

BULAN_SINGKAT = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"]
BULAN_PANJANG = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus",
                 "September", "Oktober", "November", "Desember"]
HARI = ["Sen", "Sel", "Rab", "Kam", "Jum", "Sab", "Min"]
STATUS_VALID = ["Menunggu", "Disetujui", "Ditolak", "Dibatalkan"]


# ---------------------------------------------------------------- database
def get_db():
    if "db" not in g:
        if not DATABASE_URL:
            raise RuntimeError("DATABASE_URL belum diisi. Salin .env.example menjadi .env lalu isi connection string Neon.")
        g.db = psycopg2.connect(DATABASE_URL, cursor_factory=psycopg2.extras.RealDictCursor)
    return g.db


@app.teardown_appcontext
def close_db(_exc=None):
    db = g.pop("db", None)
    if db is not None:
        db.close()


def query(sql, params=(), one=False):
    """SELECT: kembalikan satu baris (one=True) atau daftar baris."""
    db = get_db()
    with db.cursor() as cur:
        cur.execute(sql, params)
        hasil = cur.fetchone() if one else cur.fetchall()
    db.commit()
    return hasil


def execute(sql, params=()):
    """INSERT/UPDATE/DELETE. Mengembalikan baris RETURNING (jika ada) dan otomatis rollback saat error."""
    db = get_db()
    try:
        with db.cursor() as cur:
            cur.execute(sql, params)
            hasil = cur.fetchone() if cur.description else None
            jumlah = cur.rowcount
        db.commit()
        return hasil if hasil is not None else jumlah
    except Exception:
        db.rollback()
        raise


# ---------------------------------------------------------------- filter template
@app.template_filter("tgl")
def f_tgl(d):
    return f"{d.day:02d} {BULAN_SINGKAT[d.month - 1]} {d.year}"


@app.template_filter("tgl_hari")
def f_tgl_hari(d):
    return f"{HARI[d.weekday()]}, {d.day} {BULAN_SINGKAT[d.month - 1]} {d.year}"


@app.template_filter("jam")
def f_jam(t):
    return t.strftime("%H:%M")


@app.template_filter("ikon")
def f_ikon(nama):
    n = (nama or "").lower()
    if "lab" in n:
        return "computer"
    if "seminar" in n:
        return "school"
    if "diskusi" in n:
        return "groups"
    return "meeting_room"


@app.template_filter("ikon_fasilitas")
def f_ikon_fasilitas(nama):
    return {"Proyektor": "videocam", "AC": "ac_unit", "Wi-Fi": "wifi", "Komputer": "desktop_windows",
            "Whiteboard": "draw", "Sound System": "speaker"}.get(nama, "check_circle")


# ---------------------------------------------------------------- auth
@app.before_request
def muat_pengguna():
    g.user = None
    if request.endpoint == "static":
        return
    uid = session.get("uid")
    if uid:
        g.user = query("SELECT id_pengguna, nama_lengkap, email, role, nim_nip FROM pengguna "
                       "WHERE id_pengguna = %s", (uid,), one=True)
        if g.user is None:
            session.clear()


@app.context_processor
def konteks():
    return {"user": g.get("user"), "hari_ini": date.today().isoformat()}


def login_required(f):
    @wraps(f)
    def wrapper(*a, **kw):
        if g.user is None:
            return redirect(url_for("login"))
        return f(*a, **kw)
    return wrapper


def admin_required(f):
    @wraps(f)
    @login_required
    def wrapper(*a, **kw):
        if g.user["role"] != "admin":
            flash("Halaman tersebut khusus admin.", "error")
            return redirect(url_for("dashboard"))
        return f(*a, **kw)
    return wrapper


def beranda_untuk(user):
    return url_for("admin_persetujuan") if user["role"] == "admin" else url_for("dashboard")


@app.route("/")
def index():
    if g.user:
        return redirect(beranda_untuk(g.user))
    return redirect(url_for("login"))


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        email = request.form.get("email", "").strip().lower()
        password = request.form.get("password", "")
        u = query("SELECT * FROM pengguna WHERE email = %s", (email,), one=True)
        if u and check_password_hash(u["password_hash"], password):
            session.clear()
            session["uid"] = u["id_pengguna"]
            return redirect(beranda_untuk(u))
        flash("Email atau kata sandi salah.", "error")
    elif g.user:
        return redirect(beranda_untuk(g.user))
    return render_template("login.html")


@app.route("/register", methods=["GET", "POST"])
def register():
    if request.method == "POST":
        nama = request.form.get("nama_lengkap", "").strip()
        email = request.form.get("email", "").strip().lower()
        nim = request.form.get("nim_nip", "").strip() or None
        pw = request.form.get("password", "")
        role = request.form.get("role", "mahasiswa")
        if role not in ("mahasiswa", "dosen"):
            role = "mahasiswa"
        if not nama or not email:
            flash("Nama dan email wajib diisi.", "error")
        elif len(pw) < 8:
            flash("Kata sandi minimal 8 karakter.", "error")
        elif pw != request.form.get("konfirmasi", ""):
            flash("Konfirmasi kata sandi tidak sama.", "error")
        else:
            try:
                execute("INSERT INTO pengguna (nama_lengkap, email, password_hash, nim_nip, role) "
                        "VALUES (%s, %s, %s, %s, %s)",
                        (nama, email, generate_password_hash(pw), nim, role))
                flash("Pendaftaran berhasil, silakan masuk.", "success")
                return redirect(url_for("login"))
            except psycopg2.errors.UniqueViolation:
                flash("Email atau NIM/NIP sudah terdaftar.", "error")
    return render_template("register.html")


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


# ---------------------------------------------------------------- halaman pengguna
@app.route("/dashboard")
@login_required
def dashboard():
    uid = g.user["id_pengguna"]
    baris = query("SELECT status, COUNT(*) AS n FROM reservasi WHERE id_pengguna = %s GROUP BY status", (uid,))
    per_status = {b["status"]: b["n"] for b in baris}
    stats = {"total": sum(per_status.values()), "menunggu": per_status.get("Menunggu", 0),
             "disetujui": per_status.get("Disetujui", 0), "dibatalkan": per_status.get("Dibatalkan", 0)}
    mendatang = query("SELECT * FROM v_reservasi_detail WHERE id_pengguna = %s AND tanggal >= CURRENT_DATE "
                      "AND status IN ('Menunggu', 'Disetujui') ORDER BY tanggal, jam_mulai LIMIT 5", (uid,))
    return render_template("dashboard.html", stats=stats, mendatang=mendatang)


@app.route("/ruang")
@login_required
def daftar_ruang():
    try:
        kap = int(request.args.get("kapasitas", 0) or 0)
    except ValueError:
        kap = 0
    f = {"q": request.args.get("q", "").strip(), "kapasitas": kap,
         "gedung": request.args.get("gedung", ""), "fasilitas": request.args.get("fasilitas", "")}
    where, params = ["r.aktif = TRUE"], []
    if f["q"]:
        where.append("(r.nama_ruang ILIKE %s OR r.gedung ILIKE %s)")
        params += [f"%{f['q']}%"] * 2
    if kap > 0:
        where.append("r.kapasitas >= %s")
        params.append(kap)
    if f["gedung"]:
        where.append("r.gedung = %s")
        params.append(f["gedung"])
    if f["fasilitas"]:
        where.append("EXISTS (SELECT 1 FROM ruang_fasilitas x JOIN fasilitas ff ON ff.id_fasilitas = x.id_fasilitas "
                     "WHERE x.id_ruang = r.id_ruang AND ff.nama_fasilitas = %s)")
        params.append(f["fasilitas"])
    ruang = query(f"""
        SELECT r.*, COALESCE(r.foto_url, 'ruang-kelas.jpg') AS foto,
               COALESCE(array_agg(fa.nama_fasilitas ORDER BY fa.nama_fasilitas)
                        FILTER (WHERE fa.nama_fasilitas IS NOT NULL), '{{}}') AS fasilitas
        FROM ruang r
        LEFT JOIN ruang_fasilitas rf ON rf.id_ruang = r.id_ruang
        LEFT JOIN fasilitas fa ON fa.id_fasilitas = rf.id_fasilitas
        WHERE {' AND '.join(where)}
        GROUP BY r.id_ruang ORDER BY r.nama_ruang""", params)
    gedung = [x["gedung"] for x in query("SELECT DISTINCT gedung FROM ruang WHERE aktif ORDER BY gedung")]
    return render_template("daftar-ruang.html", ruang=ruang, f=f, daftar_gedung=gedung)


def parse_tanggal(teks, default=None):
    try:
        return datetime.strptime(teks, "%Y-%m-%d").date()
    except (TypeError, ValueError):
        return default or date.today()


@app.route("/ruang/<int:id_ruang>")
@login_required
def detail_ruang(id_ruang):
    r = query("SELECT *, COALESCE(foto_url, 'ruang-kelas.jpg') AS foto FROM ruang WHERE id_ruang = %s",
              (id_ruang,), one=True)
    if r is None:
        abort(404)
    fasilitas = [x["nama_fasilitas"] for x in query(
        "SELECT f.nama_fasilitas FROM ruang_fasilitas rf JOIN fasilitas f ON f.id_fasilitas = rf.id_fasilitas "
        "WHERE rf.id_ruang = %s ORDER BY f.nama_fasilitas", (id_ruang,))]
    tanggal = parse_tanggal(request.args.get("tanggal"))
    slots = query("""
        SELECT s.id_sesi, s.nama_sesi, s.jam_mulai, s.jam_selesai,
               (rv.id_reservasi IS NULL AND %s >= CURRENT_DATE AND %s) AS tersedia
        FROM sesi s
        LEFT JOIN reservasi rv ON rv.id_sesi = s.id_sesi AND rv.id_ruang = %s AND rv.tanggal = %s
             AND rv.status IN ('Menunggu', 'Disetujui')
        ORDER BY s.jam_mulai""", (tanggal, r["aktif"], id_ruang, tanggal))
    return render_template("detail-ruang.html", r=r, fasilitas=fasilitas, slots=slots, tanggal=tanggal.isoformat())


@app.route("/reservasi/baru", methods=["GET", "POST"])
@login_required
def form_reservasi():
    ruang = query("SELECT * FROM ruang WHERE aktif = TRUE ORDER BY nama_ruang")
    sesi = query("SELECT * FROM sesi ORDER BY jam_mulai")
    sumber = request.form if request.method == "POST" else request.args
    def angka(k, d=None):
        try:
            return int(sumber.get(k))
        except (TypeError, ValueError):
            return d
    form = {"id_ruang": angka("id_ruang") or angka("ruang") or (ruang[0]["id_ruang"] if ruang else None),
            "id_sesi": angka("id_sesi") or angka("sesi") or (sesi[0]["id_sesi"] if sesi else None),
            "tanggal": parse_tanggal(sumber.get("tanggal")).isoformat(),
            "jumlah_peserta": sumber.get("jumlah_peserta", ""), "keperluan": sumber.get("keperluan", "")}
    error = None
    if request.method == "POST":
        peserta = angka("jumlah_peserta", 0)
        tanggal = parse_tanggal(sumber.get("tanggal"))
        if peserta < 1 or not form["keperluan"].strip():
            error = {"judul": "Data belum lengkap", "pesan": "Isi jumlah peserta (minimal 1) dan keperluan."}
        else:
            try:
                execute("INSERT INTO reservasi (id_pengguna, id_ruang, id_sesi, tanggal, keperluan, jumlah_peserta) "
                        "VALUES (%s, %s, %s, %s, %s, %s)",
                        (g.user["id_pengguna"], form["id_ruang"], form["id_sesi"], tanggal,
                         form["keperluan"].strip(), peserta))
                flash("Reservasi berhasil diajukan dan menunggu persetujuan admin.", "success")
                return redirect(url_for("riwayat"))
            except psycopg2.errors.UniqueViolation:
                nama_sesi = next((s["nama_sesi"] for s in sesi if s["id_sesi"] == form["id_sesi"]), "Sesi tersebut")
                error = {"judul": "Jadwal sudah dipesan, pilih sesi lain",
                         "pesan": f"{nama_sesi} pada tanggal tersebut sudah terisi. Silakan pilih sesi atau tanggal lain."}
            except psycopg2.Error as e:
                if e.pgcode == "23514":   # kapasitas / ruang nonaktif / tanggal lampau
                    error = {"judul": "Reservasi tidak dapat diproses", "pesan": e.diag.message_primary}
                else:
                    raise
    kap_awal = next((r["kapasitas"] for r in ruang if r["id_ruang"] == form["id_ruang"]), "")
    return render_template("form-reservasi.html", ruang=ruang, sesi=sesi, form=form, error=error, kap_awal=kap_awal)


@app.route("/riwayat")
@login_required
def riwayat():
    status = request.args.get("status", "Semua")
    if status not in STATUS_VALID:
        status = "Semua"
    sql = ("SELECT *, (status IN ('Menunggu', 'Disetujui') AND tanggal >= CURRENT_DATE) AS bisa_batal "
           "FROM v_reservasi_detail WHERE id_pengguna = %s")
    params = [g.user["id_pengguna"]]
    if status != "Semua":
        sql += " AND status = %s"
        params.append(status)
    rows = query(sql + " ORDER BY tanggal DESC, jam_mulai", params)
    return render_template("riwayat-reservasi.html", rows=rows, sel=status)


@app.route("/reservasi/<int:id_reservasi>/batal", methods=["POST"])
@login_required
def batal_reservasi(id_reservasi):
    n = execute("UPDATE reservasi SET status = 'Dibatalkan' WHERE id_reservasi = %s AND id_pengguna = %s "
                "AND status IN ('Menunggu', 'Disetujui')", (id_reservasi, g.user["id_pengguna"]))
    flash("Reservasi dibatalkan." if n else "Reservasi tidak dapat dibatalkan.", "success" if n else "error")
    return redirect(url_for("riwayat"))


# ---------------------------------------------------------------- halaman admin
@app.route("/admin/persetujuan")
@admin_required
def admin_persetujuan():
    rows = query("SELECT * FROM v_reservasi_detail WHERE status = 'Menunggu' ORDER BY tanggal, jam_mulai")
    return render_template("admin-persetujuan.html", rows=rows)


@app.route("/admin/reservasi/<int:id_reservasi>/proses", methods=["POST"])
@admin_required
def admin_proses(id_reservasi):
    aksi = request.form.get("aksi")
    if aksi not in ("Disetujui", "Ditolak"):
        abort(400)
    catatan = request.form.get("catatan", "").strip() or None
    try:
        n = execute("UPDATE reservasi SET status = %s, catatan_admin = %s, diproses_oleh = %s "
                    "WHERE id_reservasi = %s AND status = 'Menunggu'",
                    (aksi, catatan, g.user["id_pengguna"], id_reservasi))
        flash(f"Reservasi {aksi.lower()}." if n else "Reservasi sudah diproses sebelumnya.", "success" if n else "error")
    except psycopg2.Error as e:
        flash(e.diag.message_primary or "Gagal memproses reservasi.", "error")
    return redirect(url_for("admin_persetujuan"))


@app.route("/admin/ruang")
@admin_required
def admin_kelola_ruang():
    return render_template("admin-kelola-ruang.html", ruang=query("SELECT * FROM ruang ORDER BY id_ruang"))


@app.route("/admin/ruang/simpan", methods=["POST"])
@admin_required
def admin_simpan_ruang():
    nama = request.form.get("nama_ruang", "").strip()
    gedung = request.form.get("gedung", "").strip()
    try:
        kap = int(request.form.get("kapasitas", ""))
    except ValueError:
        kap = 0
    if not nama or not gedung or kap < 1:
        flash("Nama, gedung, dan kapasitas (minimal 1) wajib diisi.", "error")
        return redirect(url_for("admin_kelola_ruang"))
    id_ruang = request.form.get("id_ruang")
    try:
        if id_ruang:
            execute("UPDATE ruang SET nama_ruang = %s, gedung = %s, kapasitas = %s WHERE id_ruang = %s",
                    (nama, gedung, kap, int(id_ruang)))
            flash("Data ruang diperbarui.", "success")
        else:
            execute("INSERT INTO ruang (nama_ruang, gedung, kapasitas, foto_url) VALUES (%s, %s, %s, 'ruang-kelas.jpg')",
                    (nama, gedung, kap))
            flash("Ruang baru ditambahkan.", "success")
    except psycopg2.errors.UniqueViolation:
        flash("Nama ruang sudah dipakai.", "error")
    return redirect(url_for("admin_kelola_ruang"))


@app.route("/admin/ruang/<int:id_ruang>/toggle", methods=["POST"])
@admin_required
def admin_toggle_ruang(id_ruang):
    execute("UPDATE ruang SET aktif = NOT aktif WHERE id_ruang = %s", (id_ruang,))
    return redirect(url_for("admin_kelola_ruang"))


@app.route("/admin/ruang/<int:id_ruang>/hapus", methods=["POST"])
@admin_required
def admin_hapus_ruang(id_ruang):
    try:
        execute("DELETE FROM ruang WHERE id_ruang = %s", (id_ruang,))
        flash("Ruang dihapus.", "success")
    except psycopg2.errors.ForeignKeyViolation:
        flash("Ruang masih punya riwayat reservasi, jadi tidak bisa dihapus. Nonaktifkan saja.", "error")
    return redirect(url_for("admin_kelola_ruang"))


@app.route("/admin/laporan")
@admin_required
def admin_laporan():
    hari_ini = date.today()
    awal = hari_ini.replace(day=1)
    akhir = date(awal.year + (awal.month == 12), awal.month % 12 + 1, 1)
    awal_lalu = date(awal.year - (awal.month == 1), (awal.month - 2) % 12 + 1, 1)
    total = query("SELECT COUNT(*) AS n FROM reservasi WHERE tanggal >= %s AND tanggal < %s", (awal, akhir), one=True)["n"]
    lalu = query("SELECT COUNT(*) AS n FROM reservasi WHERE tanggal >= %s AND tanggal < %s", (awal_lalu, awal), one=True)["n"]
    st = {b["status"]: b["n"] for b in query(
        "SELECT status, COUNT(*) AS n FROM reservasi WHERE tanggal >= %s AND tanggal < %s GROUP BY status", (awal, akhir))}
    setuju, tolak = st.get("Disetujui", 0), st.get("Ditolak", 0)
    diproses = setuju + tolak
    n_ruang = query("SELECT COUNT(*) AS n FROM ruang WHERE aktif", one=True)["n"]
    n_sesi = query("SELECT COUNT(*) AS n FROM sesi", one=True)["n"]
    hari_kerja = sum(1 for d in range(1, calendar.monthrange(awal.year, awal.month)[1] + 1)
                     if date(awal.year, awal.month, d).weekday() < 5)
    kapasitas_slot = max(n_ruang * n_sesi * hari_kerja, 1)
    bars = query("""SELECT r.nama_ruang, COUNT(rv.id_reservasi) AS jumlah FROM ruang r
                    LEFT JOIN reservasi rv ON rv.id_ruang = r.id_ruang AND rv.status = 'Disetujui'
                         AND rv.tanggal >= %s AND rv.tanggal < %s
                    GROUP BY r.id_ruang, r.nama_ruang ORDER BY jumlah DESC, r.nama_ruang""", (awal, akhir))
    maks = max([b["jumlah"] for b in bars] + [1])
    for b in bars:
        b["persen"] = round(b["jumlah"] / maks * 100)
    if lalu:
        selisih = round((total - lalu) / lalu * 100)
        perubahan = f"{selisih:+d}% vs bulan lalu"
    else:
        perubahan = "Belum ada data bulan lalu"
    lap = {"total": total, "perubahan": perubahan, "diproses": diproses,
           "persetujuan": round(setuju / diproses * 100) if diproses else 0,
           "okupansi": min(round(setuju / kapasitas_slot * 100), 100),
           "bulan": f"{BULAN_PANJANG[awal.month - 1]} {awal.year}"}
    return render_template("admin-laporan.html", lap=lap, bars=bars)


if __name__ == "__main__":
    app.run(debug=True)
