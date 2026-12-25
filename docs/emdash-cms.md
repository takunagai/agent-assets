# emdash-cms

**EmDash**（Cloudflare 発の TypeScript / Astro ベース CMS。WordPress の精神的後継・MIT ライセンス）の導入判断・セットアップ・構成・更新・運用スキルです。管理画面（Portable Text エディタ・スキーマビルダー・メディア管理）と、Astro プロジェクトへのコンテンツ配信を 1 パッケージで担う CMS を対象に、導入するかの判断、新規サイト作成、既存 Astro への統合、1.x への更新、コンテンツモデリング、プラグイン開発、メール・フォーム、WordPress 移行までを扱います。

---

## 適用範囲と鮮度に関する注意

本スキルは **emdash 1.8.0（2026-12-14 リリース）/ 2026-12-24 確認**を基準としています。1.0.1 以降は semver に従い、破壊的変更はメジャー版だけに入ります。マイナー版の差では止まらず、使う API だけを公式の資料で確かめて進めます。

```bash
pnpm view emdash version          # 現行の最新版を確認
pnpm view create-emdash version   # スキャフォールダも同時に確認
```

API の細部は公式の資料（https://docs.emdashcms.com と、プロジェクトに入る公式スキル）を正本にし、本スキルは構成の選び方・落とし穴・日本語での案内を受け持ちます。

> デプロイの実行自体は Astro + Cloudflare Workers 構成なので、既存スキル `deploy-astro-cloudflare` に委譲します。本スキルは構成まで、デプロイ操作はそちらが担当します。

---

## 発動トリガー

自然言語で依頼すると発動します。ざっくりした依頼でも動きますが、**構成・制約・目的を具体的に添えるほど手戻りが減ります**。以下は実際に使える指示のサンプルです。

### セットアップ・構成

- 「このサイトに EmDash を入れるべきか判断して」
- 「既存の Astro サイトに EmDash を統合する計画を立てて」
- 「EmDash を最新版に上げて」
- 「EmDash で新規サイトを作って。Cloudflare 構成、D1 と R2 を使う、テンプレートは blog で」
- 「既存の Astro 7 プロジェクトに EmDash を統合して。DB は D1、メディアは R2、Tailwind 4 も入れて」
- 「Cloudflare の設定ファイルを作って。D1・R2・KV キャッシュ・cron トリガーを全部入れて、互換日付は今日の日付で」
- 「本番は Hyperdrive 経由で既存の PostgreSQL を使いたい。設定を変更して」
- 「Cloudflare 無料プランで運用したい。sandboxed プラグインを使わない構成にして」

### コンテンツモデリング・クエリ

- 「『実績』コレクションを作りたい。フィールドはタイトル・スラッグ・サムネイル画像・本文（Portable Text）・公開日・クライアント名・タグ。管理画面での作り方を手順で教えて」
- 「投稿一覧ページを作って。公開済みだけ、公開日の降順、1 ページ 10 件でページネーションつき」
- 「タグ『typescript』で絞り込んだ記事一覧を取得するコードを書いて」
- 「スキーマを変更したので型を再生成して、型エラーが出ている箇所を直して」
- 「EmDash のフィールド型は何がある？ ACF のリピーターに相当するものはどれ？」

### Portable Text・レンダリング

- 「記事詳細ページで本文をレンダリングして。見出しに id を振って目次を作れるようにしたい」
- 「Portable Text にカスタムの『注意書き』ブロックを追加して、Astro コンポーネントで描画して」
- 「YouTube 埋め込みブロックを Portable Text に追加したい。プラグインで提供する形にして」

### 認証

- 「管理者だけが見られるダッシュボードページを作って。ロールが Editor 未満ならトップにリダイレクト」
- 「GitHub と Google の OAuth ログインを有効にして」
- 「passkey ログインを試したい。ローカルでの動作確認手順を教えて」

### プラグイン開発

- 「記事が公開されたら Slack に通知する EmDash プラグインを作って。sandboxed と native のどちらが適切か判断してから実装して」
- 「閲覧数カウンターのプラグインを作って。KV に保存、管理画面に集計ページを出す」
- 「このプラグインの hook が発火しない。capability の宣言漏れがないか見て」
- 「sandboxed プラグインをplugin registry に公開したい。manifest の書き方と bundle・publish の手順を教えて」

