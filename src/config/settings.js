import { pool } from "./db.js";

export const IZIN_CUSTOMER_VALID = ["akses_kantin", "pesan_makan", "bayar_qris", "bayar_cash"];

export function parseIzinCustomer(str) {
  if (str === null || str === undefined) return [...IZIN_CUSTOMER_VALID];
  let list = String(str).split(",").map((x) => x.trim()).filter(Boolean);
  list = [...new Set(list.filter((x) => IZIN_CUSTOMER_VALID.includes(x)))];
  if (list.includes("pesan_makan") && !list.includes("akses_kantin")) {
    list.unshift("akses_kantin");
  }
  return list;
}

export async function getCustomerIzin() {
  try {
    const [rows] = await pool.query("SELECT v FROM app_settings WHERE k = 'customer_izin' LIMIT 1");
    return parseIzinCustomer(rows[0] ? rows[0].v : null);
  } catch {
    return [...IZIN_CUSTOMER_VALID];
  }
}

export async function setCustomerIzin(list) {
  const parsed = parseIzinCustomer(Array.isArray(list) ? list.map(String).join(",") : "");
  await pool.query(
    "INSERT INTO app_settings (k, v) VALUES ('customer_izin', ?) ON DUPLICATE KEY UPDATE v = VALUES(v)",
    [parsed.join(",")]
  );
  return parsed;
}
