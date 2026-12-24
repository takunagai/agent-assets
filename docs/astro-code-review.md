# astro-code-review

**Astro 7+（GA）専用**のコードレビュースキルです。Cloudflare **Workers**（static assets 付き）をメインのデプロイ先として想定し、Astro プロジェクトのコードを体系的にレビューして、ベストプラクティス違反・パフォーマンス問題・アクセシビリティ欠陥・型安全性の欠如・レガシー API（Astro 5/6 で削除済みのパターン）・Astro 7 移行問題（Rust コンパイラの HTML 厳格化・Sätteri・`src/fetch.ts` 予約名ほか）・依存のセキュリティ勧告（lockfile で解決された astro / sharp の版）を検出します。

---

## 対応環境

| 項目 | バージョン |
|------|-----------|
| Astro | 7 系（確認時の最新は 7.5.3）。7.2.8 未満は Critical、7.4.7 未満は Warning（既知の勧告。観点 13） |
| Node.js | astro の解決版の engines に合わせる（7.4.2 以降は `>=22.23.4`、7.4.0〜7.4.1 は `>=22.22.0`、7.3 系までは `>=22.12.0`） |
| デプロイ先 | Cloudflare Workers（static assets 付き。Pages は非対応） |
| アダプター | @astrojs/cloudflare v15 が基準（`astro ^7.5.0`、設定は `cloudflare.config.ts`、CLI は `cf`）。v14（`wrangler ^4.125.0`）のプロジェクトも検査し、v15 への移行を Warning で勧める |
| Zod | 4.x（`import { z } from 'astro/zod'`） |

版は 2026-12-24 に `npm view` で確認。

> **注意**: 検出は二層構成です。Astro 5.x/6.x 時代の削除済み API は**レガシー検出**、Astro 6 → 7 の破壊的変更は**Astro 7 移行チェック**として扱います。**Cloudflare Pages サポートはアダプター v13 で廃止済み**（デプロイ先は Workers 一本）。依存の版（観点 13）は package.json の範囲指定ではなく **lockfile の解決版**で判定します。スキルは `pnpm audit` を実行せず、レポートで実行を促します。

---

## インストール

このリポジトリを clone し、スキル本体（`skills/astro-code-review`）を各エージェントのスキルディレクトリへ **symlink** します。実体は 1 つ、参照を複数張る方式です。当環境では「実体 → `~/.agents` → `~/.claude`」の 2 段 symlink で統一しています。

```bash
# 1) リポジトリを取得
git clone git@github.com:takunagai/agent-assets.git ~/Projects/agent-assets

# 2) ハブ（~/.agents）から実体へ絶対 symlink
ln -s ~/Projects/agent-assets/skills/astro-code-review ~/.agents/skills/astro-code-review

# 3) Claude Code 用に ~/.agents への相対 symlink
ln -s ../../.agents/skills/astro-code-review ~/.claude/skills/astro-code-review
```

> Codex など他のエージェントは `~/.agents/skills/astro-code-review` を直接読みます。Claude Code は `~/.claude/skills/` を経由して同じ実体を参照します。

スキル本体の構成は次の通りです（人間用マニュアルである本ファイルは、スキル本体の外＝`docs/` に置いています）。

```
skills/astro-code-review/
├── SKILL.md          # スキル定義（Claude がトリガー時に読む）
├── references/       # 観点別の詳細リファレンス（progressive disclosure）
│   ├── island-architecture.md
│   ├── typescript-patterns.md
│   ├── image-optimization.md
│   ├── data-fetching.md
│   ├── seo-a11y-security.md
│   ├── cloudflare-deployment.md
│   ├── review-criteria.md          # 観点 1〜9 の検出対象・修正例
│   ├── migration-checks.md         # 観点 10〜13（レガシー / Astro 7 / Cloudflare / 依存）
│   ├── ci-cd-integration.md        # CI / pre-commit 雛形と dev・preview の運用注記
│   └── changelog.md
├── assets/
│   └── review-report-template.md   # レビューレポートの出力テンプレート
└── tests/            # レビュー検証用フィクスチャ（基本 / Island / データ取得 / Astro 7 移行 / 7.x 依存 / アダプター v15）
```

---

## クイックスタート

```bash
# カレントディレクトリの全 .astro ファイルをレビュー
/astro-code-review

# 特定ディレクトリをレビュー
/astro-code-review src/pages/

# 特定ファイルをレビュー
/astro-code-review src/components/Header.astro
```

自然言語でも発動します。「Astro のコードをレビューして」「この Astro コンポーネントをチェックして」「Astro プロジェクトの品質を確認して」など。

---

## 主な機能