### メール・フォーム

- 「問い合わせフォームを追加して。Turnstile でスパム対策、送信されたら info@ 宛に通知メール、送信者には自動返信」
- 「Cloudflare Email Service を有効化して、EmDash からメールが送れるところまで設定して」
- 「magic link ログインのメールが届かない。メールトランスポートの設定を確認して」
- 「フォームの送信データを CSV でエクスポートしたい」

### WordPress 移行

- 「この WordPress サイトを EmDash に移行できるか判定して。プラグイン一覧はこれ（貼り付け）」
- 「WXR ファイルをエクスポートしたので、EmDash にインポートする手順を教えて。ACF のフィールドも移行したい」
- 「移行後、旧 URL からのリダイレクトを Cloudflare 側に設定して」
- 「Gutenberg のカスタムブロックが htmlBlock に落ちている。Portable Text コンポーネント化して」

### 運用・トラブルシュート

- 「本番でメール送信が『Email is not configured』になる。原因を調べて直して」
- 「スキーマとコードの整合性を確認して」（Cloudflare 構成では、型の確認とビルドで代替）
- 「Claude Desktop から自サイトの EmDash を操作したい。MCP の接続設定を教えて」
- 「EmDash の最新版が出ていないか確認して、このプロジェクトのコードに影響する変更があれば教えて」

> [!tip] 指示に添えると精度が上がる情報
> **プラットフォーム**（Cloudflare / Node）、**プラン**（無料 / Workers Paid ─ sandboxed プラグインの可否と、メールを送れる相手が変わる）、**既存プロジェクトか新規か**、**実現したいことの目的**（「フォームがほしい」ではなく「問い合わせを受けてメールで通知したい」）。この 4 つがあると、選択肢の提示ではなく実装に直行できます。

---

## 推奨モデル・エフォート（起動時の目安）

構成が決まっている新規作成と統合は Sonnet、導入の判断・プラグイン開発・WordPress 移行・不達の調査は Opus を勧めます。どちらも effort は medium から始め、取りこぼしが出たら high に上げます。

---

## できること一覧

| カテゴリ | 内容 |
|---|---|
| 導入の判断 | サイトの性質（更新の多さ・EC や会員制の有無）から、入れるか・一部のコレクションだけ移すかを決める |
| セットアップ | `pnpm create emdash@latest` での新規サイト作成、既存 Astro サイトへの統合（`cloudflare.config.ts`、`react()`、`src/live.config.ts`、Worker の入口） |
| 更新 | `upgrade-emdash` での版上げ、0.x から 1.x への破壊的変更の確認、マイグレーション前のバックアップ |
| コンテンツモデリング | 管理画面・`emdash schema`・seed でのスキーマ定義、型の自動生成、17 種のフィールド型 |
| クエリと Portable Text | `getEmDashCollection` / `getEmDashEntry` でのデータ取得、`<PortableText />`（`emdash/ui`）でのレンダリング |
| 認証 | `Astro.locals.user` によるユーザー判定、5 段階ロール、パスキー・外部ログイン・マジックリンク・Cloudflare Access |
| プラグイン開発（2 形式） | sandboxed（隔離して動く。plugin registry で配布）／ native（サイトと同じプロセス。React の管理画面など）の使い分けと実装 |
| メール | `cloudflareEmail()`（Cloudflare Email Service）か、本体に内蔵の SMTP。自作の配信プラグイン |
| フォーム | 公式 `@emdash-cms/plugin-forms`（スパム対策・CSV / JSON の書き出し・通知・自動返信） |
| WordPress 移行 | 移行できるかの判定、管理画面からの取り込み（`emdash-exporter` / WXR）、Gutenberg → Portable Text 変換 |
| MCP サーバー | サイトの操作用（`/_emdash/api/mcp`）とドキュメント検索用（`search_docs` のみ）の 2 種 |
| デプロイ連携 | `deploy-astro-cloudflare` への案内、マイグレーション・バックアップ・プレビュー・秘密の扱いの注意点 |

---

## 技術スタック前提

