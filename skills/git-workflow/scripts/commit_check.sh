#!/bin/bash
# commit_check.sh - ステージした内容のコミット前チェック
# Usage: bash commit_check.sh [--skip-build] [--skip-test] [--skip-lint]
#   対象リポジトリの中で、git add の後に実行する。
#   機密情報とデバッグコードは、ステージした差分の追加行だけを調べる（値は表示しない）。
#   Lint・テスト・ビルドは、カレントディレクトリの設定ファイルを見て実行する。
# 終了コード: 0 = 失敗なし / 1 = 失敗あり / 2 = 実行できない（引数の誤り、ステージが空など）

# set -e は使わない。失敗を数えて最後まで実行し、まとめて報告するため

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

SKIP_BUILD=false
SKIP_TEST=false
SKIP_LINT=false

while [ $# -gt 0 ]; do
    case "$1" in
        --skip-build) SKIP_BUILD=true ;;
        --skip-test) SKIP_TEST=true ;;
        --skip-lint) SKIP_LINT=true ;;
        *)
            echo "不明なオプション: $1" >&2
            echo "Usage: bash commit_check.sh [--skip-build] [--skip-test] [--skip-lint]" >&2
            exit 2
            ;;
    esac
    shift
done

if ! ROOT=$(git rev-parse --show-toplevel 2>/dev/null); then
    echo "Git リポジトリの中で実行してください" >&2
    exit 2
fi

if git -C "$ROOT" diff --cached --quiet; then
    echo "ステージされた変更がありません。git add の後に実行してください" >&2
    exit 2
fi

ERRORS=0
WARNS=0
SKIPS=0

ok()   { echo -e "${GREEN}[OK] $1${NC}"; }
fail() { echo -e "${RED}[FAIL] $1${NC}"; ERRORS=$((ERRORS + 1)); }
warn() { echo -e "${YELLOW}[WARN] $1${NC}"; WARNS=$((WARNS + 1)); }
skip() { echo -e "${YELLOW}[SKIP] $1${NC}"; SKIPS=$((SKIPS + 1)); }

run_check() { # run_check <名前> <コマンド...>
    local name="$1"
    shift
    if "$@"; then ok "$name 成功"; else fail "$name 失敗"; fi
}

has_npm_script() { [ -f package.json ] && grep -q "\"$1\"[[:space:]]*:" package.json; }

echo "========================================"
echo "  コミット前チェック開始"
echo "========================================"

# ----------------------------------------
# 1-2. ステージした差分の追加行を調べる
# ----------------------------------------
SECRET_PATTERN="(password|api[_-]?key|secret|token)[[:space:]]*=[[:space:]]*['\"][^'\"]+['\"]|private[_-]?key"
# 語の途中に当てない（outputs の puts、add( の dd( など）
DEBUG_PATTERN='console\.(log|debug)|debugger;|var_dump|(^|[^[:alnum:]_.])(print\(|dd\(|puts )'

SECRET_FILES=""
DEBUG_FILES=""
# 調べられなかったファイルを「問題なし」に数えない（バイナリ、UTF-16 など行として読めないもの、差分の取得の失敗）
UNSCANNED_FILES=""
while IFS= read -r -d '' file; do
    if ! numstat=$(git -C "$ROOT" diff --cached --numstat --no-ext-diff -- ":(literal)$file") ||
        ! diff_text=$(git -C "$ROOT" diff --cached -U0 --text --no-textconv --no-color --no-ext-diff -- ":(literal)$file"); then
        UNSCANNED_FILES="$UNSCANNED_FILES    - $file"$'\n'
        continue
    fi
    # git がバイナリと判定したファイルは、numstat の行数が "-" になる
    case "$numstat" in
        -*) UNSCANNED_FILES="$UNSCANNED_FILES    - $file"$'\n'; continue ;;
    esac
    # ロケールに左右されないよう、バイト単位で調べる
    added=$(LC_ALL=C sed -n -e '/^+++ /d' -e 's/^+//p' <<<"$diff_text")
    [ -n "$added" ] || continue
    if LC_ALL=C grep -aqiE "$SECRET_PATTERN" <<<"$added"; then SECRET_FILES="$SECRET_FILES    - $file"$'\n'; fi
    if LC_ALL=C grep -aqE "$DEBUG_PATTERN" <<<"$added"; then DEBUG_FILES="$DEBUG_FILES    - $file"$'\n'; fi
