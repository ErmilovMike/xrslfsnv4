# Как это устроено

Коротко — чтобы через полгода не разбираться заново.

## Поток соединения

```
клиент ──TLS:443──> Xray ──VLESS+Vision──> freedom (UseIPv4) ──> сайт
                      │
                      └─ не наш клиент? ──fallback──> nginx 127.0.0.1:8080 ──> /var/www/html
```

- На `:443` слушает Xray с настоящим TLS-сертификатом домена.
- Если пришёл обычный HTTPS-запрос (браузер, сканер, проверка сайта), он
  уходит в fallback на nginx и получает заглушку. Снаружи это выглядит как
  обычный веб-сервер.
- Если пришёл клиент с правильным UUID и `flow=xtls-rprx-vision`, трафик
  уходит в outbound `freedom`.

## Почему IPv4

`freedom` с `domainStrategy: UseIPv4` резолвит домены через встроенный DNS
Xray и подключается только по A-записям. Это лечит случай, когда:

- провайдер/ТСПУ закрывает IPv6-маршрут к нужному сервису;
- TLS-хендшейк по IPv6 зависает (соединение есть, ответа нет);
- системный резолвер предпочитает AAAA и всё встаёт.

`dns.queryStrategy: UseIPv4` нужен, чтобы и внутренние резолвы Xray (для
`IPIfNonMatch` и правил по IP) не возвращали IPv6.

## Почему sniffing

Клиент часто резолвит домен у себя и присылает в туннель уже IP. Без
`sniffing` Xray видит только IP: правила по доменам (реклама, `BLOCK_QUIC`)
не срабатывают, а `freedom` вынужден работать с IP как есть. `sniffing`
вытаскивает домен из TLS SNI / HTTP Host / QUIC и подменяет адрес назначения.

## Где что менять

| Задача | Место |
|---|---|
| Добавить правило маршрутизации | `render_config()` в `setup`, блок `routing.rules` |
| Второй outbound (WARP, зарубежный узел) | массив `outbounds` + правило в `routing` |
| Сменить congestion control | `enable_bbr()` |
| Поменять страницу-заглушку | `/var/www/html/index.html` |
| Логика ссылок для клиентов | хелперы `mainuser`/`sharelink` в `install_cli()` |
| Продление сертификата | `issue_cert()` |
| Новая CLI-команда | `install_cli()`, затем добавить в `~/help` и README |

## Как добавить второй outbound (пример: WARP для Google)

1. Поднять `warp-go`/`wireguard` и получить локальный SOCKS/интерфейс.
2. Добавить в `outbounds`:
   ```json
   { "protocol": "freedom", "tag": "warp", "streamSettings": { "sockopt": { "interface": "wg0" } } }
   ```
3. В `routing.rules` перед остальными:
   ```json
   { "type": "field", "domain": ["geosite:google","geosite:youtube"], "outboundTag": "warp" }
   ```
4. Проверить: `xray -test`, затем `xrstatus` и тест выхода.

## Грабли, на которые уже наступали

- **Редирект 80→443 ломает ACME**, если челлендж не выделен в отдельную
  `location`. Let's Encrypt ходит по http и должен получать файл напрямую.
- **`chmod +r` на ключ** делает его читаемым всем. Нужно `640 root:xray`.
- **Пересоздание `.keys`** при каждом запуске убивает всех клиентов.
- **`tmp.json` в текущем каталоге** ломается, если запускать из другого места.
- **`xray -test` требует расширение `.json`** — иначе «Failed to get format».
- **`freedom.domainStrategy` устарел** — используется
  `streamSettings.sockopt.domainStrategy`.
