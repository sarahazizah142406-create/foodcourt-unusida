#!/usr/bin/env bash
# Setup otomatis FoodCourt + MariaDB lokal di VPS Ubuntu 22.04 / 24.04 (tanpa Aiven).
# Cara pakai (sebagai root, di VPS baru):
#   apt update && apt install -y git
#   git clone https://github.com/sarahazizah142406-create/foodcourt-unusida.git /opt/foodcourt
#   bash /opt/foodcourt/deploy/setup-vps-local.sh fc-unusida.duckdns.org
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Jalankan sebagai root (ketik: sudo -i)"; exit 1; }
APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$APP_DIR"
export DEBIAN_FRONTEND=noninteractive

DOMAIN="${1:-}"
if [ -z "$DOMAIN" ]; then
  read -r -p "Domain / subdomain untuk HTTPS [fc-unusida.duckdns.org]: " DOMAIN
  DOMAIN="${DOMAIN:-fc-unusida.duckdns.org}"
fi

echo "== FoodCourt: setup VPS + MariaDB lokal ($DOMAIN) =="

echo "== 1/7 Swap dan paket dasar =="
if ! swapon --show | grep -q .; then
  fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
apt-get update -y
apt-get install -y curl git ca-certificates gnupg openssl debian-keyring debian-archive-keyring apt-transport-https mariadb-server

echo "== 2/7 MariaDB lokal hemat RAM (1 GB VPS) =="
mkdir -p /etc/mysql/mariadb.conf.d
cat > /etc/mysql/mariadb.conf.d/99-foodcourt.cnf <<'CNFEOF'
[mysqld]
max_allowed_packet = 64M
innodb_buffer_pool_size = 64M
performance_schema = OFF
CNFEOF
systemctl enable mariadb >/dev/null 2>&1 || true
systemctl restart mariadb

if [ -f .env ]; then
  echo "File .env sudah ada, memastikan database defaultdb tersedia tanpa mengubah kredensial yang ada."
  mariadb -e "CREATE DATABASE IF NOT EXISTS defaultdb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
else
  DB_PASS="$(openssl rand -hex 16)"
  mariadb <<SQLEOF
CREATE DATABASE IF NOT EXISTS defaultdb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'foodcourt'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
CREATE USER IF NOT EXISTS 'foodcourt'@'localhost' IDENTIFIED BY '$DB_PASS';
ALTER USER 'foodcourt'@'127.0.0.1' IDENTIFIED BY '$DB_PASS';
ALTER USER 'foodcourt'@'localhost' IDENTIFIED BY '$DB_PASS';
GRANT ALL PRIVILEGES ON defaultdb.* TO 'foodcourt'@'127.0.0.1';
GRANT ALL PRIVILEGES ON defaultdb.* TO 'foodcourt'@'localhost';
FLUSH PRIVILEGES;
SQLEOF
fi

TABLE_COUNT="$(mariadb -Nse "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='defaultdb';")"
if [ "${TABLE_COUNT:-0}" -eq 0 ] && [ -f sql/defaultdb.sql ]; then
  echo "Mengimpor data awal dari sql/defaultdb.sql..."
  mariadb defaultdb < sql/defaultdb.sql
  echo "Data awal berhasil diimpor."
fi

echo "== 3/7 Node.js 20 dan pm2 =="
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 20 ]; then
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
fi
npm install -g pm2

echo "== 4/7 Menulis .env =="
if [ -f .env ]; then
  echo "File .env sudah ada, dipakai apa adanya."
else
  JWT="$(openssl rand -hex 32)"
  cat > .env <<ENVEOF
PORT=3000
NODE_ENV=production
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=foodcourt
DB_PASSWORD="$DB_PASS"
DB_NAME=defaultdb
DB_SSL=false
JWT_SECRET=$JWT
CORS_ORIGIN=
MUTASIKU_MOCK=true
MUTASIKU_API_KEY=""
MUTASIKU_WALLET_ACCOUNT_ID=""
MUTASIKU_WEBHOOK_SECRET=""
MUTASIKU_REDIRECT_URL=https://$DOMAIN/
ENVEOF
  chmod 600 .env
fi

echo "== 5/7 Pasang dependensi dan jalankan aplikasi =="
npm install --omit=dev
pm2 delete foodcourt >/dev/null 2>&1 || true
pm2 start src/server.js --name foodcourt
pm2 save
pm2 startup systemd -u root --hp /root >/dev/null 2>&1 || true

echo "== 6/7 HTTPS otomatis dengan Caddy =="
if ! command -v caddy >/dev/null; then
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list >/dev/null
  apt-get update -y
  apt-get install -y caddy
fi
systemctl stop nginx apache2 2>/dev/null || true
cat > /etc/caddy/Caddyfile <<CADDYEOF
$DOMAIN {
	reverse_proxy localhost:3000
}
CADDYEOF
systemctl enable caddy >/dev/null 2>&1 || true
systemctl restart caddy

echo "== 7/7 Cek kesehatan server =="
echo "Menunggu server siap..."
for i in $(seq 1 30); do
  if curl -fsS http://localhost:3000/api/health >/dev/null 2>&1; then OK=1; break; fi
  sleep 2
done
echo
if [ "${OK:-0}" = "1" ]; then
  echo "SELESAI. Server dan MariaDB lokal hidup! Buka:"
  echo "  Health    : https://$DOMAIN/api/health"
  echo "  Pelanggan : https://$DOMAIN/customer/"
  echo "  Kantin    : https://$DOMAIN/kantin/"
  echo "  Dev/Admin : https://$DOMAIN/dev/"
else
  echo "Server belum merespons. Lihat log dengan: pm2 logs foodcourt --lines 50"
  exit 1
fi
