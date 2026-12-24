---
name: astro-code-review
version: "3.2.0"
astro: "^7.0.0"
cloudflare: "@astrojs/cloudflare ^15.0.0"
description: "Astro 7+ コードレビュースキル。Astroプロジェクト（Cloudflare Workers デプロイ対応）のコードを体系的にレビューし、ベストプラクティス違反・パフォーマンス問題・アクセシビリティ欠陥・型安全性の欠如・レガシー API（Astro 5/6 時代の削除済みパターン）・Astro 7 移行問題（Rust コンパイラの HTML 厳格化・Sätteri・src/fetch.ts 予約名）・依存のセキュリティ勧告（astro / sharp の版）を検出して改善提案を行う。『Astroのコードをレビューして』『このAstroコンポーネントをチェックして』『Astroプロジェクトの品質を確認して』『Astro review』などのリクエストで発動。"
---

# Astro Code Review Skill

**Astro 7+（GA）専用** のコードレビュースキル。Cloudflare Workers をメインデプロイ先として想定（Cloudflare Pages サポートはアダプター v13 で廃止済み ─ デプロイ先は static assets 付き Workers 一本）。

> **注意**: このスキルは Astro 7 以降を対象としています。Astro 5.x / 6.x 時代の削除済み API（レガシー API）はレガシー検出として、6 → 7 の破壊的変更は Astro 7 移行チェックとして、二層で検出します。

## 対応環境

| 項目 | バージョン |
|------|-----------|
| Astro | 7 系（確認時の最新は 7.5.3）。7.2.8 未満は Critical、7.4.7 未満は Warning（既知の勧告。観点 13） |
| Node.js | astro の解決版の engines に合わせる（7.4.2 以降は `>=22.23.4`、7.4.0〜7.4.1 は `>=22.22.0`、7.3 系までは `>=22.12.0`） |
| デプロイ先 | Cloudflare Workers（static assets 付き。Pages は非対応） |
| アダプター | @astrojs/cloudflare v15 が基準（`astro ^7.5.0`、設定は `cloudflare.config.ts`、CLI は `cf`）。v14（`wrangler ^4.125.0`）のプロジェクトも検査し、v15 への移行を Warning で勧める |
| Zod | 4.x（`import { z } from 'astro/zod'`） |

版は 2026-12-24 に `npm view` で確認。

## 目的

- Astro固有のベストプラクティス違反を検出
- パフォーマンス問題の早期発見
- アクセシビリティ・SEOの品質確保
- 型安全性の向上
- **レガシー API（Astro 5/6 で削除済みパターン）の検出と修正ガイダンス**
- **Astro 7 移行問題の検出（Rust コンパイラの HTML 厳格化・Sätteri・src/fetch.ts 予約名ほか）**
- **Cloudflare Workers デプロイの最適化**
- **依存のセキュリティ勧告の検出（lockfile で解決された astro / sharp / `@astrojs/markdown-remark` の版）**

## 発動条件（優先順位順）

1. **明示的呼び出し**: `/astro-code-review` コマンド
2. **Astroキーワード + レビュー意図**: 「Astroのコードをチェック」「Astroコンポーネントをレビュー」
3. **`.astro`ファイル指定 + レビュー意図**: 「src/pages/index.astro をレビュー」
4. **プロジェクト判定**: `astro.config.mjs` 存在 + 「コードレビューして」

## 使用方法

```bash
/astro-code-review                              # カレントディレクトリの全.astroファイル
/astro-code-review src/pages/                   # 指定ディレクトリ配下
/astro-code-review src/components/Header.astro  # 特定ファイル
/astro-code-review --severity=critical          # Criticalのみ検出
/astro-code-review --fix                        # 安全な自動修正を適用
```

## レビュー観点（13カテゴリ）

観点 1〜9 はバージョン非依存の普遍的なベストプラクティス。観点 10 は Astro 5 → 6 で削除されたレガシー API 検出、観点 11 は Astro 6 → 7 の移行問題、観点 12 は Cloudflare Workers デプロイ検証、観点 13 は依存・セキュリティ勧告（package.json と lockfile で判定）。

