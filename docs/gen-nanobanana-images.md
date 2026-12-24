# gen-nanobanana-images

Google の画像生成モデル **Nano Banana** シリーズ（GA 版）— **Nano Banana 3**（`nb3`。推奨・既定）、**Pro**（スタイル参照・仕上げ用）、**Lite / Nano Banana 2 Lite**（最速・1K 専用）を使って、テキストからの画像生成・既存画像の編集・スタイルリファレンス・マルチターン反復修正を行う Claude Code スキルです。

## できること

- テキストから画像を生成（写真、イラスト、3Dレンダリング等）
- 同じプロンプトで最大10枚のバリエーションを一括生成（`-N`）
- 既存画像を AI で編集・加工（複数画像の同時編集も可能）
- リファレンス画像からスタイル・色調・構図を転写（`-r`。入力画像 `-i` と合わせて全モデル最大14枚・合計70MBまで）
- マルチターンで画像を段階的に修正（nb3/pro/lite）
- 画像内にテキストを描画（日本語テキストがデフォルト。生成後の目視確認が必須）
- Google 検索に基づく正確な図解・インフォグラフィック生成（nb3/pro）
- Image Search で実在物の正確な写実表現（nb3 のみ）
- 14種類のアスペクト比（超縦長・超横長は nb3 のみ）、最大8K解像度（nb3）に対応
- 生成のたびに出力フォルダへ生成記録（`生成記録.md`）を自動作成（指示原文・使用プロンプト・料金目安・検証メモ）
- `config.json` でデフォルト設定をカスタマイズ可能

## モデル比較

いずれも GA 版:

| | nb3（既定） | pro | lite |
|---|---|---|---|
| 正式名 | Nano Banana 3 | Nano Banana Pro | Nano Banana 2 Lite |
| モデル ID | `gemini-nano-banana-3` | `gemini-3-pro-image` | `gemini-3.1-flash-lite-image` |
| 解像度 | 1K / 2K / 4K / 8K | 1K / 2K / 4K | 1K |
| 縦横比 | 10 + 超縦横長 4 | 10 | 10 |
| 思考レベル（既定） | minimal / medium / high（medium） | low / high | minimal / high（minimal） |
| Google 検索 / 画像検索 | 可 / 可 | 可 / 不可 | 不可 / 不可 |
| 参照画像 14 枚の内訳 | 物体 10 + 人物 4 | 物体 6 + 人物 5 + スタイル 3 | 物体 14 |
| 入力 / 出力トークン上限 | 131,072 / 65,536 | 65,536 / 32,768 | 65,536 / 4,096 |

**使い分け**: 普段は **nb3**（既定）。**Pro** は、公式のスタイル参照枠（3 枚）や人物 5 人の一貫性が要るとき、または nb3 で文字や細部が崩れたときだけ使います（1K・2K の単価は nb3 の約 2.7〜4 倍）。**Lite** は速さが最優先の下書き向けです（1K の単価は nb3 と同じです。公式は、複数の参照画像と連続した編集には向かないとしています）。

### 料金の目安（画像1枚あたり, Standard tier, 2026-12-24 時点, 出典 https://aistudio.google.com/docs/pricing）

| モデル | 1K | 2K | 4K | 8K |
|---|---|---|---|---|
| nb3 | $0.0336 | $0.0504 | $0.113 | $0.3402 |
| Pro | $0.134 | $0.134 | $0.24 | ─ |
| Lite | $0.0336 | ─ | ─ | ─ |

画像の出力分だけの値です。思考（nb3 は $7.50 / 100 万トークン、既定 medium）、入力、検索は別に掛かります。

概算コストが **$0.5 を超える実行**（例: nb3 8K × 2、nb3 4K × 5、Pro 2K × 4）は、実行前に「枚数 × 単価」の概算を提示して確認するのが安全です。

---

## セットアップ

### 1. API キーを取得

