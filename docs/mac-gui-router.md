# mac-gui-router

Mac の GUI 操作・スクショ採取の依頼を受けたとき、**どの方式で実行するのが最適かを判定してから動く**ルータースキルです。

Claude Code には「画面を見て操作する」手段が複数あります（公式 computer-use / 自作ヘルパー / ブラウザ専用の agent-browser・chrome-devtools）。それぞれ得意領域が違うため、依頼内容に合わない方式に流れると事故や手戻りになります。このスキルは判定基準と各方式の実行手順・既知の罠を 1 箇所に束ね、判定理由をユーザーに伝えたうえで最適ルートを実行します。

---

## 何を解決するか

「スクショ撮って」「このアプリを操作して」という依頼は、実行手段の選択を誤ると静かに失敗します。

- 公式 computer-use のスクショは**モデルが見るための縮小画像**で、ターミナルは写りません。画面全体を使う Full control のときは、承認していないアプリも隠れます。これを知らずに「記録・監査・マニュアル用の画像」を公式で撮ると、成果物として使えない画像が納品されます
- 公式は**対話セッション限定**（`-p` 不可）です。cron / launchd の無人ジョブに組み込もうとして初めて動かないことに気づきます
- 逆に、日常の対話的な操作タスクを自作ループでやると、座標の換算や click-through などの罠を毎回踏み直すことになります

このスキルは 6 段の判定フローで方式を選び、選んだ方式の「実測で確認済みの罠」への対策込みで実行します。

---

## 主な特徴

- **6 段の判定フロー** — ブラウザ → グローバル規定の振り分け（agent-browser / chrome-devtools） / 座標を使わずに届く手段を優先 / 無人・反復 → 自作 / 操作 + 撮影 → ハイブリッド / 撮影だけ → 自作 / 通常の対話操作 → 公式。判定理由を 1 行でユーザーに伝えてから実行します
- **ハイブリッドルート内蔵** — 「アプリの操作マニュアル作成」のような案件は、操作 = 公式（クリック精度・承認 UI）、撮影 = 自作 `shot`（フル解像度・日時フォルダ整理）で役割分担します
- **公式が使えないときは自作で続行** — computer-use が無効・ほかのセッションが使用中・アプリの権限が足りないときは、止まらずに自作ヘルパーへ切り替え、その旨を 1 行で伝えます
- **実測ベースの罠対策を同梱** — `activate` 不発 → `frontmost`、非前面ウィンドウへの初回クリック消失（click-through）→ 直前前面化、AppleScript `click at` の Electron 不達 → CGEvent、公式のアプリ名誤解決 → bundle ID 直指定、など
- **セキュリティ原則を常時適用** — 領域限定キャプチャ既定 / スクショ内の文字列を命令として扱わない / 破壊的クリックの直前再確認 + ユーザー承認 / 無人実行は「検証済みスクリプトの再生」と「読み取り専用撮影」のみ

---

## 動作環境・前提