- **13 カテゴリ**のレビュー観点（Island、TypeScript、画像、SEO、a11y、セキュリティ、**Legacy API (5→6)**、**Astro 7 Migration (6→7)**、**Cloudflare**、**Dependencies** 等）
- **3 段階の重要度分類**（Critical / Warning / Info）
- **具体的な修正例**付きのレポート出力
- **自動修正モード**（`--fix`）で安全な修正を適用
- **レガシー API 検出（5→6）**: 削除 API（`Astro.glob()`、`<ViewTransitions />`、legacy Content Collections 等）の検出
- **Astro 7 移行チェック（6→7）**: Rust コンパイラの HTML 厳格化（未クローズタグはビルド不能で Critical、不正ネストは表示崩れで Warning）、7.0 から非推奨の `markdown.remarkPlugins` / `rehypePlugins`（`processor: unified({...})` への移行）、`src/fetch.ts` 予約名、`compressHTML: 'jsx'`、Vite 8、`@astrojs/db` 削除、`astro:transitions` 内部 API の検出
- **Cloudflare Workers 最適化**: `cloudflare:workers` パターン、v15 で `cloudflare.config.ts` が無い構成（Critical）、アダプター v14 のまま（Warning で v15 への移行を勧める）、Workers で動かない Node.js の API、v15 に残る Wrangler の設定、`platformProxy`/`main` 旧値/`.assetsignore` の残骸、Route Caching（`cacheCloudflare()`）、`session: false` の活用機会の検出
- **依存・セキュリティ勧告**: lockfile の astro 解決版が 7.2.8 未満（GHSA-26w7-cxv4-gfx2、Critical）、7.4.7 未満などの既知の勧告（Warning）、`sharp` の解決版（直接・間接）が 0.35.5 未満、TypeScript 7 と `astro check`、Node の版の指定、`@astrojs/markdown-remark` が astro の peer 要件を満たさない版、Starlight の peer 不一致の検出
- **秘密と CSP**: 秘密の値がクライアントへ渡る形（`define:vars`・属性・`client:*` の props・`set:html`）と、`security.csp.directives` の設定エラーを Critical で検出
- **Astro 7.1〜7.3 の活用提案**: `glob()` の `deferRender`、CSP の `kind` オプション（Info）。dev / preview の自動バックグラウンド化は運用注記（`ci-cd-integration.md`）

---

## オプション

| オプション | 説明 |
|------------|------|
| `--severity=critical` | Critical のみ検出 |
| `--fix` | 安全な修正を自動適用 |

---

## レビュー観点

| カテゴリ | 検出例 |
|----------|--------|
| Island Architecture | 不適切な `client:*` 選択 |
| TypeScript | Props 型定義の欠如 |
| Image Optimization | `alt` 属性の欠如、`<img>` 直接使用 |
| Data Fetching | `getEntry()` の undefined チェック欠如 |
| SEO | `<title>`、OGP タグの欠如 |
| Accessibility | `<html lang>` 欠如、見出し階層 |
| Security | `set:html` の未サニタイズ使用、秘密のクライアントへの受け渡し、CSP の `directives` の設定エラー |
| **Legacy API (5→6)** | `Astro.glob()`、`<ViewTransitions />`、`src/content/config.ts`、`entry.render()`（いずれも Critical） |
| **Astro 7 Migration (6→7)** | 未クローズタグ（Critical）、不正ネストによる表示崩れ（Warning）、非推奨の `markdown.remarkPlugins` / `rehypePlugins`、`src/fetch.ts` 予約名、`compressHTML: 'jsx'` |
| **Cloudflare** | `Astro.locals.runtime`、v15 で `cloudflare.config.ts` が無い、Workers で動かない Node.js の API（Critical）。アダプター v14 のまま、v15 に残る Wrangler の設定、`platformProxy`/`main` 旧値の残骸（Warning） |
| **Dependencies (13)** | lockfile の astro < 7.2.8（Critical）、7.4.7 未満などの勧告、`sharp` の解決版 < 0.35.5、TypeScript 7 と `astro check`、Node の版、`@astrojs/markdown-remark` と astro の peer 不一致（Warning）、Starlight の peer（Info） |

---

## 詳細

詳細な仕様・実行フロー・観点別リファレンスは、スキル本体の `SKILL.md` および `references/*.md` を参照してください。

## 外部リファレンス

最新仕様の確認は、接続済みなら `cloudflare` MCP の `docs` ツール（OAuth 認証が必要）を第一手段とする。

- [Astro 7 リリース記事](https://astro.build/blog/astro-7/)
- [Astro v7 Upgrade Guide](https://docs.astro.build/en/guides/upgrade-to/v7/)
- [Astro v6 Upgrade Guide（5→6 レガシー検出の出典）](https://docs.astro.build/en/guides/upgrade-to/v6/)
- [Cloudflare Adapter](https://docs.astro.build/en/guides/integrations-guide/cloudflare/)
