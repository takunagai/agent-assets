# Cloudflare デプロイリファレンス

Astro 7 + `@astrojs/cloudflare` v15 を Cloudflare **Workers**（static assets 付き）にデプロイするためのベストプラクティス。

> **対応バージョン**: Astro 7.5+、@astrojs/cloudflare v15、cf 1.x。**Cloudflare Pages サポートはアダプター v13 で廃止済み** ─ デプロイ先は Workers 一本。v14 は `wrangler ^4.125.0` と `wrangler.jsonc` のまま動き、配備もできるが、レビューでは v15 への移行を Warning で勧める。
>
> このスキルはコード・設定の**検出**を担当する。デプロイの実行手順は姉妹スキル `deploy-astro-cloudflare` の担当。

## 概要

`@astrojs/cloudflare` v14 以降では、開発サーバー (`astro dev`) と `astro preview` が **workerd**（Cloudflare の本番ランタイム）上で直接動作するため、開発と本番の差異が解消されている。これにより v13 以前の `platformProxy` オプションは不要になり、v14 以降は**存在しない**（設定に残っていれば移行漏れ）。

v15 は設定を `cloudflare.config.ts` だけから読み、CLI は `cf` を使う。

## 基本設定

### astro.config.mjs

```javascript
// astro.config.mjs (Astro 7 / @astrojs/cloudflare v15)
import { defineConfig } from 'astro/config';
import cloudflare from '@astrojs/cloudflare';

export default defineConfig({
  // output は指定しない（既定の 'static'。動的にするページだけ prerender = false）
  adapter: cloudflare(),
  // CSP 設定（security.csp ─ astro@6.0.0 で追加された stable 機能）
  security: {
    csp: {
      // script-src / style-src はここに書けない（設定エラーになる）
      directives: [
        "default-src 'self'",
        "img-src 'self' https://cdn.example.com",
        "connect-src 'self' https://cloudflareinsights.com", // Cloudflare Web Analytics を手動で埋め込むとき
      ],
      // インラインのハッシュは自動で足される
      scriptDirective: { resources: ["'self'", 'https://static.cloudflareinsights.com'] },
      styleDirective: { resources: ["'self'"] },
    },
  },
});
```

### cloudflare.config.ts（v15）

```typescript
// cloudflare.config.ts
import { bindings, defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'my-astro-site',
    compatibilityDate: '2026-12-01', // 2026-08-04 以降。nodejs_compat は既定で有効
    entrypoint: '@astrojs/cloudflare/entrypoints/server',
    env: {
      MY_KV: bindings.kv(), // id を省くと、デプロイ時に自動で作られる
      MY_BUCKET: bindings.r2({ name: 'my-bucket' }),
      MY_DB: bindings.d1({ name: 'my-database' }),
      SITE_LABEL: bindings.text('production'),
      API_TOKEN: bindings.secret(), // 値は書かない。cf deploy --secrets-file で登録する
    },
  },
});
```

v14 のプロジェクト（`wrangler.jsonc`）を読むときの対応:

| Wrangler の設定（v14） | cloudflare.config.ts（v15） |
|---|---|
| `main` | `entrypoint` |
| `compatibility_date` | `compatibilityDate` |
| `vars` | `bindings.text()` / `bindings.json()` |
| `kv_namespaces` など | `env` の `bindings.*()` |
| `assets.directory` | 無し（ビルドツールが決める） |
| `env.<名前>` | `ctx.mode` の分岐と `--mode` |
| Durable Object の `migrations` | `exports.durableObject({ storage: 'sqlite' })` |

`public/.assetsignore` は v14 以降は不要（旧構成の残骸）。

---

## Cloudflare Bindings アクセス

### Astro 7 推奨パターン

```astro
---
// Astro 6+/7: cloudflare:workers モジュールを使用
import { env } from 'cloudflare:workers';

// KV Namespace
const kv = env.MY_KV;
await kv.put('visits', '100');
const visits = await kv.get('visits');

// R2 Storage
const r2 = env.MY_BUCKET;
const object = await r2.get('my-file.txt');
const content = await object?.text();

// D1 Database
const db = env.MY_DB;
const results = await db.prepare('SELECT * FROM users WHERE id = ?')
  .bind(userId)
  .all();

// Durable Objects
const id = env.MY_DURABLE_OBJECT.idFromName('my-instance');
const stub = env.MY_DURABLE_OBJECT.get(id);
const response = await stub.fetch(request);
---

<p>Visits: {visits}</p>
```

### 非推奨パターン（Astro 5.x 以前）

```astro
---
// ❌ 非推奨: Astro.locals.runtime は使用しない
const runtime = Astro.locals.runtime;
const kv = runtime.env.MY_KV;
---
```

---

## レビューチェックリスト

検出の規則は `migration-checks.md` の観点 12。ここには設定の書き方だけを置く。

### session を使わないなら `session: false`（Info）

`@astrojs/cloudflare` v14 以降は、`astro.config` に `session` の driver が無いと Cloudflare KV の session driver（binding 名 `SESSION`）を**自動で設定**し、`SESSION` の KV binding を自動で構成する（v15 はデプロイ時に自動作成。ビルド時に `Enabling sessions with Cloudflare KV with the "SESSION" KV binding.` と出る）。`Astro.session` を使っていないプロジェクトは、`session: false`（astro 7.2+ #16871、adapter 14.2.0+）で自動設定を止められる。KV binding の構成が無くなり、session ランタイム（`unstorage`）が Worker の SSR バンドルから tree-shake される。

