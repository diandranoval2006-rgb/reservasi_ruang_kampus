"""Mengisi password akun contoh di database (password: password123).
Jalankan SEKALI setelah menjalankan 01 dan 04 di Neon:  python set_password_contoh.py
"""
import os
import psycopg2
from dotenv import load_dotenv
from werkzeug.security import generate_password_hash

load_dotenv()
url = os.environ["DATABASE_URL"]
hash_baru = generate_password_hash("password123")
with psycopg2.connect(url) as conn, conn.cursor() as cur:
    cur.execute("UPDATE pengguna SET password_hash = %s WHERE password_hash = 'GANTI_DENGAN_HASH_BCRYPT'", (hash_baru,))
    print(f"{cur.rowcount} akun diperbarui. Login dengan password: password123")
