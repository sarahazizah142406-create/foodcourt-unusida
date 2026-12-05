import { Router } from "express";
import rateLimit from "express-rate-limit";
import { authKasir, izinKasir } from "../middleware/authKasir.js";
import { parseImages } from "../middleware/upload.js";
import { wrap } from "../utils.js";
import {
  login, getMe, setKantinStatus, updateRekening, getDashboard, getOrdersMasuk, getOrderItems,
  updateStatusOrder, konfirmasiBayar, batalkanOrder, hapusOrder, bersihkanOrder, panggilPelanggan, listMenus, tambahMenu, updateMenu,
  updateStatusMenu, deleteMenu, getLaporan, registerPushToken, unregisterPushToken
} from "../controllers/kasirController.js";

const router = Router();

const loginLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 20,
  standardHeaders: true,
  legacyHeaders: false,
  message: { message: "Terlalu banyak percobaan login, coba lagi 15 menit lagi" }
});

router.post("/login", loginLimiter, wrap(login));

router.use(authKasir);
router.get("/me", wrap(getMe));
router.patch("/rekening", izinKasir("rekening"), wrap(updateRekening));
router.patch("/status", izinKasir("status_kantin"), wrap(setKantinStatus));
router.get("/dashboard", izinKasir("pesanan"), wrap(getDashboard));
router.get("/orders", izinKasir("pesanan"), wrap(getOrdersMasuk));
router.post("/orders/bersihkan", izinKasir("pesanan"), wrap(bersihkanOrder));
router.get("/orders/:orderTenantId/items", izinKasir("pesanan"), wrap(getOrderItems));
router.post("/orders/:orderTenantId/batal", izinKasir("pesanan"), wrap(batalkanOrder));
router.delete("/orders/:orderTenantId", izinKasir("pesanan"), wrap(hapusOrder));
router.patch("/orders/:orderTenantId/status", izinKasir("pesanan"), wrap(updateStatusOrder));
router.post("/orders/:orderTenantId/panggil", izinKasir("pesanan"), wrap(panggilPelanggan));
router.patch("/orders/:orderTenantId/bayar", izinKasir("pesanan"), wrap(konfirmasiBayar));
router.get("/menus", izinKasir("menu"), wrap(listMenus));
router.post("/menus", izinKasir("menu"), parseImages(["foto"]), wrap(tambahMenu));
router.put("/menus/:menuId", izinKasir("menu"), parseImages(["foto"]), wrap(updateMenu));
router.patch("/menus/:menuId/status", izinKasir("menu"), wrap(updateStatusMenu));
router.delete("/menus/:menuId", izinKasir("menu"), wrap(deleteMenu));
router.get("/laporan", izinKasir("laporan"), wrap(getLaporan));
router.post("/push-token", wrap(registerPushToken));
router.delete("/push-token", wrap(unregisterPushToken));

export default router;
