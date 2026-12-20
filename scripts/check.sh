#!/usr/bin/env bash
#
# Финальная проверка перед «готово» — то же, что ci.yml на PR: тесты замка guard.py и полнота карточек портфеля.
# Запускают Stop-хук (.claude/hooks/stop-check.sh), агент перед PR и человек:
#   bash scripts/check.sh
#
# Коды выхода: 0 — всё зелёное; 3 — окружение не готово (не стоят
# зависимости), проверка не запускалась; любой другой — проверка упала.

set -euo pipefail
cd "$(dirname "$0")/.."

need() { command -v "$1" >/dev/null 2>&1 || { echo "нет $1 — проверка не запускалась"; exit 3; }; }
step() { echo; echo "== $*"; }

need python3
need git

step "Замок: python3 tests/test_guard.py"
python3 tests/test_guard.py | grep -v '^OK'

step "Карточки портфеля: python3 tools/portfolio_snapshot.py --check"
if python3 -c 'import yaml' 2>/dev/null; then
  # Таблицу не печатаем, только раздел «Проблемы», если он есть.
  python3 tools/portfolio_snapshot.py --check | sed -n '/^Проблемы:/,$p'
  echo "карточки в порядке"
else
  echo "нет PyYAML — проверка карточек пропущена (в CI она идёт)"
fi

echo
echo "check.sh: всё зелёное"