| パッケージ | 版 | 備考 |
|---|---|---|
| emdash / @emdash-cms/cloudflare | 1.8.x | 2 つは同じ版に揃える。npm の `emdash@1.0.0` は誤公開（deprecated） |
| astro | 6 以上（雛形は `^7.5.0`） | |
| @astrojs/cloudflare | 15.x（astro `^7.5.0` が要る） | 14.x + `wrangler.jsonc` で動いている既存サイトは、そのままでよい |
| @astrojs/react・react・react-dom | 必須 | 管理画面が React |
| cf | 1.x | アダプター 15 のデプロイと資源の操作 |
| Node.js | 22.16 以上（Astro 7.4 以降を使うなら 22.23.4 以上） | |

`@emdash-cms/plugin-forms` などのプラグインは、本体と別の版番号を持ちます。Cloudflare 構成では D1（DB）・R2（メディア）が既定です。KV はオブジェクトキャッシュ用（任意）、`LOADER` バインディングは sandboxed プラグインを使うときだけ要ります。

---

## ファイル構成

```
skills/emdash-cms/
├── SKILL.md                        # スキル定義（動作の正本。本ファイルはこの写像）
└── references/                     # SKILL.md から参照する詳細資料
    ├── cli.md                      # emdash CLI の選び方と間違えやすい所・終了コード
    ├── plugin-development.md       # 形式の選び方・最小コード例・capability とフック・配布
    ├── email-and-forms.md          # 配信役（cloudflareEmail / 内蔵 SMTP）・Forms・届かないとき
    ├── wordpress-migration.md      # 移行可否の判定・取り込み元の選び方・手順・変換の仕様
    └── cloudflare-deploy.md        # 設定ファイル（アダプター 15 / 14）・Worker の入口・DB・秘密・バックアップ
```

各 references は SKILL.md 本文からトピック単位で参照されます。人間が個別に読む場合も、まず SKILL.md で全体像を掴んでから該当ファイルに入ると迷いません。

---

## MCP 連携

Cloudflare 側の仕様確認と資源の一覧は `cloudflare` MCP でもよく、作成と変更は CLI で行います。

---

## WordPress 移行の適用範囲（受注前に必ず読む）

**「WordPress から EmDash に移行して」で運べるのはコンテンツ（データ）だけです。サイトそのものは移行できません。** カスタマイズが重いサイトほど、移行後に残る手作業が増えます。案件の見積もりを出す前に、ここで適用範囲を判定してください。

### 移行されるもの / 作り直しになるもの

| | 内容 |
|---|---|
| **自動で移行される** | 投稿・固定ページ・カスタム投稿タイプ、メディア（コンテンツ内 URL の書き換え込み）、カテゴリ / タグ（階層保持）、著者、メニュー、再利用ブロック |
| **`emdash-exporter` 1.2.0 以上を使ったときだけ移る** | **ACF などのカスタムフィールド**（移行先に対応するフィールドがある場合。繰り返しや関連は JSON で入る）、Yoast / Rank Math のタイトルと説明、コメント、サイト名・ロゴ。**WXR ファイルでは移りません** |
| **作り直し（互換レイヤーなし）** | **テーマ** ─ PHP テンプレートは Astro プロジェクトとして全面書き直し（EmDash のテーマ = Astro サイトそのもの）／**プラグイン** ─ PHP プラグインは 1 行も動かない。EmDash プラグイン（TypeScript）として書き直し／**ショートコード** ─ 変換対象外。Portable Text のカスタムブロックとして手で作る／**リダイレクト** ─ 取り込みでは作られない。旧 URL の一覧から自分で登録する |

### プラグインの種類ごとの難易度

「プラグインが多い」だけでは判定できません。**何をするプラグインか**で難易度が割れます。

| プラグインの種類 | 実態 |
|---|---|
| ACF・SEO 系（コンテンツにデータを足すもの） | **`emdash-exporter` 1.2.0 以上を使ったときだけ**データが運ばれる。WordPress にプラグインを入れられるかを、見積もりの前に確かめる。繰り返し・関連・画像の値は、テンプレート側の手直しが残る |
| フォーム・アナリティクス・管理画面拡張 | 書き直しだが移植しやすい。フォームは公式 `@emdash-cms/plugin-forms` で置換できる |
| カスタム Gutenberg ブロック提供系 | 未知ブロックは `htmlBlock`（生 HTML）に落ちる。保存された HTML があれば表示は残るが、サーバー側で描くブロックは何も表示されない。編集できる形にするには、EmDash 側でコンポーネント化が要る |
| WooCommerce・マルチサイト・コアにパッチを当てる系 | 本スキルでは移行対象外と判定する |

