# xrslfsnv4 — self-SNI узел на своём сервере

Установщик личного транспортного узла с маскировкой под обычный сайт.
Форк [ServerTechnologies/xray-with-selfsni](https://github.com/ServerTechnologies/xray-with-selfsni),
доведённый до состояния «поставил и забыл»: с фиксом IPv4-маршрута, проверкой
конфига, откатами и без потери клиентов при повторном запуске.

**Схема:** nginx-заглушка на домене → сертификат Let's Encrypt → Xray
(VLESS + XTLS-Vision + TLS 1.3) на `:443`, fallback на заглушку.
При заходе браузером по `https://<домен>` открывается обычная страница,
при подключении клиента — тот же порт отдаёт прокси-соединение.

> Имя репозитория намеренно нейтральное. В коде нет домена, IP и UUID —
> только шаблон; всё личное задаётся на сервере.

---

## Чем отличается от апстрима

| | апстрим | xrslfsnv4 |
|---|---|---|
| IPv6-маршрут до YouTube | наследуется системный, часто висит | **выход только по IPv4** (`sockopt.domainStrategy: UseIPv4` + `dns.queryStrategy: UseIPv4`) |
| Определение домена | клиент присылает IP, домен теряется | **`sniffing`** (`http`, `tls`, `quic`) — домен восстанавливается из SNI |
| Проверка конфига | нет | `xray -test` + **автооткат** к бэкапу при ошибке |
| Повторный запуск | генерирует новый UUID и **убивает клиентов** | сохраняет UUID и **переносит всех клиентов** |
| Права на приватный ключ | `644 root:root` (читает весь мир) | `640 root:xray` |
| Продление сертификата | отдельный cron на 1-е число | `acme.sh --reloadcmd` — файлы и рестарт сразу после продления |
| ACME-челлендж | ломается редиректом 80→443 | отдельная `location /.well-known/acme-challenge/` без редиректа |
| DNS домена | не проверяется | сверка A-записи с IP сервера до выпуска сертификата |
| Ссылки для клиентов | без `sni`, с мусорным `spx` | чистые, с явным `sni` |
| QUIC | нет | опция `BLOCK_QUIC=1` (YouTube по TCP, если приложение капризничает) |

Подробности — в [CHANGELOG.md](CHANGELOG.md) и [docs/DESIGN.md](docs/DESIGN.md).

---

## Требования

- Ubuntu 22.04 / 24.04 / 26.04 (Debian тоже должен работать), root
- 1 CPU, 1 ГБ RAM, 10 ГБ диска
- домен, A-запись которого указывает на IP сервера
- открытые порты 80 и 443

---

## Установка

```sh
export domain=example.com
bash -c "$(curl -4 -fsSL https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main/setup)"
```

В конце скрипт напечатает ссылку `vless://…` и QR-код.

Если DNS ещё не разошёлся и скрипт ругается на несовпадение A-записи:

```sh
FORCE=1 bash -c "$(curl -4 -fsSL .../setup)"
```

### Опции

| Переменная | Значение |
|---|---|
| `domain` | домен (обязателен при первой установке) |
| `BLOCK_QUIC=1` | заблокировать QUIC (UDP/443) для YouTube — приложения пойдут по TCP |
| `SKIP_BBR=1` | не включать BBR |
| `FORCE=1` | игнорировать несовпадение DNS и перевыпустить сертификат |
| `XRAY_VERSION=26.11.9` | поставить конкретную версию ядра |
| `ACME_EMAIL=you@example.com` | почта для Let's Encrypt |

---

## Обновление уже работающего узла

Пересобрать конфиг (sniffing, UseIPv4, опционально QUIC) без переустановки
ядра, nginx и сертификатов. Клиенты сохраняются.

```sh
bash -c "$(curl -4 -fsSL https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main/apply.sh)"
```

Включить блокировку QUIC:

```sh
BLOCK_QUIC=1 bash -c "$(curl -4 -fsSL .../apply.sh)"
```

То же самое вручную, если сервер без интернета к raw.githubusercontent:

```sh
scp setup root@<ip>:/root/setup
ssh root@<ip> 'CONFIG_ONLY=1 bash /root/setup'
```

> **Если SSH идёт через этот же узел**, при перезапуске ядра соединение
> оборвётся. Это ожидаемо: скрипт пишет вывод в
> `/root/xrslfsnv4-install.log` и доводит работу до конца сам. После
> переподключения проверь `xrstatus` и `tail -20 /root/xrslfsnv4-install.log`.

---

## Команды на сервере

| Команда | Что делает |
|---|---|
| `mainuser` | ссылка и QR основного клиента |
| `newuser` | создать клиента |
| `rmuser` | удалить клиента |
| `sharelink` | ссылка для выбранного клиента |
| `userlist` | список клиентов |
| `xrstatus` | состояние узла: ядро, сервис, сертификат, IPv4-стратегия, тест выхода |

Шпаргалка по командам лежит в `~/help`.

```sh
systemctl restart xray
xray -test -c /usr/local/etc/xray/config.json
journalctl -u xray -f
```

---

## Файлы

```
/usr/local/etc/xray/config.json          конфиг ядра
/usr/local/etc/xray/.keys                uuid + domain
/usr/local/etc/xray/xray_cert/           сертификат и ключ
/root/.acme.sh/                          acme.sh, автопродление
/etc/nginx/sites-available/default       редирект 80→443 + заглушка на 127.0.0.1:8080
/var/www/html/                           сайт-заглушка
/root/xrslfsnv4-install.log              лог последней установки
```

Бэкапы конфига создаются рядом: `config.json.bak.<дата>`.

---

## Диагностика

**Не работает только YouTube (или конкретный сайт), остальное открывается.**
Классика: провайдер закрыл IPv6-маршрут, а система резолвит домен в IPv6.
Проверка на сервере:

```sh
curl -6 -s -o /dev/null -w '%{http_code} %{time_total}\n' --max-time 10 https://www.youtube.com/  # таймаут?
curl -4 -s -o /dev/null -w '%{http_code} %{time_total}\n' --max-time 10 https://www.youtube.com/  # 200?
xrstatus                                                                                          # out IPv4: UseIPv4
```

Если `-6` висит, а `-4` отвечает — это ровно тот случай, который лечит эта сборка.

**Сертификат не продлевается.**

```sh
~/.acme.sh/acme.sh --cron --home ~/.acme.sh --force
curl -I http://<домен>/.well-known/acme-challenge/test
```

**Ядро не стартует после правок.**

```sh
xray -test -c /usr/local/etc/xray/config.json
ls -l /usr/local/etc/xray/config.json.bak.*
```

Откатиться: скопировать нужный бэкап на место `config.json` и перезапустить.

---

## Удаление

```sh
bash -c "$(curl -4 -fsSL https://raw.githubusercontent.com/ErmilovMike/xrslfsnv4/main/uninstall.sh)" -- --yes
```

nginx, сайт и сертификат остаются.

---

## Безопасность

- Никогда не коммить в репозиторий домен, IP, UUID или содержимое `.keys`
  и `xray_cert/` — всё это живёт только на сервере.
- Приватный ключ на сервере: `640 root:xray`.
- Логи доступа ядра идут в journald (по умолчанию ограничен по размеру).
  Если нужно выключить: `"log": {"loglevel": "warning", "access": "none"}`.

## Что дальше

Идеи для модернизации и точки расширения описаны в
[docs/DESIGN.md](docs/DESIGN.md): второй outbound (WARP/зарубежный узел) для
Google, подключение панели, автодеплой конфига из git.

## Лицензия

MIT, см. [LICENSE](LICENSE). Оригинальный скрипт —
ServerTechnologies/xray-with-selfsni (без явной лицензии), все изменения
поверх него — здесь.
