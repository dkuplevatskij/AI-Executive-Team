#!/usr/bin/env bash
#
# Stop-хук: перед тем как сессия скажет «готово», прогоняет scripts/check.sh —
# те же проверки, что CI на PR. Упало — выход с кодом 2: Claude Code не
# заканчивает ход, а получает хвост вывода и идёт чинить.
#
# Когда хук молчит (выход 0):
#   - в репозитории нет scripts/check.sh;
#   - изменений нет или правились только *.md и docs/ — проверять нечего;
#   - CLAUDE_SKIP_STOP_CHECK=1 — проверку отключили руками;
#   - check.sh вернул 3: окружение не готово (не стоят зависимости);
#   - проверка упала уже CLAUDE_STOP_CHECK_MAX раз подряд (по умолчанию 3) в
#     этой сессии: дальше не держим, чтобы не зациклиться, а просим сказать
#     человеку, что проверки красные.
#
# Нужны только bash, git и python3 (разобрать JSON на входе).

set -u
input="$(cat)"

root="${CLAUDE_PROJECT_DIR:-}"
[ -n "$root" ] || root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$root" 2>/dev/null || exit 0

[ -f scripts/check.sh ] || exit 0
[ "${CLAUDE_SKIP_STOP_CHECK:-}" = "1" ] && exit 0

# Что поменялось: незакоммиченное плюс коммиты, которых нет в основной ветке.
base="$(git rev-parse --verify -q origin/HEAD 2>/dev/null || git rev-parse --verify -q origin/main 2>/dev/null || true)"
changed="$({
  git status --porcelain 2>/dev/null | cut -c4-
  [ -n "$base" ] && git diff --name-only "$base"...HEAD 2>/dev/null
} | grep -vE '(\.md$|^docs/)' | head -n 1)"
[ -n "$changed" ] || exit 0

session="$(printf '%s' "$input" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("session_id") or "x")
except Exception: print("x")' 2>/dev/null || echo x)"
counter="${TMPDIR:-/tmp}/claude-stop-check-$(printf '%s' "$root|$session" | cksum | cut -d' ' -f1)"
max="${CLAUDE_STOP_CHECK_MAX:-3}"
tries="$(cat "$counter" 2>/dev/null || echo 0)"

if [ "$tries" -ge "$max" ]; then
  rm -f "$counter"
  echo "scripts/check.sh упал $tries раз подряд — больше не останавливаю. Не называй работу готовой: скажи человеку, что проверки красные и что именно падает." >&2
  exit 0
fi

out="$(bash scripts/check.sh 2>&1)"
code=$?

if [ "$code" -eq 0 ]; then
  rm -f "$counter"
  exit 0
fi
if [ "$code" -eq 3 ]; then
  echo "[stop-check] проверка пропущена: $(printf '%s\n' "$out" | tail -n 1)" >&2
  exit 0
fi

echo $((tries + 1)) > "$counter"
{
  echo "scripts/check.sh упал (код $code, попытка $((tries + 1)) из $max). Почини и только потом заканчивай. Хвост вывода:"
  printf '%s\n' "$out" | tail -n 40
} >&2
exit 2
