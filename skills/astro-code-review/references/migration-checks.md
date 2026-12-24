# レビュー観点 10〜13: レガシー API（5→6）/ Astro 7 移行 / Cloudflare Workers / 依存・セキュリティ勧告

`SKILL.md` の「レビュー観点（13カテゴリ）」から分離。`[Legacy]` `[Astro 7]` `[Cloudflare]` `[Deps]` ラベルの検出はこのファイルを Read してから行う。観点 1〜9 は `review-criteria.md`。

## Contents

- 10. レガシー API 検出（Astro 5 → 6 で削除）
- 11. Astro 7 移行チェック（6 → 7）
- 12. Cloudflare Workers デプロイ検証
- 13. 依存・セキュリティ勧告

### 10. レガシー API 検出（Astro 5 → 6 で削除）

Astro 5.x 時代のコードパターンを検出。これらは Astro 6 で削除済みで、v7 でも当然に非対応 ─ v7 プロジェクトに残っていれば移行が必須の負債。

**検出対象 (Critical):**
- `Astro.glob()` の使用 → `import.meta.glob()` へ移行必須
- `<ViewTransitions />` → `<ClientRouter />` へ移行必須
- `src/content/config.ts` → `src/content.config.ts` へ移行必須
- `entry.render()` → `render(entry)` へ移行必須（旧方式の Content Collections は Astro 6 で削除。[Removed: legacy content collections](https://docs.astro.build/en/guides/upgrade-to/v6/)）
- `output: 'hybrid'` → 行を削除する（Astro 5 で `static` に統合）

**検出対象 (Warning):**
- `type: 'content'` / `type: 'data'` → loader API へ移行
- `entry.slug` → `entry.id` へ移行
- `import { z } from 'astro:content'` → `import { z } from 'astro/zod'`
- `getEntryBySlug()` → `getEntry()` へ移行

**修正例:**
```astro
// Before: Astro 5.x (削除済み)
---
import { ViewTransitions } from 'astro:transitions';
const posts = await Astro.glob('./posts/*.md');
---
<ViewTransitions />

// After: Astro 6+/7
---
import { ClientRouter } from 'astro:transitions';
const posts = Object.values(import.meta.glob('./posts/*.md', { eager: true }));
---
<ClientRouter />
```

**Zod 4 移行 (Warning):**
```typescript
// Before: Zod 3
z.string().email()
{ message: "エラー" }

// After: Zod 4（v7 でも Zod 4.x のまま。import は 'astro/zod'）
z.email()
{ error: "エラー" }
```

詳細 → [Astro 6 Upgrade Guide](https://docs.astro.build/en/guides/upgrade-to/v6/)

---

### 11. Astro 7 移行チェック（6 → 7）

Astro 7（GA / 2026-06-22）で入った破壊的変更のうち、**ソースコードから検出可能なもの**を検出（`experimental` フラグの卒業など astro.config だけで完結する変更は検出対象外）。出典: [Astro v7 Upgrade Guide](https://docs.astro.build/en/guides/upgrade-to/v7/) / [Astro 7 リリース記事](https://astro.build/blog/astro-7/)。

**検出対象 (Critical) ─ Rust コンパイラの HTML 厳格化:**
- 未クローズタグ（void 要素以外に閉じタグがない）→ v7 の Rust 製 `.astro` コンパイラでは**ビルド不能**

**検出対象 (Warning) ─ 不正ネスト:**
- セマンティックに不正なネスト（`<p>` 内の `<div>`、`<ul>` 直下の非 `<li>` 等）→ 自動補正が無くなり、そのまま出力される。ブラウザが `<p>` を先に閉じるなどして、レイアウトが崩れることがある（ビルドは通る）

```astro
<!-- Before: Go コンパイラは黙認していた -->
<p>説明文<div>ブロック</div></p>
<ul><section>...</section></ul>
<div><span>未クローズ

<!-- After: 正しい HTML -->
<div>説明文<div>ブロック</div></div>
<ul><li>...</li></ul>
<div><span>閉じる</span></div>
```

**検出対象 (Warning):**
- `astro.config` の `markdown.remarkPlugins` / `rehypePlugins` / `remarkRehype` 使用 → **7.0 から非推奨**。警告は出るが動く（`@astrojs/markdown-remark` が必須。未インストールならビルドエラー）。ビルド時に `[astro] ... are deprecated. Pass them to \`unified({...})\` from \`@astrojs/markdown-remark\` directly instead.` が出る。v7 のデフォルト Markdown/MDX プロセッサは **Sätteri**（Rust 製）で、`@astrojs/markdown-remark` は既定で未インストール。移行先は `markdown.processor: unified({...})`（下の修正例）か、Sätteri で同等機能が賄えるならそちら。なお `markdown.processor` に Sätteri 等の unified 以外を明示したまま旧キーを残すと、プラグインは**適用されず**警告だけが出る
- `src/fetch.ts` の存在 → v7 では advanced routing の**予約ファイル名**（自動 import される）。routing 目的でない同名ファイルは衝突するため、リネームするか `astro.config` の `fetchFile` で回避
- `getContainerRenderer` の旧 import 経路 → `@astrojs/react` 等から直接ではなく `@astrojs/react/container-renderer`（preact / solid-js / svelte / vue / mdx も同様のサブパスへ）
- `@astrojs/db` / `astro:db` の使用 → v7 で**パッケージ削除**。`node:sqlite`（Node 22.5+）・Drizzle ORM 等の代替へ（Cloudflare Workers では `node:sqlite` が動かないので D1 など）
- `astro:transitions` の内部 API（`TRANSITION_BEFORE_PREPARATION` 等の定数・`createAnimationScope()`・`isTransitionBeforePreparationEvent()` 等）→ v7 で削除。ライフサイクルイベント名の文字列（`'astro:before-preparation'` 等）を直接使う

**検出対象 (Info):**
- `compressHTML` 未指定 + 改行に依存したインライン要素レイアウト → v7 で `compressHTML` 既定が `true` → `'jsx'` に変更。JSX ルールでの空白除去になり、インライン要素間の改行が空白として保持されなくなる（表示差の可能性）。必要なら要素間に明示的な `{" "}` を入れる
- Vite 固有プラグイン使用時 → v7 は **Vite 8（Rolldown バンドラ）**。Vite 内部に依存するプラグイン/インテグレーションは Vite 8 対応の確認が必要

**修正例（remark / rehype プラグイン）:**
```javascript
// Before: 7.0 から非推奨（動くが警告が出る。@astrojs/markdown-remark が必須）
export default defineConfig({
  markdown: {
    remarkPlugins: [remarkToc],
    rehypePlugins: [rehypeSlug],
  },
});

// After: v7 ─ 方針を決める
// (a) Sätteri（デフォルト）で同等機能が賄えるか確認して移行する、または
// (b) @astrojs/markdown-remark をインストールし、unified({...}) に渡す
import { unified } from '@astrojs/markdown-remark';

export default defineConfig({
  markdown: {
    processor: unified({
      remarkPlugins: [remarkToc],
      rehypePlugins: [rehypeSlug],
      // remarkRehype: { ... }  // 旧 markdown.remarkRehype もここへ
    }),
  },
});
```

> **Zod / CSP / Live Collections の v7 状態**（誤検出防止のためのメモ）:
> - Zod は v7 でも **4.x**（`import { z } from 'astro/zod'`）。v7 で import 経路もバージョンも変わらない ─ これらを「移行対象」として誤検出しない
> - CSP は `security.csp` として **stable**（`astro@6.0.0` 追加）。Live Collections も **stable**（Astro 6 で安定化）。どちらも v7 で削除・変更なし。活用は Info（観点 8 / 12）で扱い、欠如を欠陥として扱わない

---

### 12. Cloudflare Workers デプロイ検証

Cloudflare **Workers**（static assets 付き）へのデプロイ問題を検出。**Cloudflare Pages サポートはアダプター v13 で廃止済み**なので、Pages 前提の構成は移行負債として検出する。デプロイの実行手順そのものは姉妹スキル `deploy-astro-cloudflare` の担当。本スキルはコードとデプロイ設定の**検出**に徹する。

まず lockfile でアダプターの解決版を見て、v15 以降と v14 で規則を分ける。lockfile が無いときは package.json の範囲のメジャー版で判定してよい（`^15.0.0` は 15 系に限られるため）。

**アダプターが要らない場合:** 全ページを静的に生成するサイトは、アダプター無しが正しい構成。`prerender = false`・`output: 'server'`・server islands・actions・sessions のどれも使っていなければ、未設定を指摘しない。

**検出対象 (Critical):**
- `Astro.locals.runtime` の使用 → v13 / Astro 6 で削除済み。env は `import { env } from 'cloudflare:workers'`（または `astro:env/server`）、`cf` は `Astro.request.cf`、`ctx` は `Astro.locals.cfContext`、`caches` はグローバルの `caches`
- **v15** で `wrangler.json` / `wrangler.jsonc` / `wrangler.toml` があり、`cloudflare.config.ts` が無い → ビルドが失敗する。`npx cf migrate --bundler vite` で生成する（アダプターのエラー文が案内するコマンド）
- オンデマンドで描画するコードで、Workers では動かない Node.js の API を呼んでいる → 下の「Node.js の API の判定」

**検出対象 (Warning):**
- オンデマンド描画を使うのに、アダプターが未設定、または v13 以前
- アダプターの解決版が **v14** → v15 への移行を優先して勧める。必要なのは astro 7.5 以上、`cf` の導入、`cloudflare.config.ts` への変換。v14 と Wrangler の構成は今も動き、配備もできるので、「壊れている」「配備できない」とは書かない。プロジェクトに 1 件だけ出す
- **v15** で `cloudflare.config.ts` の `compatibilityDate` が `2026-08-04` より前（公式の移行手順が、これ以降への更新を求めている）
- **v15** でアダプターに `configPath` を渡している → 廃止。設定は常にルートの `cloudflare.config.ts` から読まれる
- **v15** で Wrangler の設定ファイルが `cloudflare.config.ts` と並んで残っている → 読まれないので、二重管理になる。内容の移し漏れが無いか確かめてから消すよう勧める
- **v15** で `package.json` の scripts や CI に `wrangler deploy` / `wrangler types` / `CLOUDFLARE_ENV` が残っている → `cf deploy` / `cf workers types` / `--mode <名前>` へ（Wrangler のコマンドは `cloudflare.config.ts` を読まず、`cf` は `CLOUDFLARE_ENV` でモードを選ばない）
- **v15** で `.gitignore` に `.cloudflare/` が無い（ビルド出力と生成した型が入る）
- `platformProxy` の残骸 → v14 以降は存在しない。除去する
- **v14** で `main` が旧値（`dist/_worker.js/index.js`）→ `"@astrojs/cloudflare/entrypoints/server"`
- `public/.assetsignore` の残骸 → 不要
- 静的にできるページが `prerender = false`、または `output: 'server'` なのに静的なページに `prerender = true` が無い（`output: 'static'` では既定が静的なので、`prerender = true` の欠如を指摘しない）

**Node.js の API の判定:** 「Node.js 専用だから使えない」と一括りにしない。
- `compatibilityDate` が `2026-08-04` 以降なら Node.js 互換は既定で有効。それより前は `nodejs_compat` フラグが要る（無ければ Warning）
- `node:path`・`node:crypto`・`node:buffer`・`node:stream` などは対応済みなので指摘しない
- `node:fs` は対応済み（`2025-09-01` 以降の日付）だが、メモリ上の仮想ファイルシステム。読めるのは `/bundle`、書けるのは `/tmp` だけで、`/tmp` はリクエストをまたいで残らない。リポジトリ内のファイルの読み取りや、保存を期待した書き込みは Critical
- `node:child_process`・`node:worker_threads`・`node:cluster`・`node:vm`・`node:sqlite`・`node:http2` は、import できても動かないスタブ。オンデマンドのコードで呼んでいれば Critical
- 事前生成のページだけが Node.js の API に頼るときは、`cloudflare({ prerenderEnvironment: 'node' })` を勧める
- 出典: [Node.js compatibility](https://developers.cloudflare.com/workers/runtime-apis/nodejs/)、[fs](https://developers.cloudflare.com/workers/runtime-apis/nodejs/fs/)（2026-12-24 確認）

**修正例:**
```astro
// Before: Astro 5.x Cloudflare (削除済み)
---
const runtime = Astro.locals.runtime;
const kv = runtime.env.MY_KV;
---

// After: Astro 6+/7 Cloudflare
---
import { env } from 'cloudflare:workers';
const kv = env.MY_KV;
await kv.put('key', 'value');
const value = await kv.get('key');
---
```

**ベストプラクティス (Info):**
- KV / R2 / D1 / Durable Objects の適切な使用
- 静的にできるページは静的にする（`output: 'static'` では既定が静的）
- Edge Runtime の制限事項を考慮したコード設計
- **Route Caching の活用機会**: v7 で route caching が stable 化。`@astrojs/cloudflare/cache` の `cacheCloudflare()` を cache provider に設定すると、`Cloudflare-CDN-Cache-Control` / `Cache-Tag` ヘッダを付与し Worker caching が自動有効化される（experimental CDN cache providers として Netlify / Vercel / Cloudflare を提供）。SSR ルートで再利用可能なレスポンスに有効

詳細 → `cloudflare-deployment.md`

---

### 13. 依存・セキュリティ勧告

プロジェクトルートの `package.json` と lockfile（`pnpm-lock.yaml` / `package-lock.json` / `yarn.lock`）を Read して判定する。**版は lockfile の解決版で判定する**（package.json の `^7.0.0` は 7.3 系にも 7.0 系にも解決しうるので根拠にならない）。本スキルは `pnpm audit` 等を実行しない ─ レポートの末尾で、ユーザーに `pnpm audit`（npm なら `npm audit`）の実行を促す。

解決版の読み方（例）:
- `pnpm-lock.yaml`: `importers` → `.` → `dependencies` → `astro` の `version:`（`specifier:` は package.json の範囲の写しなので使わない。`7.2.5(typescript@5.9.3)` のように peer の接尾辞が付くことがあり、先頭の版番号を読む）
- `package-lock.json`: `packages` → `node_modules/astro` → `version`
- `yarn.lock`: `astro@^7.0.0:` ブロックの `version`

**検出対象 (Critical):**
- lockfile で解決された `astro` が **7.2.8 未満** → [GHSA-26w7-cxv4-gfx2](https://github.com/advisories/GHSA-26w7-cxv4-gfx2)（critical: Remote code execution through AVIF image optimization。修正版 7.2.8）。`pnpm audit` でも検出される。根拠として GHSA ID と lockfile の解決版を書き、7.2.8 以上（できれば最新の 7.x）への更新を勧める
- lockfile が無い → 版を判定できない。Critical にはせず「判定不能」と明記し、lockfile の生成と `pnpm audit` の実行を促す

**既知の勧告（2026-12-24 に GitHub Advisory Database で確認）:**

| 対象 | 該当する解決版 | 勧告 | 修正版 | ラベル |
|---|---|---|---|---|
| astro | 7.2.8 未満 | GHSA-26w7-cxv4-gfx2（critical、AVIF 画像最適化経由の RCE） | 7.2.8 | Critical |
| astro | 7.4.6 以下 | GHSA-r3h5-4585-7x3w（medium。`@astrojs/node` の画像エンドポイント。Cloudflare だけなら影響しない） | 7.4.7 | Warning |
| astro | 7.4.4 以下 | GHSA-mh32-jxcr-mh9f（low、動的タグ名の XSS） | 7.4.5 | Warning |
| astro | 7.1.0〜7.3.2 | GHSA-mpr7-6m5w-76rw（low、View Transitions の CSS 注入） | 7.3.3 | Warning |
| astro | 7.3.2 未満 | GHSA-98hj-9722-w3j8（medium、JSX / MDX の script・style の XSS） | 7.3.2 | Warning |
| astro | 7.2.3 以下 | GHSA-376h-93r7-7g6f（medium、`base` の境界判定による認可の回避） | 7.2.4 | Warning |
| sharp（直接・間接とも） | 0.35.5 未満 | GHSA-wq5f-xc86-pv6w（high、librsvg） | 0.35.5 | Warning |

- 7.1.0 より前の版には、これ以外の勧告もある。どの版でも、更新先は個別の修正版でなく最新の 7.x を勧める
- 表に当てはまる勧告は 1 件の指摘にまとめ、GHSA ID と lockfile の解決版を書く
- **この表は古くなる。** 確認日から 30 日以上たっていたら、`npm view astro version` と [GitHub Advisory Database](https://github.com/advisories?query=ecosystem%3Anpm+astro) で新しい勧告を確かめてから判定する。確かめられなければ、レポートに「勧告の表は <確認日> 時点」と書く

**検出対象 (Warning):**
- lockfile の astro が上の表の Warning の行に当たる
- lockfile の `sharp` の解決版が **0.35.5 未満**なら、直接・間接を問わず Warning（GHSA-wq5f-xc86-pv6w）。直接依存のとき: コードが `sharp` を import していなければ削除を勧め、import していれば `^0.35.5` 以上への更新を勧める（`rg -n "from ['\"]sharp['\"]|require\\(['\"]sharp['\"]\\)"` で確認）。間接（astro の依存）のとき: astro を最新にしたうえで `pnpm update sharp`（npm は `npm update sharp`）で lockfile を更新する。astro の範囲は `^0.35.4` なので、直接依存が無くても lockfile が 0.35.4 のまま残ることがある。`packages:` に `sharp@…` が無ければ指摘しない
- `typescript` の解決版が 7 系で、`astro check` / `@astrojs/check` を使っている → `astro check` は TypeScript 7 に未対応（`@astrojs/check` 0.9.12 の peer は `^5.0.0 || ^6.0.0`、2026-12-24 確認）。`typescript` を 6 系に固定する。TypeScript 7.1 と `@astrojs/ts-content-mapper` の組み合わせは試験的。lockfile が無くても、package.json の範囲が 7 系に限られるなら（`^7.1.0` など）判定してよい
- `.nvmrc`・`.node-version`・`package.json` の `engines`・CI の Node の版が、astro の解決版の要件を下回る（7.4.2 以降は `>=22.23.4`）
- `@astrojs/markdown-remark` を入れていて、その解決版が astro の解決版の optional peer を満たさない → astro の peer は版によって形が違う。7.2.8 以前は**パッチ版まで完全一致**の指定（例: astro 7.2.5 / 7.2.8 → `7.2.4`、7.1.4 → `7.2.1`）、7.2.10 以降は `^7.3.0`（2026-09-25 に `npm view astro@<版> peerDependencies` で確認）。迷ったら同じコマンドで実測する。修正は astro の peer が指す版に揃える。上の Critical で astro の更新を勧めるときは**更新先の版**と比べる（例: astro 7.2.5 に `@astrojs/markdown-remark` `7.2.1` の構成は、今の時点で peer `7.2.4` を満たさず、astro を 7.3 系へ上げると `^7.3.0` からも外れる。完全一致の固定は astro の更新に追随しない）

**検出対象 (Info):**
- Starlight（`@astrojs/starlight`）を使っているなら、Starlight の peer（`astro` の範囲）を lockfile の astro 解決版が満たすか確認する。例（2026-09-25 に `npm view` で確認）: Starlight 0.41 → `astro ^7.0.2`、0.42 → `astro ^7.2.10`、0.43 → `astro ^7.2.10`、`@astrojs/markdown-remark ^7.3.0`（0.43.4、2026-12-24 確認）。満たしていなければ astro を上げるか Starlight の版を合わせる

**誤検出しない:**
- package.json の範囲指定だけで Critical にしない（`^7.0.0` でも lockfile が上の表に当たらなければ指摘しない）
- sharp が lockfile に無い、または解決版が 0.35.5 以上なら指摘しない

**修正例（sharp の直接依存）:**
```jsonc
// Before: package.json
"dependencies": {
  "astro": "^7.0.0",
  "sharp": "^0.34.3"   // astro 7.2.8 以降は使われず、audit の high の原因になる
}

// After: コードが sharp を直接 import していなければ削除（astro の依存 ^0.35.4 が使われる。lockfile の解決版が 0.35.5 以上かも確かめる）
"dependencies": {
  "astro": "^7.5.3"
}
// 直接 import しているなら "sharp": "^0.35.5" 以上へ
```