- **観点 1〜9（Island / TypeScript / 画像 / コンポーネント / データ取得 / SEO / a11y / セキュリティ / パフォーマンス）の検出対象・ルール表・修正例**: [references/review-criteria.md](references/review-criteria.md) を Read してから Step 2 の静的解析を行う
- **観点 10〜13（レガシー API 5→6 / Astro 7 移行 / Cloudflare Workers デプロイ検証 / 依存・セキュリティ勧告）の検出対象と修正例**: [references/migration-checks.md](references/migration-checks.md) を Read（Zod 4 / CSP / Live Collections を移行対象と誤検出しない注意を含む）
- 観点 13 の分担: 本スキルは package.json と lockfile を Read で読むだけで、`pnpm audit` 等は実行しない。レポートで audit の実行をユーザーに促す
- 観点 12 の分担: デプロイの実行手順は姉妹スキル `deploy-astro-cloudflare` の担当。本スキルは検出に徹する

---

## 重要度分類

| レベル | 説明 | 対応 |
|--------|------|------|
| **Critical** | セキュリティ脆弱性、必須a11y違反 | 即時修正必須 |
| **Warning** | パフォーマンス問題、推奨パターン逸脱 | 優先的に修正 |
| **Info** | ベストプラクティス提案、最適化機会 | 検討推奨 |

ラベル体系: **[Legacy]** = Astro 5 → 6 で削除された API（観点 10）。**[Astro 7]** = Astro 6 → 7 の移行問題（観点 11）。**[Cloudflare]** = Workers デプロイ検証（観点 12）。**[Deps]** = 依存・セキュリティ勧告（観点 13。package.json の範囲指定ではなく lockfile の解決版で判定）。

### Critical（即時対応必須）
- `set:html` での未サニタイズデータ使用
- `alt` 属性の欠如
- `<html lang>` の欠如
- `getEntry()` の戻り値の undefined チェック欠如
- クライアントへの機密情報漏洩（秘密の値を `define:vars`・属性・`client:*` の props・`set:html` に渡す）
- `security.csp.directives` に `script-src` / `style-src`（`-elem` / `-attr` を含む）がある（設定エラーで起動もビルドもできない）
- **[Legacy]** `Astro.glob()` の使用
- **[Legacy]** `<ViewTransitions />` の使用
- **[Legacy]** `src/content/config.ts`（旧パス）/ `entry.render()` の使用
- **[Astro 7]** 未クローズタグ（Rust コンパイラでビルド不能）
- **[Cloudflare]** `Astro.locals.runtime` の使用
- **[Cloudflare]** Workers で動かない Node.js の API の呼び出し（観点 12 の判定による。`node:path` や `node:crypto` は対象外）
- **[Cloudflare]** v15 で Wrangler の設定ファイルだけがあり、`cloudflare.config.ts` が無い（ビルドが失敗する）
- **[Deps]** lockfile で解決された astro が 7.2.8 未満（GHSA-26w7-cxv4-gfx2 ─ AVIF 画像最適化経由の RCE）

