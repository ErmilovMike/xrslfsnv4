#!/usr/bin/env bash
# =============================================================================
#  xrslfsnv4 — обновление конфига на уже работающем узле
#
#  Пересобирает /usr/local/etc/xray/config.json (sniffing, UseIPv4, опционально
#  блокировка QUIC), сохраняет всех клиентов, проверяет конфиг ядром и
#  перезапускает сервис. Сертификаты, nginx и ядро не трогает.
#
#  Запуск:
#    bash -c "$(curl -4 -fsSL https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main/apply.sh)"
#    BLOCK_QUIC=1 bash -c "$(curl -4 -fsSL .../apply.sh)"
# =============================================================================
set -Eeuo pipefail

RAW_BASE="${RAW_BASE:-https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main}"

[ "$(id -u)" -eq 0 ] || { echo "Нужен root." >&2; exit 1; }
[ -f /usr/local/etc/xray/config.json ] || { echo "Узел не найден: нет /usr/local/etc/xray/config.json" >&2; exit 1; }

CONFIG_ONLY=1 bash -c "$(curl -4 -fsSL "$RAW_BASE/setup")"
