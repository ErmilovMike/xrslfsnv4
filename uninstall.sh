#!/usr/bin/env bash
# =============================================================================
#  xrslfsnv4 — удаление узла
#
#  Останавливает и удаляет ядро, конфиги, CLI-утилиты и cron-задачи acme.sh.
#  nginx, сайт и сам сертификат в /var/www/html не трогает.
#
#  Запуск (нужно подтвердить):
#    bash -c "$(curl -4 -fsSL https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main/uninstall.sh)" -- --yes
# =============================================================================
set -Eeuo pipefail

if [ "${1:-}" != "--yes" ]; then
  echo "Это удалит Xray, его конфиг и CLI-утилиты на этом сервере."
  echo "Если уверен — запусти с флагом --yes"
  exit 1
fi

[ "$(id -u)" -eq 0 ] || { echo "Нужен root." >&2; exit 1; }

DOMAIN=""
if [ -f /usr/local/etc/xray/.keys ]; then
  DOMAIN=$(awk -F': ' '/^domain/ {print $2}' /usr/local/etc/xray/.keys)
fi

systemctl disable --now xray 2>/dev/null || true
bash -c "$(curl -4 -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ remove 2>/dev/null || true

rm -rf /usr/local/etc/xray
rm -f /usr/local/bin/userlist /usr/local/bin/mainuser /usr/local/bin/newuser \
      /usr/local/bin/rmuser /usr/local/bin/sharelink /usr/local/bin/xrstatus

if [ -n "$DOMAIN" ] && [ -x "$HOME/.acme.sh/acme.sh" ]; then
  "$HOME/.acme.sh/acme.sh" --remove -d "$DOMAIN" --ecc 2>/dev/null || true
fi

echo "Узел удалён. nginx, сайт и сертификат оставлены как есть."
