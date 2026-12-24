#!/usr/bin/env bash
# {{ARTWORK_NAME}} 一括起動: SuperCollider → (Tidal) → Processing
# Tier 1 のみ起動: ./bin/start.sh --no-tidal
#
# 置換ガイド（新規作品を作るとき）:
#   - このファイルは bin/start.sh として配置し、実行権限を付ける（chmod +x）
#   - {{ARTWORK_NAME}} は Processing スケッチのフォルダ名（processing/{{ARTWORK_NAME}}/
#     配下に同名 .pde が要る ─ Processing の制約）と、sc/main.scd の起動完了メッセージ
#     文字列の両方に一致させる（main-skeleton.scd の "{{ARTWORK_NAME}} audio ready" と対応）
#   - {{artwork-slug}} はログディレクトリ名（kebab-case・他作品のログと衝突しないように）
#   - SC/Processing.app の実体パスが環境と違う場合は SCLANG / PROCESSING を書き換える
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCLANG="/Applications/SuperCollider.app/Contents/MacOS/sclang"
PROCESSING="/Applications/Processing.app/Contents/MacOS/Processing"
LOG_DIR="/tmp/{{artwork-slug}}"
mkdir -p "$LOG_DIR"

USE_TIDAL=1
[[ "${1:-}" == "--no-tidal" ]] && USE_TIDAL=0

# 子孫から順に止める。scsynth（sclang の子）・tail と ghci（パイプの中）・スケッチの JVM
# （Processing CLI の子）は、直接の子だけを止めると残るため。名前では止めない ─ 別の作品や
# IDE で動いている scsynth を巻き込まないため
kill_tree() {
  local pid="$1" child
  for child in $(pgrep -P "$pid" 2>/dev/null || true); do kill_tree "$child"; done
  kill "$pid" 2>/dev/null || true
}

PIDS=()
cleanup() {
  local code=$?
  trap - EXIT INT TERM
  echo "shutting down..."
  for pid in "${PIDS[@]:-}"; do [[ -n "$pid" ]] && kill_tree "$pid"; done
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# 1. SuperCollider（SynthDef + SuperDirt ホスト）
echo "[1/3] SuperCollider starting..."
: > "$LOG_DIR/sc.log" # 前回の ready 行を読まないように、起動前に空にする
"$SCLANG" "$ROOT/sc/main.scd" > "$LOG_DIR/sc.log" 2>&1 &
PIDS+=($!)

# ready 行が出るまで待つ（最大 30 秒）
for _ in $(seq 1 30); do
  grep -q "{{ARTWORK_NAME}} audio ready" "$LOG_DIR/sc.log" && break
  sleep 1
done
grep -q "{{ARTWORK_NAME}} audio ready" "$LOG_DIR/sc.log" || {
  echo "ERROR: SuperCollider が起動しない。$LOG_DIR/sc.log を確認" >&2
  exit 1
}
echo "      SuperCollider ready"

# 2. Tidal Cycles（パターン層 ─ オプショナル）
if [[ $USE_TIDAL -eq 1 ]]; then
  BOOT_TIDAL="$ROOT/tidal/BootTidal.hs"
  if [[ -f "$BOOT_TIDAL" ]] && command -v ghci >/dev/null; then
    echo "[2/3] Tidal starting..."
    # ghci は stdin が EOF になると終了するため、tail -f /dev/null で開きっぱなしにする
    (cd "$ROOT" && tail -f /dev/null | ghci -v0 -ghci-script "$BOOT_TIDAL" -ghci-script "$ROOT/tidal/performance.tidal" \
      > "$LOG_DIR/tidal.log" 2>&1) &
    PIDS+=($!)
    sleep 3
  else
    echo "[2/3] Tidal skip（BootTidal.hs か ghci が無い ─ Tier 1 で続行）"
  fi
else
  echo "[2/3] Tidal skip（--no-tidal）"
fi

# 3. Processing（ビジュアル + 入力）
echo "[3/3] Processing starting..."
"$PROCESSING" cli --sketch="$ROOT/processing/{{ARTWORK_NAME}}" --run > "$LOG_DIR/processing.log" 2>&1 &
PROCESSING_PID=$!
PIDS+=("$PROCESSING_PID")

echo ""
echo "{{ARTWORK_NAME}} 起動完了。ウィンドウを閉じるか Ctrl+C で全プロセス終了"
echo "ログ: $LOG_DIR/{sc,tidal,processing}.log"
# Processing の終了（ウィンドウを閉じる）だけを待つ。引数なしの wait では、
# SuperCollider が動き続ける限り戻らず、ほかのプロセスが残る
wait "$PROCESSING_PID"