```javascript
// astro.config.mjs
export default defineConfig({
  adapter: cloudflare(),
  session: false, // Astro.session を使っていないときだけ
});
```

- 検出の目安: `Astro.session` / `context.session` の使用が無く、`session` 設定も無い SSR プロジェクト
- `Astro.session` を使っているプロジェクトには勧めない（session が無効になる）
- 確認日 2026-09-25: adapter 14.3.3 の `dist/index.js`（`session !== false && !session?.driver` のとき KV driver を設定）と CHANGELOG 14.2.0（#16871）

---

## Node.js 互換性

どの API が使えるかは `migration-checks.md` の観点 12「Node.js の API の判定」を使う。ファイルに保存していたデータは KV / R2 で永続化する:

```javascript
// ❌ fs.writeFile('/data/config.json', ...)（/tmp 以外は書けず、/tmp も残らない）
// ✅
await env.MY_KV.put('config', JSON.stringify(config));
const stored = await env.MY_KV.get('config', { type: 'json' });
await env.MY_BUCKET.put('uploads/file.txt', body);
```

---

## prerender 最適化

### 静的ページ（SSG）

```astro
---
// src/pages/about.astro
// 既定の output: 'static' では何も書かなくてよい（prerender = true が要るのは output: 'server' のとき）
---

<html>
  <body>
    <h1>About Us</h1>
    <p>This page is statically generated at build time.</p>
  </body>
</html>
```

### 動的ページ（SSR）

```astro
---
// src/pages/dashboard.astro
// ユーザー固有のコンテンツは SSR
export const prerender = false;

import { env } from 'cloudflare:workers';

const session = await env.MY_KV.get(`session:${Astro.cookies.get('sid')?.value}`);
if (!session) {
  return Astro.redirect('/login');
}
---

<html>
  <body>
    <h1>Dashboard</h1>
    <!-- ユーザー固有のコンテンツ -->
  </body>
</html>
```

### 静的と動的の混在

既定の `output: 'static'` のまま、動的にするページだけ `export const prerender = false` にする。`output: 'hybrid'` は Astro 5 で廃止された（[v5 移行ガイド](https://docs.astro.build/en/guides/upgrade-to/v5/)）。

---

## 環境変数とシークレット

### 公開変数（クライアントアクセス可能）

`PUBLIC_` で始まる `import.meta.env` の値は、ビルド時に埋め込まれる（公開してよい値だけに使う）。実行時に変えたい値は `cloudflare.config.ts` の `bindings.text()` に置き、`cloudflare:workers` の `env` で読む。

```astro
---
// サーバーサイドでアクセス
const apiUrl = import.meta.env.PUBLIC_API_URL;
---

<script>
  // 処理される script の中で直接読む（波括弧の式は評価されない）
  const apiUrl = import.meta.env.PUBLIC_API_URL;
</script>
```

### シークレット（サーバーのみ）

`cloudflare.config.ts` には `bindings.secret()` で名前だけを書き、値はファイルから登録する。

```bash
# 値を入れたファイルは人間が用意し、.gitignore に入れる
npx cf deploy --secrets-file <ファイル>
```

```astro
---
// 実行時に読む。ビルド出力に値が残らない
import { env } from 'cloudflare:workers';

const apiToken = env.API_TOKEN;
// astro:env/server でも読める（astro.config の env.schema に定義が必要）
---
```

`import.meta.env` で秘密を読むと、値がサーバー側のビルド出力に埋め込まれる。クライアントへの渡し方の検査は `seo-a11y-security.md` の「環境変数」。

---

## エラーハンドリング

### Bindings エラー

```astro
---
import { env } from 'cloudflare:workers';

try {
  const data = await env.MY_KV.get('key');
  if (!data) {
    // キーが存在しない場合
    return Astro.redirect('/not-found');
  }
} catch (error) {
  // KV アクセスエラー
  console.error('KV access failed:', error);
  return new Response('Service temporarily unavailable', { status: 503 });
}
---
```

### D1 エラー

```astro
---
import { env } from 'cloudflare:workers';

try {
  const { results } = await env.MY_DB
    .prepare('SELECT * FROM posts WHERE slug = ?')
    .bind(slug)
    .all();

  if (results.length === 0) {
    return Astro.redirect('/404');
  }
} catch (error) {
  if (error.message.includes('SQLITE_CONSTRAINT')) {
    // 制約違反
    return new Response('Duplicate entry', { status: 409 });
  }
  throw error;
}
---
```

---

## 参考資料

最新仕様の確認は `cloudflare` MCP の `docs` ツール（OAuth 認証が必要。未接続時は developers.cloudflare.com を直接参照）を第一手段とする（以下 URL は起点）。

- [Astro Cloudflare Adapter](https://docs.astro.build/en/guides/integrations-guide/cloudflare/)
- [Astro Route Caching](https://docs.astro.build/en/guides/caching/)
- [Cloudflare Workers Documentation](https://developers.cloudflare.com/workers/)
- [Wrangler Configuration](https://developers.cloudflare.com/workers/wrangler/configuration/)
- [cloudflare.config.ts](https://developers.cloudflare.com/cf/projects/cloudflare-config/)
- [Wrangler から cf への移行](https://developers.cloudflare.com/cf/wrangler/migrate/)
- [Cloudflare KV](https://developers.cloudflare.com/kv/)
- [Cloudflare R2](https://developers.cloudflare.com/r2/)
- [Cloudflare D1](https://developers.cloudflare.com/d1/)