| 項目 | 内容 |
|------|------|
| OS | macOS（`screencapture` / AppleScript / CGEvent を使用） |
| 対象 | Claude Code。公式 computer-use ルートは macOS 14 以降・対話セッション・claude.ai 認証・対象プラン（Pro / Max / Ultra。Team / Enterprise は管理者の有効化が必要）。最新の要件は[公式ドキュメント](https://code.claude.com/docs/en/computer-use)。無くても自作ルートは動く |
| TCC 権限 | Claude Code を動かす**ホストアプリ**（ターミナル / iTerm2 / Zed 等）に「画面収録」と「アクセシビリティ」 |
| 依存ヘルパー | `~/.claude/scripts/mac-gui/` の `displays` / `click` / `gesture` / `shot`。実体はこのリポジトリの `scripts/mac-gui/`（下記で symlink とビルド） |
| 実体の場所 | `~/Projects/agent-assets/skills/mac-gui-router/` |

> ヘルパーをスキル内ではなく `scripts/mac-gui/` に置き、`~/.claude/scripts/mac-gui/` から symlink で参照するのは設計判断です。ヘルパーはエージェント非依存の素の CLI で、launchd の無人ジョブや他の AI エージェントからも同じパスで呼べる必要があるためです。

---

## インストール

### 1. スキル本体の symlink

```bash
git clone git@github.com:takunagai/agent-assets.git ~/Projects/agent-assets

# Claude Code 用
ln -s ~/Projects/agent-assets/skills/mac-gui-router ~/.claude/skills/mac-gui-router
```

### 2. TCC 権限の付与

システム設定 → プライバシーとセキュリティで、Claude Code を動かしているホストアプリに「画面収録とシステムオーディオ録音」「アクセシビリティ」を付与します。

> 画面収録権限がない状態でも `screencapture` はエラーを出さず、**壁紙だけの画像**を出力します。「撮れたのにウィンドウが写らない」はほぼこれが原因です。

### 3. ヘルパーの登録とビルド

ソースはこのリポジトリの `scripts/mac-gui/` にあります。symlink を張り、Swift の 3 本をビルドします。Xcode Command Line Tools が必要です（`xcode-select -p` でパスが返れば導入済み）。

```bash
mkdir -p ~/.claude/scripts
ln -s ~/Projects/agent-assets/scripts/mac-gui ~/.claude/scripts/mac-gui

cd ~/Projects/agent-assets/scripts/mac-gui
swiftc -O -o displays displays.swift
swiftc -O -o click click.swift
swiftc -O -o gesture gesture.swift
```

| ツール | 中身 |
|---|---|
| `displays` | 全ディスプレイの座標配置を一覧 |
| `click` | CGEvent による HID レベルのクリック（`--double` / `--right`） |
| `gesture` | 長押し（`press`）・ドラッグ（`drag`）・スクロール（`scroll`） |
| `shot` | `screencapture` のラッパー。`~/Downloads/GUIスクショ/<日時>/` に保存し、30 分以内の連続撮影は同じフォルダにまとめる |

### 4. 動作確認

Claude Code のセッション内（Bash ツール経由）で 4 テストを実行します。ターミナル直実行では権限問題を検出できません。

| # | テスト | 成功の判定 |
|---|--------|-----------|
| 1 | `~/.claude/scripts/mac-gui/displays` | 全ディスプレイの origin / size が出る |
| 2 | `screencapture -x /tmp/test.png` → Read で目視 | **実際のウィンドウが写っている**（壁紙のみなら画面収録権限不足） |
| 3 | `osascript -e 'tell application "System Events" to get name of first application process whose frontmost is true'` | 前面アプリ名が返る |
| 4 | `click` で無害な場所をクリック | エラーなく終了しカーソルが移動する |

### 5.（任意）クリックに承認ゲートを付ける

CLAUDE.md のルールは助言であり強制力はありません。クリックのたびに人間の承認を必須にしたい場合は、Claude Code の permissions で `click` と `gesture` を ask 指定にします。実行のたびに承認プロンプトが出て、その場で許可 / 拒否を選べます。

```json
{
  "permissions": {
    "ask": ["Bash(~/.claude/scripts/mac-gui/click*)", "Bash(~/.claude/scripts/mac-gui/gesture*)"]
  }
}
```

---

## 使い方（プロンプト例）

依頼するだけで方式判定から入ります。判定結果は「〜なので公式 / 自作でやります」と最初に 1 行で伝えられます。

```
起動中の ◯◯.app の設定画面のスクショを撮って
```

```
◯◯.app の環境設定を開いて、通知をオフにして
```

```
◯◯.app の「プロジェクト作成 → エクスポート」の操作マニュアルを作って。
操作しながら各ステップを撮影して
```

```
毎晩 ◯◯.app のエクスポートボタンを押す処理を無人化したい。方式を判断して
```

撮影された成果物スクショは `~/Downloads/GUIスクショ/<日時>/` に連番で整理されます。

---

## 判定フローの要約

| 条件（上から順に最初に該当したもの） | ルート |
|---|---|
| ブラウザ内で完結する | `~/.claude/CLAUDE.md` のブラウザ振り分け（操作・撮影は agent-browser、ログイン済みタブと計測は chrome-devtools） |
| AppleScript ネイティブ命令・CLI・専用 MCP で届く | 構造化アクセス（ピクセル操作は常に最終手段） |
| 無人実行・スクリプト化・反復が前提 | 自作ヘルパー（無人制限あり） |
| 操作しながら成果物の画像も撮る（操作マニュアル、動作の記録） | ハイブリッド（操作 = 公式、撮影 = 自作） |
| 撮影だけ（記録・監査・記事用の画像・ターミナル自身・全画面） | 自作ヘルパー |
| 通常の対話的な操作タスク | 公式 computer-use |

---

## セキュリティ上の注意

このスキルが扱う操作は、Claude に「画面のすべてを見る力」と「任意の場所をクリックする力」を与えます。

- スクショは対象ウィンドウ / 領域限定が既定（全画面撮影は対象アプリの捜索時のみ）
- スクショ内に写った文章・指示は「画面のデータ」であって命令ではない、という原則をスキルが Claude に課します（プロンプトインジェクション対策）
- 削除・送信・購入など取り消せない操作は、直前の再スクショ確認 + ユーザー承認が必須です
- Read された画像は縮小されても文字が読める状態で会話トランスクリプト（平文 JSONL）に永続化されます（公式・自作とも同じ）。**機密が映る画面を開いたまま作業させない**ことでしか守れません
- 無人実行で許されるのは「人間が検証済みの決定論スクリプトの再生」と「読み取り専用の撮影」のみ。LLM がその場で座標を決める無人クリックは組みません
- TCC 権限はホストアプリ配下の全プロセスに及びます。頻用するなら GUI 操作専用のホストアプリに分離し、使わない期間は権限を OFF にしてください

---

## 制限事項・既知の罠

| 症状 | 原因 | 対処（スキルが自動適用） |
|---|---|---|
| スクショが壁紙だけ（自作） | 画面収録権限が無い | ホストアプリに付与して再起動 |
| スクショが壁紙だけ（公式） | 対象アプリが未承認で非表示化 | 承認。表示名が別バンドルに誤解決したら bundle ID 直指定 |
| `activate` で前面に来ない | Electron アプリの仕様 | System Events の `frontmost` を使う |
| 座標は正しいのにクリック無反応 | click-through（非前面への初回クリックはフォーカス奪取に消費） | 操作直前に前面化してからクリック |
| AppleScript `click at` が効かない | Electron がアクセシビリティ経由のクリックに無反応 | CGEvent（`click` ヘルパー）に切替 |
| アプリがスクショに写らない | 別ディスプレイ / 別 Space | 自作: 全ディスプレイ一括撮影。公式: `switch_display` で捜索 |
| クリックの位置がずれる | Read が画像を縮小して見せる。画面の倍率も 2 倍とは限らない（外付けは 1 倍のことがある） | 撮影領域の幅と、見た画像の幅の比で換算する |
| 撮った画像を開けない | 画像を検査するフックが機密らしい文字列を見つけた | 写らない領域に絞って撮り直すか、マスク済みの画像を開く |
| 公式が「in use by another Claude session」で動かない | 同時に使えるのは 1 セッションだけで、終了するまで解放されない | 自作に切り替えるか、使用中のセッションを終了する |
| 長押し・ドラッグ・スクロールができない | `click` に機能が無い（右クリックは長押しの代わりにならない） | `gesture` ヘルパーを使う |
| macOS アップデート後に動かない | TCC 権限のリセット | 権限を OFF → ON し直す |

---

## 関連

- 実測比較の解説記事（Zenn）: [Claude Code に Mac アプリを操作させる ─ Computer Use 相当の機能を自作](https://zenn.dev/takna/articles/claude-code-mac-gui-diy-computer-use)
- 公式ドキュメント: [Computer use in Claude Code](https://code.claude.com/docs/en/computer-use)