done < <(git -C "$ROOT" diff --cached --name-only -z --diff-filter=ACMR)

echo -e "\n${YELLOW}[1/5] ハードコードチェック${NC}"
if [ -n "$SECRET_FILES" ]; then
    printf '%s' "$SECRET_FILES"
    fail "機密情報らしい記述があります（値は表示していません）"
elif [ -n "$UNSCANNED_FILES" ]; then
    ok "調べられたファイルに、既知の形の機密情報は見つかりませんでした"
else
    ok "既知の形の機密情報は見つかりませんでした"
fi
if [ -n "$UNSCANNED_FILES" ]; then
    printf '%s' "$UNSCANNED_FILES"
    warn "上のファイルは中身を調べられませんでした（バイナリなど）。入れてよい内容かを人が確かめてください"
fi

echo -e "\n${YELLOW}[2/5] デバッグコードチェック${NC}"
if [ -n "$DEBUG_FILES" ]; then
    printf '%s' "$DEBUG_FILES"
    warn "デバッグコードの可能性があります（意図した出力なら問題なし）"
else
    ok "デバッグコードなし"
fi

# ----------------------------------------
# 3. Lint
# ----------------------------------------
echo -e "\n${YELLOW}[3/5] Lint チェック${NC}"
if [ "$SKIP_LINT" = true ]; then
    skip "Lint は指定によりスキップ"
elif has_npm_script lint; then
    run_check "Lint" npm run lint
elif [ -f Cargo.toml ]; then
    run_check "cargo fmt" cargo fmt --check
    run_check "cargo clippy" cargo clippy
elif [ -f pyproject.toml ] || [ -f setup.py ]; then
    if command -v ruff >/dev/null 2>&1; then
        run_check "Lint" ruff check .
    elif command -v flake8 >/dev/null 2>&1; then
        run_check "Lint" flake8 .
    else
        skip "Python linter が見つかりません"
    fi
else
    skip "Lint 設定が見つかりません"
fi

# ----------------------------------------
# 4. テスト
# ----------------------------------------
echo -e "\n${YELLOW}[4/5] テスト実行${NC}"
if [ "$SKIP_TEST" = true ]; then
    skip "テストは指定によりスキップ"
elif has_npm_script test; then
    run_check "テスト" npm test
elif [ -f Cargo.toml ]; then
    run_check "テスト" cargo test
elif [ -f pyproject.toml ] || [ -f setup.py ]; then
    if command -v pytest >/dev/null 2>&1; then
        run_check "テスト" pytest
    else
        skip "pytest が見つかりません"
    fi
else
    skip "テスト設定が見つかりません"
fi

# ----------------------------------------
# 5. ビルド
# ----------------------------------------
echo -e "\n${YELLOW}[5/5] ビルドチェック${NC}"
if [ "$SKIP_BUILD" = true ]; then
    skip "ビルドは指定によりスキップ"
elif has_npm_script build; then
    run_check "ビルド" npm run build
elif [ -f Cargo.toml ]; then
    run_check "ビルド" cargo build
elif [ -f go.mod ]; then
    run_check "ビルド" go build ./...
else
    skip "ビルド設定が見つかりません"
fi

# ----------------------------------------
# 結果サマリ
# ----------------------------------------
echo -e "\n========================================"
echo "  失敗 $ERRORS 件 / 警告 $WARNS 件 / 未実行 $SKIPS 件"
if [ "$SKIPS" -gt 0 ]; then
    echo "  未実行のチェックは、合格として扱わないでください"
fi
echo "========================================"
[ "$ERRORS" -eq 0 ]