### Warning（改善推奨）
- 不適切な `client:*` ディレクティブ選択
- Props 型定義の欠如
- `<Image />` コンポーネント未使用
- `<title>` / `<meta description>` の欠如
- エラーハンドリングの不足
- 秘密を `import.meta.env` で読んでいる（値がサーバー側のビルド出力に埋め込まれる）
- **[Legacy]** legacy Content Collections API の使用
- **[Legacy]** `import { z } from 'astro:content'`
- **[Astro 7]** 不正ネスト（`<p>` 内の `<div>` 等。そのまま出力され、表示が崩れることがある）
- **[Astro 7]** `markdown.remarkPlugins` / `rehypePlugins` / `remarkRehype` 使用（7.0 から非推奨。警告は出るが動く。`@astrojs/markdown-remark` が必須）
- **[Astro 7]** `src/fetch.ts` の予約名衝突
- **[Astro 7]** `getContainerRenderer` の旧 import 経路 / `@astrojs/db` / `astro:transitions` 内部 API
- **[Cloudflare]** オンデマンド描画を使うのに、アダプターが未設定か v13 以前
- **[Cloudflare]** アダプターの解決版が v14（v15 への移行を優先して勧める）
- **[Cloudflare]** `platformProxy` の残骸・`main` 旧値・`.assetsignore` の残骸・v15 での Wrangler の設定の残り（観点 12）
- **[Cloudflare]** v15 の設定の不備（古い `compatibilityDate`、`configPath`、`.gitignore` に `.cloudflare/` が無い）
- **[Cloudflare]** `prerender` 設定の最適化不足
- **[Deps]** lockfile の astro が既知の勧告に当たる（7.2.8 以上 7.4.7 未満。観点 13 の表）
- **[Deps]** lockfile の `sharp` の解決版（直接・間接）が 0.35.5 未満
- **[Deps]** TypeScript 7 系で `astro check` を使っている / Node の版の指定が astro の要件を下回る
- **[Deps]** `@astrojs/markdown-remark` の版が astro の解決版の peer 要件を満たさない（astro の更新を勧めるなら更新先の版と比べる）

### Info（ベストプラクティス提案）
- セマンティックHTML要素の活用
- Open Graph タグの追加
- 構造化データの追加
- コンポーネント分割の提案
- パフォーマンス最適化の機会
- **[Astro 7]** `compressHTML: 'jsx'` 既定化による表示差の可能性 / Vite 8 プラグイン対応
- **[Cloudflare]** CSP（`security.csp` ─ stable）設定の推奨
- **[Cloudflare]** Live Collections（stable）の活用機会
- **[Cloudflare]** KV / R2 / D1 / Route Caching（`cacheCloudflare()`）の活用機会
- **[Deps]** Starlight の peer（`astro` の範囲）を lockfile の astro 解決版が満たしていない

---

## 実行フロー【必須遵守】

### Step 1: 対象ファイル特定

```
パターン: **/*.astro
パス: 指定されたディレクトリ、または カレントディレクトリ
```

**設定とサーバー側のコード（観点 5・8・10〜12 用）:** 引数でファイルを 1 つだけ指定されたとき以外は、次も対象にする。無いものは飛ばす。
- `astro.config.*`、`src/content.config.ts`、`src/live.config.ts`、`src/content/config.ts`（旧）
- `cloudflare.config.ts`、`wrangler.json` / `wrangler.jsonc` / `wrangler.toml`、`public/.assetsignore`、`.gitignore`
- `src/middleware.ts`、`src/fetch.ts`、`src/actions/`、`src/pages/` 配下の `.ts` / `.js`
- `.github/workflows/`（デプロイのコマンドと Node の版）、`.nvmrc`、`.node-version`

`.env*`・`.dev.vars*` と秘密のファイルは開かない。変数名は、コードと設定の参照から読み取る。

**依存ファイル（観点 13 用）:** `.astro` に加えて、プロジェクトルートの `package.json` と lockfile（`pnpm-lock.yaml` / `package-lock.json` / `yarn.lock`）を Read し、[Deps] の判定に使う。版は lockfile の解決版で判定する（package.json の `^7.0.0` のような範囲指定では判定しない）。lockfile が無ければ [Deps] の版判定は「判定不能」と書き（メジャー版だけで決まる TypeScript 7 の項目は観点 13 の規則に従う）、`pnpm audit`（npm なら `npm audit`）の実行を促す

**判断ロジック:**
- 引数がファイルパス（`.astro`で終わる）→ そのファイルのみ対象
- 引数がディレクトリ → そのディレクトリ配下の全`.astro`ファイル
- 引数なし → カレントディレクトリから再帰検索

**ファイル数による分岐:**
- 0件 → エラー処理へ（Step 5参照）
- 1-20件 → 全ファイルを解析
- 21件以上 → ユーザーに確認（「{N}件のファイルが見つかりました。全て解析しますか？ディレクトリを絞り込むことも可能です。」）

