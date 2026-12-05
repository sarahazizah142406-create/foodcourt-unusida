import jwt from "jsonwebtoken";
import { pool } from "../config/db.js";

export const IZIN_KASIR_VALID = ["pesanan", "menu", "laporan", "status_kantin", "rekening"];

export function parseIzinKasir(str) {
  if (str === null || str === undefined) return [...IZIN_KASIR_VALID];
  const list = String(str).split(",").map((x) => x.trim()).filter(Boolean);
  return [...new Set(list.filter((x) => IZIN_KASIR_VALID.includes(x)))];
}

// Cek token JWT kasir, lalu tempelkan tenantId & izin ke req supaya semua query
// otomatis ter-scope ke kantin yang sedang login.
export async function authKasir(req, res, next) {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return res.status(401).json({ message: "Token tidak ditemukan, silakan login" });
  }
  try {
    const decoded = jwt.verify(authHeader.split(" ")[1], process.env.JWT_SECRET);
    if (decoded.role !== "kasir" || !decoded.tenantId) {
      return res.status(403).json({ message: "Akses khusus akun kasir kantin" });
    }
    const [rows] = await pool.query("SELECT izin FROM users WHERE id = ? AND role = 'kasir'", [decoded.userId]);
    if (!rows[0]) return res.status(401).json({ message: "Sesi habis, silakan login lagi" });
    req.tenantId = decoded.tenantId;
    req.userId = decoded.userId;
    req.izin = new Set(parseIzinKasir(rows[0].izin));
    next();
  } catch {
    return res.status(401).json({ message: "Sesi habis, silakan login lagi" });
  }
}

export const izinKasir = (nama) => (req, res, next) =>
  req.izin?.has(nama)
    ? next()
    : res.status(403).json({ message: "Hak akses fitur ini dinonaktifkan oleh Super Admin" });
