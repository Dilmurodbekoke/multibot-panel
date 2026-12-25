#!/bin/bash
# Multi-Bot uchun VPS o'rnatuvchi: istalgan provayderdagi Ubuntu 22.04 / 24.04 (yoki Debian 12), root bilan.
# Ishlatish:  curl -fsSL https://dilmurodbekoke.github.io/multibot-panel/vps.sh | bash
# Hech qanday parol, token yoki maxfiy narsa so'ramaydi va saqlamaydi.
set -e
if [ "$(id -u)" != "0" ]; then
  echo "❌ Bu buyruq root huquqi bilan ishlashi kerak. Shunday yozing:"
  echo "   curl -fsSL https://dilmurodbekoke.github.io/multibot-panel/vps.sh | sudo bash"
  exit 1
fi
if ! command -v apt-get >/dev/null; then echo "❌ Bu server Ubuntu/Debian emas. Serverni Ubuntu 24.04 bilan qayta o'rnating (provayder panelida «Reinstall / OS»)."; exit 1; fi
PYV=$(python3 -c 'import sys; print(sys.version_info[0]*100+sys.version_info[1])' 2>/dev/null || echo 0)
if [ "$PYV" -lt 309 ]; then echo "❌ Python juda eski (kamida 3.9 kerak). Serverni Ubuntu 24.04 yoki 22.04 bilan qayta o'rnating."; exit 1; fi
echo "⏳ 1/5 Tizim yangilanmoqda..."
timedatectl set-timezone Asia/Tashkent >/dev/null 2>&1 || true   # log vaqtlari O'zbekiston vaqtida
# Kichik serverlarda (1 GB RAM) o'rnatish xotira yetmay to'xtab qolmasin: 1 GB zaxira xotira (swap)
if [ "$(swapon --show | wc -l)" = "0" ] && [ "$(awk '/MemTotal/ {print $2}' /proc/meminfo)" -lt 1600000 ]; then
  (fallocate -l 1G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=1024) >/dev/null 2>&1 && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile && echo "/swapfile none swap sw 0 0" >> /etc/fstab || true
fi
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
IP=$(curl -fsS4 --max-time 10 https://api.ipify.org || curl -fsS4 --max-time 10 https://ifconfig.me || hostname -I | tr ' ' '\n' | grep -v ':' | head -1)
case "$IP" in
  *.*.*.*) ;;
  *) echo "❌ Serverning IPv4 manzili topilmadi. Provayderdan IPv4 manzilli (oddiy) VPS oling."; exit 1 ;;
esac
DOMAIN="${IP//./-}.sslip.io"
echo "https://$DOMAIN" > /root/multibot/panel_api.txt
cat > /etc/caddy/Caddyfile <<EOF
$DOMAIN {
    reverse_proxy 127.0.0.1:8080
}
EOF
systemctl enable caddy >/dev/null 2>&1 || true
systemctl restart caddy
# SSH porti har xil serverda har xil bo'lishi mumkin (22, 2222...): hammasini ochiq qoldiramiz, aks holda serverga kira olmay qolasiz
ufw allow OpenSSH >/dev/null
for P in $(ss -tlnpH 2>/dev/null | grep -E 'sshd' | awk '{print $4}' | sed 's/.*://' | sort -u); do ufw allow "$P/tcp" >/dev/null; done
ufw allow 80 >/dev/null; ufw allow 443 >/dev/null; ufw --force enable >/dev/null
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
echo "ℹ️  Agar provayder panelida «Firewall / Security group» bo'lsa, u yerda ham 80 va 443 portlarni oching."
if [ -f /root/multibot/multi_bot_pro.py ]; then
  systemctl restart multibot
  echo "🤖 Bot ishga tushirildi. Tekshirilmoqda..."
  for i in $(seq 1 20); do sleep 3; curl -fsS --max-time 5 "https://$DOMAIN/ping" >/dev/null 2>&1 && break; done
  if curl -fsS --max-time 5 "https://$DOMAIN/ping" >/dev/null 2>&1; then
    echo "✅ Web panel ishlayapti: https://$DOMAIN"
  else
    echo "⚠️  https://$DOMAIN hali javob bermadi. 1-2 daqiqa kuting. Bo'lmasa: provayder panelida 80 va 443 portlarni oching,"
    echo "   keyin: systemctl restart caddy multibot   (log: journalctl -u multibot -n 50 --no-pager)"
  fi
  echo "📱 BotFather → /mybots → botingiz → Bot Settings → Configure Mini App → Edit Mini App URL:  https://$DOMAIN/"
else
  echo "📂 Endi multi_bot_pro.py faylini (va bo'lsa tiklash.zip yoki multibot.db ni) /root/multibot/ papkasiga yuklang,"
  echo "   keyin shu buyruqni yozing:  systemctl restart multibot"
fi
