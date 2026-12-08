#!/bin/sh
# Pasang / perbarui server pola Saku di victus, buka lewat Tailscale Funnel,
# lalu tulis URL + kunci ke Saku/App/ServerSecrets.swift (tidak di-commit).
# Pakai: ./scripts/deploy-server.sh [host-ssh]   (bawaan: victus)
set -eu
cd "$(dirname "$0")/.."
HOST="${1:-victus}"
PORT=8787

echo "▶ Tes server"
(cd server/patterns && python3 -m unittest -q test_server)

echo "▶ Salin ke $HOST"
ssh "$HOST" 'mkdir -p ~/saku-patterns ~/.config/saku-patterns ~/.config/systemd/user'
scp -q server/patterns/server.py "$HOST":saku-patterns/server.py
scp -q server/patterns/saku-patterns.service "$HOST":.config/systemd/user/saku-patterns.service

echo "▶ Kunci API & layanan"
ssh "$HOST" 'set -e
  ENV=~/.config/saku-patterns/env
  if [ ! -f "$ENV" ]; then
    umask 077
    printf "SAKU_API_KEY=%s\nSAKU_PORT='"$PORT"'\nSAKU_MIN_DEVICES=2\nSAKU_DB=%s/saku-patterns/patterns.db\n" \
      "$(python3 -c "import secrets;print(secrets.token_urlsafe(32))")" "$HOME" > "$ENV"
  fi
  systemctl --user daemon-reload
  systemctl --user enable --now saku-patterns.service
  systemctl --user restart saku-patterns.service
  loginctl show-user "$USER" -p Linger | grep -q yes || echo "! Agar tetap jalan setelah logout: sudo loginctl enable-linger $USER"
  sleep 1; curl -fsS http://127.0.0.1:'"$PORT"'/health && echo'

# victus sudah memakai Funnel 443/8443 dan 10000 (/, /pf, /jlpt) untuk layanan lain —
# Saku hanya MENAMBAH path /saku di port 10000, tidak mengubah yang lain.
FUNNEL_PORT=10000
FUNNEL_PATH=/saku
echo "▶ Tailscale Funnel ($FUNNEL_PORT$FUNNEL_PATH)"
if ! ssh "$HOST" "tailscale funnel --bg --https=$FUNNEL_PORT --set-path=$FUNNEL_PATH http://127.0.0.1:$PORT" ; then
  echo "! Funnel belum bisa dinyalakan. Di $HOST jalankan:"
  echo "  sudo tailscale funnel --bg --https=$FUNNEL_PORT --set-path=$FUNNEL_PATH http://127.0.0.1:$PORT"
fi
DNS=$(ssh "$HOST" "tailscale status --json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')
KEY=$(ssh "$HOST" 'sed -n "s/^SAKU_API_KEY=//p" ~/.config/saku-patterns/env')

umask 077
cat > Saku/App/ServerSecrets.swift <<SWIFT
// Dibuat oleh scripts/deploy-server.sh — JANGAN di-commit (.gitignore).
enum ServerSecrets {
    static let baseURL = "https://$DNS:$FUNNEL_PORT$FUNNEL_PATH"
    static let apiKey = "$KEY"
}
SWIFT
echo "✓ Server: https://$DNS:$FUNNEL_PORT$FUNNEL_PATH  (kunci ditulis ke Saku/App/ServerSecrets.swift)"
echo "  Cek dari luar: curl https://$DNS:$FUNNEL_PORT$FUNNEL_PATH/health"