[Google AI Studio](https://aistudio.google.com/apikey) で Gemini API キーを発行します。Nano Banana 3 は有料枠でのみ使えます。

### 2. 環境変数に設定

`generate_image.py` は環境変数 `GEMINI_API_KEY`（無ければ `GOOGLE_API_KEY`）を `os.environ` から直接読み込みます。**`.env` ファイルの自動読み込みは行いません。**

**方法 A: シェルプロファイルに永続設定（推奨）**

`~/.zshrc`（bash なら `~/.bashrc`）をエディタで開き、`GEMINI_API_KEY` を export する行を自分で書いて保存し、新しいターミナルを開きます。値をコマンドラインに直接打たないでください（シェルの履歴に残ります）。Claude Code の Bash ツールはユーザーのシェルプロファイルから初期化されるため、ここで `export` したキーは **Claude Code 経由のスクリプト実行にも、ターミナルからの直接実行にも継承されます**。

設定後、次が `True` を返せば反映済みです:

```bash
python3 -c "import os; print(bool(os.environ.get('GEMINI_API_KEY') or os.environ.get('GOOGLE_API_KEY')))"
```

> **注**: Claude Code をシェルプロファイルを読み込まない構成（サンドボックス等）で使っている場合は、この方法が効かないことがあります。その場合は方法 B を使ってください。

**方法 B: `.env` を手動で読み込む**

スクリプトは `.env` を自動では `source` しないため、実行前にシェルへ流し込みます:

```bash
set -a; source .env; set +a
uv run -q scripts/generate_image.py ...
```

### 3. 依存パッケージ（uv が自動で解決）

実行には [uv](https://docs.astral.sh/uv/) が必要です。依存（`google-genai>=3.8.0,<4`・`Pillow`）は `scripts/generate_image.py` 先頭の PEP 723 ヘッダーで宣言済みで、`uv run -q scripts/generate_image.py ...` が初回に自動で用意します。手動の `pip install` は不要です（`requirements.txt` は参照用の写しで、正本は PEP 723 ヘッダー）。

**SDK は 3.8.0 以上・4 未満が必須**です。3.8.0 は、Nano Banana 3 の `image/png`・`8K` の指定が入った最初の版です。

| パッケージ | 説明 |
|-----------|------|
| `google-genai`（>=3.8.0,<4） | Google Gemini API の公式 Python SDK。Interactions API 経由の画像生成・テキスト生成に使用 |
| `Pillow`（>=10.0.0） | Python の画像処理ライブラリ。API レスポンスから画像データを PNG ファイルとして保存する際に使用 |

### 4. スキルをインストール

**方法 A: `.skill` パッケージからインストール**

```
/install-skill /path/to/gen-nanobanana-images.skill
```

**方法 B: スキルディレクトリに直接配置**

`gen-nanobanana-images/` フォルダを Claude Code のスキルディレクトリにコピーします:

```bash
# macOS の場合
cp -r gen-nanobanana-images ~/.claude/skills/
```

配置後のパス構成:

```
~/.claude/skills/
└── gen-nanobanana-images/
    ├── SKILL.md
    ├── scripts/
    │   └── generate_image.py
    ├── references/
    │   ├── api-reference.md
    │   ├── cli-and-config.md
    │   ├── editing-and-style-reference.md
    │   ├── multi-turn-and-grounding.md
    │   ├── parameter-collection.md
    │   └── prompt-engineering.md
    └── requirements.txt
```

### 5. 動作確認

```bash
# 利用可能なモデルを確認
uv run -q scripts/generate_image.py --list-models
```

---

## Claude Code での使い方

このスキルをインストールすると、Claude Code に画像生成を自然言語で依頼できます。以下に様々な指示例を紹介します。

---

### 基本的な画像生成

```
赤いリンゴの写真を生成して
```

```
夕焼けの富士山の風景画を作って。16:9で。
```

```
白い背景にシンプルなロゴデザインを生成して。"カフェ東京"というテキスト入りで。
```

---

### モデルを指定して生成

```
nb3 で 4K の風景画像を生成して。夕焼けの海辺、16:9。
```

```
nb3 で超縦長（1:8）のバナーを生成して。竹林の小道、幻想的な雰囲気。
```

```
nb3 で 1K のアプリアイコンを生成して。太陽をモチーフにしたフラットデザイン、明るいオレンジのグラデーション。
```

```
nb3 で超横長（4:1）のウェブサイトヘッダーを生成して。夜のスカイライン、ネオンの反射。
```

```
Pro モデルで高解像度（4K）の画像を生成して。
近未来の東京の夜景、ネオンが雨に反射している。シネマティックな構図で。
```

```
Pro で "グランドオープン" と書かれたバナー画像を作って。
エレガントなゴールドの文字で、暗い背景に。
```

```
Lite モデルでラフスケッチを生成して。猫がソファで寝ている絵。
```

---

### アスペクト比を指定

```
Instagram 用の正方形（1:1）画像を生成して。おしゃれなカフェラテの写真。
```

```
スマホの壁紙用に 9:16 で画像を作って。桜並木の幻想的な夜景。
```

```
YouTube サムネイル用に 16:9 で生成して。
タイトル "生産性を10倍にする方法" をポップなデザインで。Pro モデルで。
```

```
ウルトラワイド（21:9）のデスクトップ壁紙を生成して。
宇宙から見た地球の壮大な景色。
```

---

### 複数バリエーションを一括生成

```
猫の水彩画イラストを 3パターン生成して。それぞれ違うポーズで。
```

```
ロゴデザインのバリエーションを5枚出して。
"東京珈琲" のテキスト入り、ミニマルなデザイン。Pro モデルで。
```

```
Lite で背景パターンを 10枚生成して。抽象的な幾何学模様、パステルカラー。
```

---

### 既存画像の編集

比率を指定しなければ、入力画像の比率に合わせて出力されます。

```
この写真 (photo.jpg) の空を夕焼けに変えて。
```

```
input.png の背景を白に変更して。Pro モデルで。
```

```
product_photo.jpg の商品の横に "50%オフ" というテキストを追加して。
Pro モデルで、テキストは赤色の太字で。
```

```
landscape.jpg の季節を冬に変えて。雪を積もらせて、木を枯れ木にして。
```

---

### 複数画像の同時編集（全モデル対応）

```
portrait.jpg と landscape.jpg を使って、ダブルエクスポージャー風に合成して。
```

```
photo1.jpg と photo2.jpg の2枚を自然に1枚のパノラマに合成して。
```

---

### スタイルリファレンス（全モデル対応）

リファレンス画像のスタイル・色調・構図を新しい画像に適用できます。**公式のスタイル参照スロットを持つのは Pro のみ**（最大3枚）で、スタイル転写は Pro が第一候補です。nb3 と Lite にも参照画像は渡せます（`-i` と `-r` を合わせて全モデル共通で最大14枚・合計70MBまで）が、こちらは物体参照として扱われ、Pro のような専用のスタイル参照ではありません。

#### スタイルを参照して新規生成

```
この絵 (style.png) のタッチで、山と湖の風景画を生成して。
```

```
reference.jpg の色使いとライティングを参考に、都市のスカイラインを生成して。
```

#### 既存画像をリファレンスのスタイルで変換

```
photo.jpg をこのアート作品 (art_style.png) のスタイルで描き直して。
```

```
portrait.jpg を reference.png のアニメ風タッチに変換して。
```

#### 複数リファレンスのブレンド

```
lighting_ref.jpg のライティングと palette_ref.jpg の配色を組み合わせて、
海辺のカフェの画像を生成して。
```

#### スタイルリファレンス + バリエーション

```
style.png のタッチで花の絵を 3パターン生成して。
```

---

### マルチターン編集（段階的な修正、全モデル対応）

マルチターンの状態はサーバー側で管理されます（`previous_interaction_id` ベース）。セッションファイルは v2 形式で、各ターンの `interaction.id` を記録するだけのシンプルな構造です。旧形式（`generate_content` 世代、`history` キー方式）のセッションは継続できないため、`-c` で新規セッションを開始してください。継続はサーバー側の保持期間内のみ有効です（Paid Tier 55日 / Free Tier 1日）。期限切れのセッションを継続しようとすると 404 で失敗するので、その場合も `-c` で開始し直します。なお公式は、Lite は連続した編集に向かないとしています。

継続ターンでのフラグの効き方は次のとおりです:

- **セッション開始時に固定される**（継続時に指定しても無視）: モデル `-m`、アスペクト比 `-a`、解像度 `-s`
- **毎ターン反映される**: 思考レベル `-t`、Google 検索 `-g`、Image Search `--image-search`
- **継続ターンでも渡せる**: 入力画像 `-i`、リファレンス画像 `-r`（そのターンの入力として送信されます）
- **使えない**: 枚数指定 `-N`（マルチターンは 1 ターン 1 枚。`-N 2` 以上を明示するとエラー、`config.json` の `num_images` は 1 に丸められます）

なお単発生成では `store=False` を送るためサーバー側に履歴は残りません。サーバー保持（Paid 55日 / Free 1日）が発生するのはマルチターン時だけです。

#### ステップ 1: 初回生成

```
マルチターンモードで、雪山の中のログハウスの画像を生成して。
暖かい光が窓からもれている夕方の雰囲気で。
```

#### ステップ 2: 修正を依頼

```
さっき生成したログハウスの画像を修正して。
煙突から煙を出して、ドアの前に雪だるまを追加して。
```

#### ステップ 3: さらに修正

```
同じセッションで続けて。
空にオーロラを追加して、もっと幻想的な雰囲気にして。
```

---

### Google 検索連携（事実ベースの画像生成、nb3/pro）

```
Google Search 連携で、人体の心臓の解剖図を正確に描いて。
各部位のラベル付きで、医学教科書スタイルで。
```

```
Google Search 連携で、太陽系の惑星の比較図を作って。
正確なサイズ比と距離で、教育用インフォグラフィックスタイル。
```

```
東京タワーの正確な外観をベースにした、桜に囲まれたイラストを Google Search 連携で生成して。
```

---

### Image Search 連携（実在物の写実表現、nb3 のみ）

```
Image Search 連携で、最新の iPhone の写真を生成して。デスクの上に置いた構図で。
```

```
Image Search + Google Search 連携で、最新のテスラ Model Y の外観写真を正確に生成して。
```

```
Image Search 連携で、北欧スタイルのダイニングテーブルの商品写真を生成して。白い壁の部屋、自然光。
```

---

### EC・マーケティング用途

```
白い背景に商品写真風のスニーカーの画像を生成して。
プロフェッショナルなスタジオ照明で。Pro モデル。
```

```
Pro モデルで、コーヒーパッケージのモックアップ画像を作って。
パッケージに "モーニングブレンド" と "100% アラビカ" のテキスト入り。
```

```
SNS 広告用のバナーを 16:9 で生成して。
夏のセール "サマーセール 最大70%オフ" というテキスト入り。
鮮やかなグラデーション背景。Pro モデルで。
```

```
ECサイト用の商品画像を 5バリエーション生成して。
白い背景に革製のトートバッグ、異なるアングルで。Pro モデルで。
```

```
nb3 で SNS 投稿用の商品紹介画像を 5パターン生成して。
コーヒー豆のパッケージを木のテーブルに置いた構図、自然光。
```

---

### クリエイティブ・アート

```
85mm レンズ、f/1.4 で撮影したようなポートレート風の画像を生成して。
被写体は朝の光の中で本を読む女性。ボケ味のある背景。
```

```
スタジオジブリ風のイラストで、森の中の小さな家を描いて。
水彩画のようなタッチで、暖かい色調。
```

```
サイバーパンクスタイルの東京の路地裏を生成して。
ネオン看板、雨の反射、ローアングル。16:9 で Pro モデル 2K。
```

```
ミニマリストなフラットデザインのアイコンセットを生成して。
天気アイコン（晴れ、曇り、雨、雪）を1枚の画像に。
```

```
同じ構図でスタイル違いを比較したいので、
「夕日の灯台」を3パターン生成して。写真風、油絵風、水墨画風。
```

---

### 教育・ドキュメント用途

```
Pro モデルの Google Search 連携で、光合成のプロセスを説明する科学的な図解を生成して。
各ステップにラベルをつけて、教科書風のクリーンなスタイルで。
```

```
データベースの ER 図風のイラストを生成して。
User, Product, Order テーブルの関係を視覚的に。
```

```
プレゼン資料用のインフォグラフィックを Pro + Google Search 連携で生成して。
「2026年の AI トレンド TOP 5」。16:9 のモダンなデザイン。
```

---

### 思考レベルを指定

```
思考レベルを high にして、複雑な建築のインテリアデザインを生成して。
モダンなリビングルーム、大きな窓から自然光、ミニマリストな家具。
Pro モデル、4K で。
```

```
nb3 で思考レベル high にして、複雑な日本庭園の俯瞰図を生成して。
枯山水、苔、石灯籠を精密に配置した構図で。
```

---

### 出力先・ファイル名を指定

```
画像を ./images フォルダに hero_banner という名前で保存して。
ヒーローバナー用の画像を 16:9 で生成。
```

```
./output に product という名前で 4バリエーション保存して。
→ product.png, product_v2.png, product_v3.png, product_v4.png が生成されます。
```

#### ファイル名の規則

- `-n` を指定しない場合は `nanobanana_<タイムスタンプ>_1.png` のように自動命名されます
- `-N` のバリエーションは 2 枚目以降に `_v2`, `_v3` … が付きます（`-n city -N 4` → `city.png`, `city_v2.png`, `city_v3.png`, `city_v4.png`）
- マルチターン（`-c` / `--session`）ではターン番号 `_t1`, `_t2` … が付きます（`-n cabin -c` → `cabin_t1.png`、次のターンで `cabin_t2.png`）
- 出力先に同名ファイルがある場合は上書きせず `_2`, `_3` … の連番を付けて保存します（その旨のメッセージが出ます）

#### 生成記録（生成記録.md）

生成が完了するたびに、Claude が出力フォルダへ `生成記録.md` を自動作成します（既存なら日付付きセクションを追記。過去の記録は上書きしません）。記載内容:

- 生成日・モデル（正式名 + モデル ID）・設定（アスペクト比・解像度・実行形態）
- 料金目安（単価 × 枚数、tier と価格時点付き）
- ユーザーの指示の原文（引用）
- 各画像のファイル名 + 内容サマリ + 実際に使ったプロンプト全文（入力・参照画像があればそのパスも）
- 検証メモ（目視確認で気づいた破綻・文字化け等）

検証後は `open <path>` か Artifact でユーザーに見せてから承認を求めます。出力先の既定は `~/Downloads/<名前>` です。

出力フォルダに残るのは画像と `生成記録.md`（マルチターン時は `session_*.json` も）だけです。実行時のログは出力フォルダには残しません。

---

### ユーティリティ

```
このスキルで使えるモデルの一覧を表示して。
```

```
generate_image.py のヘルプを表示して。
```

---

## CLI 直接実行リファレンス

スクリプトを直接実行する場合のコマンド例:

```bash
# テキストから画像生成（nb3 — デフォルト）
uv run -q scripts/generate_image.py \
  -p "A red apple on white background" -o ~/Downloads/<名前>

# nb3 で 4K・超縦長生成
uv run -q scripts/generate_image.py \
  -p "A tall lighthouse on a cliff" -a 1:8 -s 4K -o ~/Downloads/<名前>

# nb3 で 1K アイコン生成
uv run -q scripts/generate_image.py \
  -p "A cute app icon of a smiling sun" -s 1K -o ~/Downloads/<名前>

# Pro モデルで 4K 生成
uv run -q scripts/generate_image.py \
  -p "A futuristic cityscape at sunset" -m pro -s 4K -a 16:9 -o ~/Downloads/<名前>

# 3枚のバリエーションを一括生成
uv run -q scripts/generate_image.py \
  -p "A red apple on white background" -N 3 -o ~/Downloads/<名前>

# 名前付きで4バリエーション → city.png, city_v2.png, city_v3.png, city_v4.png
uv run -q scripts/generate_image.py \
  -p "Cityscape at sunset" -n city -N 4 -o ~/Downloads/<名前>

# 画像編集
uv run -q scripts/generate_image.py \
  -p "Make the sky sunset orange" -i photo.jpg -o ~/Downloads/<名前>

# 複数画像の同時編集（全モデル対応）
uv run -q scripts/generate_image.py \
  -p "Blend into double exposure" -i portrait.jpg landscape.jpg -o ~/Downloads/<名前>

# スタイルリファレンスで新規生成
uv run -q scripts/generate_image.py \
  -p "A mountain landscape" -r style.png -o ~/Downloads/<名前>

# 入力画像 + スタイルリファレンス
uv run -q scripts/generate_image.py \
  -p "Repaint in this style" -i photo.jpg -r style.png -o ~/Downloads/<名前>

# 複数リファレンスのスタイルブレンド
uv run -q scripts/generate_image.py \
  -p "Combine lighting and color palette" -r light.jpg palette.jpg -o ~/Downloads/<名前>

# スタイルリファレンス + バリエーション
uv run -q scripts/generate_image.py \
  -p "Flower painting in this style" -r style.png -N 3 -o ~/Downloads/<名前>

# マルチターン開始（全モデル対応）
uv run -q scripts/generate_image.py \
  -p "A cozy cabin in the woods" -c -o ~/Downloads/<名前>

# マルチターン継続
uv run -q scripts/generate_image.py \
  -p "Add snow on the roof" --session ~/Downloads/<名前>/session_xxx.json -o ~/Downloads/<名前>

# Google 検索連携（nb3/pro）
uv run -q scripts/generate_image.py \
  -p "Accurate diagram of human heart" -g -o ~/Downloads/<名前>

# Image Search 連携（nb3 のみ）
uv run -q scripts/generate_image.py \
  -p "Latest iPhone model photo" --image-search -o ~/Downloads/<名前>

# Image Search + Google Search 同時使用（nb3 のみ）
uv run -q scripts/generate_image.py \
  -p "Photo of the latest Tesla model" --image-search -g -o ~/Downloads/<名前>

# テキスト入り画像（日本語）
uv run -q scripts/generate_image.py \
  -p 'A sign reading "ようこそ" in bold letters' -m nb3 -o ~/Downloads/<名前>

# Lite モデルで最速のドラフト生成（1K 専用）
uv run -q scripts/generate_image.py \
  -p "Quick draft sketch" -m lite -o ~/Downloads/<名前>

# 利用可能モデル一覧
uv run -q scripts/generate_image.py --list-models
```

### パラメータ一覧

| 引数 | 短縮 | デフォルト | 説明 |
|------|------|-----------|------|
| `--prompt` | `-p` | **必須** | テキストプロンプト（`--list-models` 時のみ省略可） |
| `--list-models` | | - | 利用可能モデル一覧を表示 |
| `--model` | `-m` | `nb3` | `nb3`（推奨）, `pro`, `lite`。`flash2` は `nb3` の別名 |
| `--input-image` | `-i` | なし | 編集用入力画像パス（複数指定可。`-r` と合計14枚・70MB まで） |
| `--reference` | `-r` | なし | スタイル/構図リファレンス画像パス（複数指定可。`-i` と合計14枚・70MB まで） |
| `--num-images` | `-N` | `1` | 生成する画像の枚数（最大10枚。マルチターン時は指定不可） |
| `--output-dir` | `-o` | `.` | 出力ディレクトリ |
| `--output-name` | `-n` | 自動 | 出力ファイル名（拡張子なし。既存ファイルは上書きせず `_2` の連番を付与） |
| `--aspect-ratio` | `-a` | `1:1` | アスペクト比。`-i` があるときの既定は入力画像の比率 |
| `--image-size` | `-s` | なし | 解像度（nb3: 1K/2K/4K/8K, pro: 1K/2K/4K, lite: 1K のみ） |
| `--thinking-level` | `-t` | なし | 思考レベル（nb3: minimal/medium/high, pro: low/high, lite: minimal/high） |
| `--google-search` | `-g` | なし | Google 検索連携（nb3/pro） |
| `--image-search` | | なし | Image Search 連携を有効化（nb3 のみ。`-g` と併用可） |
| `--chat` | `-c` | なし | マルチターン新規セッション（nb3/pro/lite） |
| `--session` | | なし | セッション JSON パス（既存セッションを継続。v2 形式のみ継続可、旧形式は `-c` で新規開始） |
| `--timeout` | | 120 | タイムアウト秒（4K / 8K は自動 420s。実際に API へ伝播） |

デフォルト列はビルトインの既定値です。`config.json` を置くと `model` / `aspect_ratio` / `output_dir` / `num_images` / `timeout` / `thinking_level` のデフォルトを上書きでき、CLI 引数はさらにそれより優先されます。

### アスペクト比

**全モデル共通**: `1:1` `3:2` `2:3` `3:4` `4:3` `4:5` `5:4` `9:16` `16:9` `21:9`

**nb3 のみ**: `1:4` `4:1` `1:8` `8:1`

---

## 設定ファイル（config.json）

スキルディレクトリ直下に `config.json` を作成すると、デフォルト値を変更できます。ファイルが存在しない場合はビルトインデフォルトが使われます。**CLI 引数は常に config.json より優先**されます。

### 設定可能なキー

| キー | 型 | デフォルト | 説明 |
|------|-----|-----------|------|
| `model` | `"nb3"` / `"pro"` / `"lite"` | `"nb3"` | デフォルトモデル |
| `aspect_ratio` | string | `"1:1"` | デフォルトアスペクト比 |
| `output_dir` | string | `"."` | デフォルト出力ディレクトリ |
| `num_images` | int (1-10) | `1` | デフォルト生成枚数（マルチターン時は 1 に丸められます） |
| `timeout` | int | `120` | デフォルトタイムアウト秒数 |
| `thinking_level` | string / null | `null` | デフォルト思考レベル |
| `negative_constraints` | string | `""`（空文字） | **既定は付加しない**。文字列を設定した場合のみ全プロンプト末尾に付加する opt-in 方式。例: `"Avoid: low quality, blurry, deformed hands, watermark."` |

### 設定例

常に Pro モデル・16:9・出力先を固定にしたい場合:

```json
{
  "model": "pro",
  "aspect_ratio": "16:9",
  "output_dir": "/path/to/output"
}
```

毎回3枚バリエーションを生成したい場合:

```json
{
  "num_images": 3
}
```

ネガティブプロンプトを常時付加したい場合（既定は空文字＝付加しない。opt-in）:

```json
{
  "negative_constraints": "Avoid: low quality, blurry, deformed hands, watermark."
}
```

必要なキーだけ記述すれば OK です。未指定のキーはビルトインデフォルトが使われます。表にないキーを書くと警告を出して無視され、JSON が壊れている場合も警告のうえビルトインデフォルトで続行します。

---

## トラブルシューティング

| 問題 | 解決策 |
|------|--------|
| API キーエラー | 「2. 環境変数に設定」の確認コマンド（`True` / `False` だけを返す）で設定を確認（`GOOGLE_API_KEY` でも可） |
| 権限エラー (403) | API キーが無効か、クォータ超過。[AI Studio](https://aistudio.google.com/apikey) でキーを確認 |
| 不正なリクエスト (400) | プロンプトとパラメータを確認（極端に長いプロンプト・不正な組み合わせなど） |
| モデルが見つからない (404) | `--list-models` でモデル ID を確認し、スクリプトの `MODEL_SPECS` を更新 |
| モデルが対応しない指定でエラー | `-s` / `-a` / `-g` / `--image-search` / `-t` はモデルごとに受理値が違う（例: lite は 1K のみ・検索連携なし、Image Search は nb3 のみ）。エラーメッセージに有効値が出る |
| 画像が生成されない | プロンプトが安全フィルターに引っかかった可能性。内容を変更して再試行（終了コード 2） |
| レート制限 (429) | 自動リトライ（最大3回、指数バックオフ）。頻発する場合は時間を空ける |
| `-N` の一部が失敗する | 失敗した枚だけ警告を出して残りを継続。全滅した場合のみ終了コード 2 |
| 4K / 8K がタイムアウト | `--timeout 600` で延長（デフォルトは 4K / 8K 時自動 420s） |
| 画像が多すぎる / 大きすぎる | `-i` と `-r` の合計は14枚まで、合計ファイルサイズは 70MB まで |
| `--chat` と `--session` を同時指定 | 排他。新規は `-c`、継続は `--session` のみを指定 |
| マルチターンで `-N` が使えない | 1 ターン 1 枚が原則。`-N 2` 以上を明示するとエラー（`config.json` の `num_images` は 1 に丸められる） |
| 旧形式セッションは継続できない | `history` キー方式（`generate_content` 世代）のセッションは非対応。`-c` で新規セッションを開始 |
| セッションファイルの形式が不正 | v2 形式のキー欠落・JSON 破損。`-c` で新規セッションを開始 |
| セッション継続時に 404 エラー | サーバー側の保持期限切れの可能性（Paid Tier 55日 / Free Tier 1日）。`-c` で新規セッションを開始 |
| パッケージ未インストール / Import error | `python3` 直呼びをやめ、`uv run -q scripts/generate_image.py ...` で実行（依存は PEP 723 ヘッダーから解決） |
| `uv` が見つからない | uv を導入（https://docs.astral.sh/uv/ ）。`python` / `python3` の直呼びは使わない |
| config.json が無視される | スキルディレクトリ直下（`SKILL.md` と同階層）に配置されているか確認。表にないキーは警告のうえ無視される |

終了コード: `0` 正常 / `1` 引数・環境エラー（API キー未設定、不正なパラメータ、ファイル不備など） / `2` 生成失敗（API エラー、画像が返らない） / `130` ユーザー中断（Ctrl-C）。

---

## ファイル構成

```
gen-nanobanana-images/
├── SKILL.md                        # スキル定義（Claude Code が読む）
├── config.json                     # デフォルト設定（任意、なくても動作可）
├── scripts/
│   └── generate_image.py           # メイン CLI スクリプト
├── references/
│   ├── api-reference.md            # API 仕様・エラーコード詳細
│   ├── cli-and-config.md           # CLI フラグ・制約・config.json
│   ├── editing-and-style-reference.md  # 画像編集とスタイル参照
│   ├── multi-turn-and-grounding.md # マルチターンと検索連携
│   ├── parameter-collection.md     # 対話でのパラメータ収集
│   └── prompt-engineering.md       # プロンプト最適化ガイド
└── requirements.txt                # Python 依存パッケージ
```