---

### Step 2: 静的解析【並列実行可】

各`.astro`ファイルと、Step 1 の設定・サーバー側のコードに対し、以下のチェック項目を検査:

#### Critical チェック（必須）
- [ ] `set:html` に未サニタイズのユーザー入力がないか
- [ ] `<img>` タグに `alt` 属性があるか
- [ ] `<html>` タグに `lang` 属性があるか
- [ ] `getEntry()` の戻り値に undefined のチェックがあるか
- [ ] 秘密の値がクライアントへ渡っていないか（`define:vars`・属性・`client:*` の props・`set:html`）
- [ ] `security.csp.directives` に `script-src` / `style-src`（`-elem` / `-attr` を含む）が入っていないか
- [ ] **[Legacy]** `Astro.glob()` が使用されていないか
- [ ] **[Legacy]** `<ViewTransitions />` が使用されていないか
- [ ] **[Legacy]** `src/content/config.ts` ではなく `src/content.config.ts` を使用しているか
- [ ] **[Legacy]** `entry.render()` ではなく `render(entry)` を使用しているか
- [ ] **[Astro 7]** 未クローズタグがないか（v7 Rust コンパイラでビルド不能）
- [ ] **[Cloudflare]** `Astro.locals.runtime` が使用されていないか
- [ ] **[Cloudflare]** Workers で動かない Node.js の API を呼んでいないか（観点 12 の判定による。`node:path` や `node:crypto` は対象外）
- [ ] **[Cloudflare]** v15 で、Wrangler の設定ファイルだけがあり `cloudflare.config.ts` が無い状態でないか
- [ ] **[Deps]** lockfile で解決された astro が 7.2.8 以上か（未満なら GHSA-26w7-cxv4-gfx2。根拠に解決版を書く。lockfile が無ければ「判定不能」として audit を促す）

#### Warning チェック
- [ ] `client:load` が不適切に使用されていないか（重いコンポーネント、Below-the-fold）
- [ ] `interface Props` または `type Props` が定義されているか
- [ ] `<img>` の代わりに `<Image />` コンポーネントを使用しているか
- [ ] `<title>` と `<meta name="description">` が存在するか（ページファイルのみ）
- [ ] `getEntry()` の結果に対する 404 リダイレクト処理があるか
- [ ] 秘密を `import.meta.env` で読んでいないか（`astro:env/server` か `cloudflare:workers` の `env` へ）
- [ ] **[Astro 7]** 不正ネスト（`<p>` 内 `<div>` 等）がないか（そのまま出力され、表示が崩れることがある）
- [ ] **[Legacy]** `type: 'content'` / `type: 'data'` が使用されていないか
- [ ] **[Legacy]** `entry.slug` ではなく `entry.id` を使用しているか
- [ ] **[Legacy]** `import { z } from 'astro/zod'` を使用しているか（`astro:content` からの z import は不可）
- [ ] **[Astro 7]** `astro.config` の `markdown.remarkPlugins` / `rehypePlugins` / `remarkRehype`（7.0 から非推奨）が `markdown.processor: unified({...})` へ移行済みか、または Sätteri へ移行済みか
- [ ] **[Astro 7]** `src/fetch.ts` が advanced routing 目的か（意図しない予約名衝突がないか）
- [ ] **[Astro 7]** `@astrojs/db` / `astro:db`・`astro:transitions` 内部 API・旧 `getContainerRenderer` import が残っていないか
- [ ] **[Cloudflare]** オンデマンド描画を使うのに、アダプターが未設定か v13 以前でないか（全ページ静的なら指摘しない）
- [ ] **[Cloudflare]** アダプターの解決版が v14 でないか（v14 なら v15 への移行を優先して勧める。1 件だけ出す）
- [ ] **[Cloudflare]** `platformProxy` の残骸・`main` 旧値（`dist/_worker.js/index.js`。v14）・`public/.assetsignore` の残骸がないか
- [ ] **[Cloudflare]** v15 で、Wrangler の設定の残り（並んで残る設定ファイル、scripts や CI の `wrangler deploy` / `wrangler types` / `CLOUDFLARE_ENV`）がないか
- [ ] **[Cloudflare]** v15 で、`compatibilityDate` が `2026-08-04` 以降か / `configPath` を渡していないか / `.gitignore` に `.cloudflare/` があるか
- [ ] **[Cloudflare]** `compatibilityDate` が `2026-08-04` より前で Node.js の API を使うのに、`nodejs_compat` が無い状態でないか
- [ ] **[Cloudflare]** 静的にできるページが `prerender = false` になっていないか（`output: 'server'` なら静的なページに `prerender = true` があるか）
- [ ] **[Deps]** lockfile の astro が観点 13 の勧告の表に当たらないか（7.2.8 以上の分。1 件にまとめる）
- [ ] **[Deps]** lockfile の `sharp` の解決版（直接・間接）が 0.35.5 以上か（直接依存なら、コードが `sharp` を import しているかも grep で確認）
- [ ] **[Deps]** TypeScript 7 系で `astro check` / `@astrojs/check` を使っていないか
- [ ] **[Deps]** `.nvmrc`・`.node-version`・`engines`・CI の Node の版が astro の要件を満たすか
- [ ] **[Deps]** `@astrojs/markdown-remark` の版が astro の解決版の peer 要件を満たすか（astro 7.2.8 以前はパッチ版まで完全一致の指定、7.2.10 以降は `^7.3.0`。上の astro 7.2.8 未満の項目で astro の更新を勧めるときは、更新先の版と比べる）

