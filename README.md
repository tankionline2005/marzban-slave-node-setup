# marzban-node-setup

Bash-скрипт для автоматической настройки Marzban slave-ноды с self-signed SSL (без домена).

## Что делает скрипт

1. Обновляет пакеты, устанавливает зависимости (`curl`, `socat`, `git`, `openssl`)
2. Устанавливает Docker (если не установлен)
3. Клонирует репозиторий [Marzban-node](https://github.com/Gozargah/Marzban-node)
4. Генерирует self-signed SSL-сертификат на 10 лет (RSA 4096) с IP сервера в SAN
5. Конфигурирует `docker-compose.yml` (REST protocol, порты 62050 / 62051)
6. Просит вставить Client Certificate с Master-панели
7. Открывает нужные порты через `ufw` (если активен)
8. Запускает ноду через Docker Compose
9. Выводит всю информацию для добавления ноды в Master-панель

## Использование


Скачать и запустить одной командой:
```bash
bash <(curl -sL https://raw.githubusercontent.com/tankionline2005/marzban-slave-node-setup/main/marzban-node-setup.sh)
```
# Или скачать и запустить вручную:
```bash
curl -O https://raw.githubusercontent.com/tankionline2005/marzban-slave-node-setup/main/marzban-node-setup.sh
bash marzban-node-setup.sh
```

> Скрипт нужно запускать от root (`sudo bash marzban-node-setup.sh`)

## После запуска скрипта

Когда скрипт завершится, он выведет SSL-сертификат ноды и её IP.

В **Master Marzban панели**:
1. Node Settings → **Add New Marzban Node**
2. Заполни поля:
   - **Name** — любое имя
   - **Address** — IP этой VPS
   - **Port** — `62050`
   - **API Port** — `62051`
3. В поле **Certificate** вставь содержимое `/var/lib/marzban-node/ssl_cert.pem`
4. Нажми **Add Node**

## Требования

- Ubuntu 20.04 / 22.04 / 24.04 (или Debian 11+)
- Root-доступ
- Открытые порты `62050` и `62051` в файерволе VPS-провайдера

## Файлы после установки

| Путь | Описание |
|---|---|
| `/root/Marzban-node/` | Репозиторий с docker-compose.yml |
| `/var/lib/marzban-node/ssl_cert.pem` | SSL-сертификат ноды (вставить в Master) |
| `/var/lib/marzban-node/ssl_key.pem` | Приватный ключ |
| `/var/lib/marzban-node/ssl_client_cert.pem` | Сертификат Master-панели |

## Полезные команды

```bash
# Логи
docker compose -f /root/Marzban-node/docker-compose.yml logs -f

# Перезапуск
docker compose -f /root/Marzban-node/docker-compose.yml restart

# Остановка
docker compose -f /root/Marzban-node/docker-compose.yml down
```

## Важно: CN сертификата

Сертификат генерируется с `CN=Gozargah` — это обязательно. Marzban master при gRPC подключении проверяет `ssl_target_name="Gozargah"`, поэтому CN должен быть именно таким, а не IP адресом сервера.

## Повторный запуск

Скрипт идемпотентен — его можно запускать повторно. Существующие сертификаты и client cert не перезаписываются без подтверждения.
