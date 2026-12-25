#!/bin/bash
# Multi-Bot uchun VPS o'rnatuvchi (Ubuntu 22.04 / 24.04, root bilan).
# Ishlatish:  curl -fsSL https://dilmurodbekoke.github.io/multibot-panel/vps.sh | bash
# Hech qanday parol, token yoki maxfiy narsa so'ramaydi va saqlamaydi.
set -e
if [ "$(id -u)" != "0" ]; then echo "❌ root bilan kiring (ssh root@IP)"; exit 1; fi
echo "⏳ 1/5 Tizim yangilanmoqda..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -y >/dev/null
apt-get install -y python3-venv python3-pip curl ufw debian-keyring debian-archive-keyring apt-transport-https gnupg >/dev/null
echo "⏳ 2/5 Caddy (tekin https) o'rnatilmoqda..."
if ! apt-get install -y caddy >/dev/null 2>&1; then
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -y >/dev/null && apt-get install -y caddy >/dev/null
fi
echo "⏳ 3/5 Python kutubxonalari o'rnatilmoqda..."
mkdir -p /root/multibot && cd /root/multibot
[ -d venv ] || python3 -m venv venv
venv/bin/pip install -q -U pip
venv/bin/pip install -q -U python-telegram-bot httpx pillow
echo "⏳ 4/5 Web panel manzili sozlanmoqda..."
IP=$(curl -fsS4 --max-time 10 https://api.ipify.org || hostname -I | awk '{print $1}')
DOMAIN="${IP//./-}.sslip.io"
echo "https://$DOMAIN" > /root/multibot/panel_api.txt
cat > /etc/caddy/Caddyfile <<EOF
$DOMAIN {
    reverse_proxy 127.0.0.1:8080
}
EOF
systemctl enable caddy >/dev/null 2>&1 || true
systemctl restart caddy
ufw allow OpenSSH >/dev/null; ufw allow 80 >/dev/null; ufw allow 443 >/dev/null; ufw --force enable >/dev/null
echo "⏳ 5/5 Bot xizmati yaratilmoqda..."
cat > /etc/systemd/system/multibot.service <<'EOF'
[Unit]
Description=Multi-Bot
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=/root/multibot
ExecStart=/root/multibot/venv/bin/python multi_bot_pro.py
Restart=always
RestartSec=5
Environment=PYTHONUNBUFFERED=1

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable multibot >/dev/null 2>&1
echo
echo "✅ Server tayyor!"
echo "🌐 Web panel API manzili: https://$DOMAIN"
if [ -f /root/multibot/multi_bot_pro.py ]; then
  systemctl restart multibot
  echo "🤖 Bot ishga tushirildi. Holati: systemctl status multibot --no-pager"
else
  echo "📂 Endi multi_bot_pro.py faylini (va bo'lsa tiklash.zip ni) /root/multibot/ papkasiga yuklang,"
  echo "   keyin shu buyruqni yozing:  systemctl restart multibot"
fi
