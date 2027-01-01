# gitleaks-pre-commit

[![test](https://github.com/exxmanster/gitleaks-pre-commit/actions/workflows/test.yml/badge.svg)](https://github.com/exxmanster/gitleaks-pre-commit/actions/workflows/test.yml)

Git-хук `pre-commit`, який перед кожним комітом перевіряє зміни за допомогою [gitleaks](https://github.com/gitleaks/gitleaks). Якщо в коміт потрапили секрети (токен бота, ключ, пароль), хук показує, де саме, і відхиляє коміт.

- Ставиться однією командою `curl | sh`.
- Сам завантажує gitleaks під вашу ОС та архітектуру, якщо його ще нема.
- Вмикається й вимикається через `git config gitleaks.enable`.
- Ловить токен Telegram-бота, хоч би як називалась змінна, зокрема `TELE_TOKEN` з [kbot](https://github.com/exxmanster/kbot).

## Встановлення

У корені свого репозиторію:

```bash
curl -fsSL https://raw.githubusercontent.com/exxmanster/gitleaks-pre-commit/main/install.sh | sh
```

Інсталятор:

1. кладе хук у `.git/hooks/pre-commit` (або в теку з `core.hooksPath`); чужий хук, що там уже був, зберігає як `pre-commit.bak`;
2. вмикає перевірку: `git config gitleaks.enable true`;
3. одразу готує gitleaks: бере його з `PATH` або завантажує.

Для тих, хто не любить `curl | sh`, так само працює ручне встановлення:

```bash
curl -fsSL https://raw.githubusercontent.com/exxmanster/gitleaks-pre-commit/main/pre-commit -o .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
git config gitleaks.enable true
```

## Налаштування через git config

| Параметр | Значення | Що робить |
|---|---|---|
| `gitleaks.enable` | `true` (типово) / `false` | вмикає або вимикає перевірку |
| `gitleaks.version` | `8.30.1` (типово) | яку версію gitleaks завантажувати, якщо її нема в `PATH` |

```bash
git config gitleaks.enable false           # вимкнути в цьому репозиторії
git config gitleaks.enable true            # увімкнути знову
git config --global gitleaks.enable false  # вимкнути для всіх репозиторіїв
```

## Автоматичне встановлення gitleaks

Якщо `gitleaks` нема в `PATH`, хук визначає ОС (`uname -s`) та архітектуру (`uname -m`), завантажує відповідний реліз із GitHub, звіряє SHA-256 з `gitleaks_<версія>_checksums.txt` і кладе бінарник у `~/.cache/gitleaks-pre-commit/<версія>/<ос>_<арх>/` (або в `$XDG_CACHE_HOME`). Якщо сума не збігається, файл не використовується, а коміт не проходить.

| ОС | Архітектури | Архів |
|---|---|---|
| Linux | x64, arm64, armv7, armv6, x32 | `.tar.gz` |
| macOS | x64, arm64 | `.tar.gz` |
| Windows (Git Bash) | x64, arm64, x32 | `.zip` |

Потрібні лише `curl` або `wget`, `tar` (на Windows `unzip` або PowerShell) і `sha256sum` або `shasum`.

## Токен Telegram-бота

Стандартні правила gitleaks знаходять токен бота лише поруч зі словом «telegram», тож `TELEGRAM_BOT_TOKEN=...` вони ловлять, а `TELE_TOKEN=...` пропускають. Тому хук додає до стандартних правил ще одне, `telegram-bot-token`: воно шукає сам формат токена (`<цифри>:A<34 символи>`). Якщо в репозиторії є власний `.gitleaks.toml` або задано `GITLEAKS_CONFIG` / `GITLEAKS_CONFIG_TOML`, хук бере їх і нічого не додає.

## Перевірка на прикладі

Встановлення в репозиторій kbot на Mac без gitleaks у `PATH`:

```text
$ curl -fsSL https://raw.githubusercontent.com/exxmanster/gitleaks-pre-commit/main/install.sh | sh
gitleaks-pre-commit: hook installed: .git/hooks/pre-commit
gitleaks-pre-commit: gitleaks not found, installing v8.30.1 for darwin/arm64
gitleaks-pre-commit: installed /Users/me/.cache/gitleaks-pre-commit/8.30.1/darwin_arm64/gitleaks
gitleaks-pre-commit: gitleaks is ready
gitleaks-pre-commit: turn off: git config gitleaks.enable false, turn on: git config gitleaks.enable true
```

Спроба закомітити `.env` з токеном бота:

```text
$ git add .env && git commit -m "add token"
Finding:     TELE_TOKEN=REDACTED
Secret:      REDACTED
RuleID:      telegram-bot-token
Entropy:     4.951088
File:        .env
Line:        1
Fingerprint: .env:telegram-bot-token:1

6:25PM INF 0 commits scanned.
6:25PM INF scanned ~59 bytes (59 bytes) in 44ms
6:25PM WRN leaks found: 1
gitleaks-pre-commit: secrets found in the staged changes, commit rejected
gitleaks-pre-commit: remove them, or mark a false positive with a 'gitleaks:allow' comment, and commit again
```

Коміт не створено, а сам токен у виводі замасковано (`--redact`), тож він не потрапить і в логи CI.

## Тести

`test.sh` створює тимчасовий репозиторій, ставить хук тією самою командою `curl | sh` і перевіряє:

- gitleaks ставиться автоматично, навіть якщо він уже є в системі (тест ховає його з `PATH`);
- коміт з `TELEGRAM_BOT_TOKEN=...` і з `TELE_TOKEN=...` відхиляється;
- токен не з'являється у виводі;
- чистий коміт проходить;
- `gitleaks.enable false` вимикає перевірку, а `true` вмикає знову.

```bash
sh test.sh
```

Тестовий токен збирається під час запуску з випадкових символів, тож у репозиторії справжнього токена нема.

[GitHub Actions](.github/workflows/test.yml) запускає тест на Linux x64 і arm64, macOS arm64 та Windows x64 (Git Bash). Окремий job ставить хук командою з цього README, тобто з raw.githubusercontent.com саме того коміту.

## Видалення

```bash
rm .git/hooks/pre-commit
git config --unset gitleaks.enable
rm -rf ~/.cache/gitleaks-pre-commit
```

Разово пропустити перевірку можна через `git commit --no-verify`, але краще прибрати секрет із коміту.

## Відповідність рівням завдання

| Рівень | Вимога | Де реалізовано |
|---|---|---|
| junior | хук із локально встановленим gitleaks | хук бере `gitleaks` з `PATH`, якщо він є |
| middle | автовстановлення gitleaks за ОС, увімкнення через `git config` | `install_gitleaks` у [`pre-commit`](pre-commit), параметр `gitleaks.enable` |
| senior | встановлення методом «curl pipe sh» | [`install.sh`](install.sh) |