#### Info チェック
- [ ] セマンティックHTML要素（`<main>`, `<nav>`, `<article>`）を使用しているか
- [ ] Open Graph タグが設定されているか
- [ ] 構造化データ（JSON-LD）が含まれているか
- [ ] 名前付きスロット `<slot name="...">` を活用しているか
- [ ] **[Astro 7]** `compressHTML` 既定変更（`'jsx'`）でインラインレイアウトに表示差が出ていないか / Vite 固有プラグインが Vite 8 対応か
- [ ] **[Cloudflare]** CSP が `security.csp` で有効化されているか（stable）
- [ ] **[Deps]** Starlight を使っているなら、その peer（`astro` の範囲）を lockfile の astro 解決版が満たすか

---

### Step 3: レポート生成【必須フォーマット】

検出した問題を以下の形式で整理。**このフォーマットを厳守すること。**

```markdown
# Astro Code Review Report

## 対象ファイル
- `src/pages/index.astro`
- `src/components/Header.astro`
（実際の対象ファイルを列挙）

---

## Critical Issues (即時対応必須)

### [C-001] alt属性の欠如
- **ファイル**: `src/components/Hero.astro:15`
- **カテゴリ**: Image Optimization / Accessibility
- **問題**: `<img>` タグに alt 属性がありません。スクリーンリーダーユーザーが画像の内容を理解できません。
- **修正前**:
  ```astro
  <img src={heroImage} />
  ```
- **修正後**:
  ```astro
  <img src={heroImage} alt="メインビジュアル: 製品の特徴を示す図解" />
  ```
- **参照**: [Astro Image Guide](https://docs.astro.build/en/guides/images/)

（問題がない場合は「Critical Issues はありません」と明記）

---

## Warnings (改善推奨)

### [W-001] Props型定義の欠如
- **ファイル**: `src/components/Card.astro:1-5`
- **カテゴリ**: TypeScript
- **問題**: Props の型定義がありません。型安全性が低下し、IDE の補完も効きません。
- **推奨**: `interface Props` を frontmatter 内で定義してください。
- **修正例**:
  ```astro
  ---
  interface Props {
    title: string;
    description?: string;
  }
  const { title, description } = Astro.props;
  ---
  ```
- **参照**: [Astro TypeScript Guide](https://docs.astro.build/en/guides/typescript/)

（問題がない場合は「Warnings はありません」と明記）

---

## Info (ベストプラクティス提案)

### [I-001] Open Graphタグの追加推奨
- **ファイル**: `src/pages/index.astro`
- **カテゴリ**: SEO
- **提案**: SNSでシェアされた際の表示を改善するため、OGPタグの追加を推奨します。
- **メリット**: Twitter/Facebook等でのシェア時にリッチなプレビューが表示されます。
- **実装例**:
  ```astro
  <meta property="og:title" content={title} />
  <meta property="og:description" content={description} />
  <meta property="og:image" content={ogImage} />
  ```
- **参照**: [Astro SEO Guide](https://docs.astro.build/en/guides/seo/)

（提案がない場合は「追加の提案はありません」と明記）

---

## Good Practices Found

以下の良い実装パターンが確認されました：

- **TypeScript活用**: `src/components/Button.astro` で Props インターフェースが適切に定義されています
- **画像最適化**: `src/components/Gallery.astro` で `<Image />` コンポーネントが使用されています
- **アクセシビリティ**: `src/layouts/Base.astro` で `<html lang="ja">` が設定されています

（良い実装がない場合もこのセクションは省略せず、「特筆すべき Good Practices は見つかりませんでした」と記載）

---

## サマリー

### 問題数集計

| カテゴリ | Critical | Warning | Info |
|----------|----------|---------|------|
| Island Architecture | 0 | 1 | 0 |
| TypeScript | 0 | 2 | 0 |
| Image Optimization | 1 | 1 | 0 |
| Component Design | 0 | 0 | 1 |
| Data Fetching | 1 | 0 | 0 |
| SEO | 0 | 1 | 1 |
| Accessibility | 1 | 0 | 0 |
| Security | 0 | 0 | 0 |
| Performance | 0 | 0 | 1 |
| **Legacy API (5→6)** | 0 | 0 | 0 |
| **Astro 7 Migration (6→7)** | 0 | 0 | 0 |
| **Cloudflare** | 0 | 0 | 0 |
| **Dependencies (Deps)** | 0 | 0 | 0 |
| **合計** | **3** | **5** | **3** |

### 総合評価

| 評価項目 | 状態 |
|----------|------|
| セキュリティ | 良好 |
| アクセシビリティ | 要対応（Critical 1件） |
| パフォーマンス | 要改善 |
| 型安全性 | 要改善 |
| SEO | 要改善 |
| レガシー API (5→6) | 良好 |
| Astro 7 移行 (6→7) | 良好 |
| Cloudflare 対応 | 良好 |
| 依存・セキュリティ勧告 | 良好 |

---

## 参考資料

### Astro 7
- [Astro 公式ドキュメント](https://docs.astro.build/)
- [Astro 7 リリース記事](https://astro.build/blog/astro-7/)
- [Astro v7 Upgrade Guide](https://docs.astro.build/en/guides/upgrade-to/v7/)
- [Astro v6 Upgrade Guide（5→6 レガシー検出の出典）](https://docs.astro.build/en/guides/upgrade-to/v6/)
- [Island Architecture](https://docs.astro.build/en/concepts/islands/)
- [TypeScript Guide](https://docs.astro.build/en/guides/typescript/)
- [Image Guide](https://docs.astro.build/en/guides/images/)
- [Content Collections](https://docs.astro.build/en/guides/content-collections/)
- [CSP Configuration (security.csp)](https://docs.astro.build/en/reference/configuration-reference/#securitycsp)

### Cloudflare
- [Cloudflare Adapter](https://docs.astro.build/en/guides/integrations-guide/cloudflare/)
- [Route Caching](https://docs.astro.build/en/guides/caching/)
- [Cloudflare Workers](https://developers.cloudflare.com/workers/)
- [Wrangler Configuration](https://developers.cloudflare.com/workers/wrangler/configuration/)
- [cloudflare.config.ts](https://developers.cloudflare.com/cf/projects/cloudflare-config/)

---

*Generated by astro-code-review skill*
```