> [!warning] ページビルダー製サイト（Elementor / Divi / WPBakery）は移行ではなく再構築
> これらのコンテンツは Gutenberg ブロックではなく独自のショートコード・メタに格納されているため、Portable Text へまともに変換されません。「カスタマイズが重い WordPress」の受託案件では最頻出のパターンです。**インポーターに通す前に検出し、移行ではなく再構築として見積もる**必要があります。

### 受注前チェックリスト

1. **エディタの確認** ─ Gutenberg か、Classic Editor か、ページビルダーか。ページビルダーなら移行ではなく再構築として扱う
2. **プラグインの棚卸し** ─ 有効なプラグインを全件リストアップし、上表の 4 分類に振り分ける。「WooCommerce・マルチサイト」系が含まれるなら対象外と判断する
3. **コンテンツ資産と機能の比率** ─ 記事数が多く ACF でフィールドを積んでいる程度なら、`emdash-exporter` を使える前提で移行の旨味が大きい。EC・会員制・LP 群が主体なら再構築
4. **テーマの作り込み量を工数化** ─ テーマは必ず Astro で書き直しになるため、ここは移行工数ではなく**新規制作工数**として見積もる
5. **ショートコード・カスタムブロックの洗い出し** ─ 1 種類ごとに Portable Text コンポーネントの実装工数が発生する

**うまくいく典型**: コンテンツ資産は厚いが、機能はブログ / コーポレートサイト相当。
**うまくいかない典型**: EC・会員制・ページビルダー製の LP 群 ─ これは移行ではなく再構築案件です。

この判定フローは実行側にも実装済みです（`skills/emdash-cms/references/wordpress-migration.md` の「移行可否の事前判定」）。エージェントがインポート前に同じ観点で自己判定します。

詳細な変換仕様（Gutenberg ブロック対応表・ステータスの対応・リダイレクト・WordPress → EmDash の対応表）は `skills/emdash-cms/references/wordpress-migration.md` を参照してください。

---

## 制約・注意

- **アダプター 15 は `wrangler.jsonc` を読みません**。`cloudflare.config.ts` が無いとビルドが止まります。14 で動いている既存サイトはそのまま使え、15 への移行は別の作業として扱います。
- **Workers Free の制約**: sandboxed プラグインが動かず、Cloudflare Email Service は検証済みの宛先にしか送れず、CPU 時間の上限で管理画面の操作が失敗する報告があります。Workers Paid を勧めます。
- **WXR では、ACF・SEO・コメント・サイト設定が移りません**。要るなら `emdash-exporter` 1.2.0 以上を使います。exporter では、パスワード保護の記事が保護の外れた状態で届くので、公開前に確かめます。
- **プラグインのフックは、capability の宣言が無いと無言で動きません**。ビルドもインストールも成功するので、サーバーのログの `skipping` を見ます。
- **秘密の値（暗号化キー・SMTP のパスワード・移行キーなど）はエージェントが扱いません**。生成と入力は、案内に沿ってご自身で行ってください。
- **1.4.0 以降は、CMS を読むページに `Cache-Control: no-cache` が付きません**。必要ならページで付けます。
- **Astro の `i18n` 設定が無いと、新規の記事が English になります**。日本語だけのサイトは `defaultLocale: "ja"` を設定します。
- アダプター 14 + `wrangler.jsonc` で emdash 1.8 をビルドすることは、実機では確かめていません（公式ドキュメントに基づく記述です）。

---

## 関連スキル

| スキル | 関係 |
|---|---|
| `deploy-astro-cloudflare` | 本スキルはコンテンツ・プラグイン等の構成までを担当し、Cloudflare Workers への実デプロイ操作はこちらに委譲する |
| `astro-code-review` | EmDash 統合後の Astro コード（integration 設定・コンポーネント）のレビューに使う |

---

## 外部リファレンス

- [EmDash リポジトリ / releases](https://github.com/emdash-cms/emdash)
- [EmDash ドキュメント](https://docs.emdashcms.com)（ドキュメント検索 MCP: `https://docs.emdashcms.com/mcp`）
- [WordPress エクスポーター（emdash-exporter）](https://github.com/emdash-cms/wp-emdash)
- [Cloudflare Email Service](https://developers.cloudflare.com/email-service/)