---

### Step 4: サマリー出力

レポート末尾のサマリーで以下を必ず含める:
- カテゴリ別の問題数集計テーブル
- 総合評価（良好 / 要改善 / 要対応）
- 優先的に対応すべき項目のハイライト

---

### Step 5: エラー処理

| 状況 | 対応 |
|------|------|
| `.astro` ファイルが見つからない | 「指定されたパスに .astro ファイルが見つかりませんでした。パスを確認してください。」と通知 |
| ファイル読み取り権限エラー | Warning として報告し、該当ファイルをスキップして続行 |
| 構文解析不能なファイル | Warning として「{ファイル名} は解析できませんでした（構文エラーの可能性）」と報告し、続行 |
| Astroプロジェクトでない | 「このディレクトリは Astro プロジェクトではないようです。astro.config.mjs が見つかりません。続行しますか？」と確認

---

## 自動修正モード（--fix）

`--fix` オプション指定時、以下の安全な修正を自動適用:

### 自動修正対象（確認なしで適用）
| 問題 | 修正内容 |
|------|----------|
| `<html lang>` の欠如 | `<html lang="ja">` に変更 |
| `loading` 属性の欠如 | `loading="lazy"` を追加（Above-the-fold以外） |

### 確認後に適用
| 問題 | 修正内容 |
|------|----------|
| `alt` 属性の欠如 | alt の文案を提示し、ユーザー確認後に挿入（`alt="TODO"` 等の仮文言を自動挿入しない） |
| Props 型定義の欠如 | スケルトンの `interface Props {}` を生成（ユーザー確認後） |
| `<img>` → `<Image>` 変換 | import文追加と置換（ユーザー確認後） |

### 自動修正しない
- `set:html` のサニタイズ（ロジック変更が必要）
- `client:*` ディレクティブの変更（意図の確認が必要）
- null チェックの追加（ロジック変更が必要）

**注意**: 自動修正後は必ず `git diff` で変更内容を確認するよう促すこと

---

## 参考資料

### 内部リファレンス（詳細ガイド）
- `references/island-architecture.md` - Islandアーキテクチャ詳細・選択フローチャート
- `references/typescript-patterns.md` - TypeScript型パターン・Props定義
- `references/image-optimization.md` - 画像最適化・`<Image />`コンポーネント
- `references/data-fetching.md` - データ取得・エラーハンドリング
- `references/seo-a11y-security.md` - SEO/アクセシビリティ/セキュリティ
- `references/cloudflare-deployment.md` - Cloudflare Workers デプロイ・bindings・`cloudflare.config.ts`（v15）
- `references/review-criteria.md` - 観点 1〜9 の検出対象・修正例（レビュー時に Read）
- `references/migration-checks.md` - 観点 10〜13 レガシー / Astro 7 / Cloudflare / 依存・セキュリティ勧告の検出（レビュー時に Read）
- **CI/CD に組み込むとき**: [references/ci-cd-integration.md](references/ci-cd-integration.md) を Read（GitHub Actions / pre-commit の雛形をコピーして使う）
- **改訂履歴の確認・更新時**: [references/changelog.md](references/changelog.md) を Read

### 外部リファレンス
- [Astro公式ドキュメント](https://docs.astro.build/)
- [Astro 7 リリース記事](https://astro.build/blog/astro-7/)
- [Astro v7 Upgrade Guide](https://docs.astro.build/en/guides/upgrade-to/v7/)
- [Astro v6 Upgrade Guide（5→6 レガシー検出の出典）](https://docs.astro.build/en/guides/upgrade-to/v6/)
- [Astro Island Architecture](https://docs.astro.build/en/concepts/islands/)
- [Astro TypeScript Guide](https://docs.astro.build/en/guides/typescript/)
- [Astro Image Guide](https://docs.astro.build/en/guides/images/)
- [Content Collections](https://docs.astro.build/en/guides/content-collections/)
- [WCAG 2.1 Guidelines](https://www.w3.org/WAI/WCAG21/quickref/)
- [OWASP Top 10](https://owasp.org/www-project-top-ten/)
