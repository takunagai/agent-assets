# EmDash の Cloudflare 構成

基準: emdash 1.8.0 / @astrojs/cloudflare 15.0.0（2026-12-24 確認）。正本は公式の [Deploy to Cloudflare](https://docs.emdashcms.com/deployment/cloudflare/)。デプロイの実行は `deploy-astro-cloudflare` が受け持ち、ここには EmDash に固有の設定だけを書く。

## 目次

- 設定ファイル
- Worker の入口
- データベース
- キャッシュ
- 画像とメディア
- 秘密の扱い
- マイグレーションとバックアップ
- スキーマを変える
- プレビュー環境
- トラブルシューティング

## 設定ファイル

アダプターの版で、使うファイルと CLI が変わる。混ぜない。

| | アダプター 15（新規の既定） | アダプター 14 |
|---|---|---|
| 設定 | `cloudflare.config.ts` | `wrangler.jsonc` |
| ログイン | `pnpm exec cf auth login` | `pnpm exec wrangler login` |
| デプロイ | `astro build && cf deploy --prebuilt` | `astro build && wrangler deploy` |
| ログ | `cf observability tail --worker <名前>` | `wrangler tail` |
| 秘密の登録 | `cf workers secrets update <名前>` | `wrangler secret put <名前>` |
| ローカルの状態 | `.cloudflare/state/` | `.wrangler/state/` |

`deploy-astro-cloudflare` を案内する前に、同スキルが使っているアダプターの版に対応しているかを見る。対応していなければ、この表のコマンドと公式ガイドで進めることをユーザーに伝える。

Cloudflare 側の仕様は、`cloudflare` MCP がつながっていれば `docs` ツールで、無ければ developers.cloudflare.com で確かめる。D1・R2・KV の一覧と取得は MCP の `execute`（GET）でもよい。作成と変更は CLI で行う（読み取り専用でつないだ MCP からは作れない）。

### アダプター 15

```ts
// cloudflare.config.ts
import { bindings, defineConfig, exports, triggers } from "cf/config";

export default defineConfig({
  worker: {
    name: "my-emdash-site",
    compatibilityDate: "2026-12-01", // 作成した日の日付にする
    compatibilityFlags: ["nodejs_compat"],
    entrypoint: "./src/worker.ts",
    triggers: [triggers.scheduled({ schedule: "* * * * *" })], // 予約公開・プラグインの cron・バックアップ
    env: {
      DB: bindings.d1({ name: "my-emdash-site" }),
      MEDIA: bindings.r2({ name: "my-emdash-media" }),
      EMDASH_ROOMS: bindings.durableObject({ worker: "my-emdash-site", exportName: "EmDashRoom" }), // 共同編集
      // EMAIL: bindings.sendEmail(),          // cloudflareEmail() を使うとき
      // CACHE: bindings.kv({ id: "<id>" }),   // kvCache() を使うとき
      // LOADER: bindings.workerLoader(),      // sandboxed プラグイン（Workers Paid）
    },
    exports: { EmDashRoom: exports.durableObject({ storage: "sqlite" }) },
  },
});
```

D1 と R2 は、無ければ最初の `cf deploy` が名前で作る（`--provision` が既定で有効）。以後のデプロイも名前でつながるので、名前を変えない。

### アダプター 14

```jsonc
// wrangler.jsonc
{
  "$schema": "node_modules/wrangler/config-schema.json",
  "name": "my-emdash-site",
  "main": "src/worker.ts",
  "compatibility_date": "2026-12-01", // 作成した日の日付にする
  "compatibility_flags": ["nodejs_compat"],
  "triggers": { "crons": ["* * * * *"] },
  "d1_databases": [{ "binding": "DB", "database_name": "my-emdash-site" }],
  "r2_buckets": [{ "binding": "MEDIA", "bucket_name": "my-emdash-media" }]
  // 任意: "send_email": [{ "name": "EMAIL" }]、"kv_namespaces"、"worker_loaders": [{ "binding": "LOADER" }]
}
```

共同編集を使うときの Durable Object の書き方は、公式ガイドの Co-editing を見る（`exports` と `migrations` は併用できない）。

### 14 から 15 への移行

1. `pnpm add @astrojs/cloudflare@latest astro@latest` と `pnpm add -D cf`
2. `pnpm exec cf migrate --dry-run` で、変わるファイルを見る。よければ `--dry-run` を外す
3. 生成された `cloudflare.config.ts` のバインディング名・Cron・`entrypoint` が、元の設定と同じかを見比べる
4. `pnpm build` を通し、`pnpm exec emdash doctor` の `scheduler wiring` が通ることを確かめる

ローカルの D1 は、`.wrangler/state/v3` を `.cloudflare/state/v3` に写しただけでは記事が空に見える（ファイル名の作り方が、14 は binding 名、15 は D1 の名前に変わったためと見られる）。dev を止め、`v3/d1/miniflare-D1DatabaseObject/` の古い `<64 桁>.sqlite`（`-shm`・`-wal` も一緒に）を、`pnpm dev` で一度開いて作られる新しいファイルの名前に変えると読める。`cp -R` は、写す先のフォルダが既にあると入れ子に写す。

アダプターのエラー文は `cf migrate --bundler vite` を案内するが、cf 1.3.0 に `--bundler` は無く、付けると失敗した（2026-12-24 に実行して確認）。

## Worker の入口

```ts
// src/worker.ts
export {
  EmDashWorker as default,
  EmDashRoom,
  EmDashRoomSite,
  PluginBridge,
} from "@emdash-cms/cloudflare/worker";
```

`export { default, PluginBridge }` の古い形も動くが、予約公開のときに Workers Cache を消せない。`EmDashWorker` に替える。`EmDashWorker` を入口にした本番では、予約公開が予約の時刻から 11 秒以内に一覧と記事のページに出て、それまで `HIT` だった一覧と 404 のキャッシュも同時に消えた（2026-12-25 確認）。

自前の処理を足すときは、`EmDashWorker` を継承する。

```ts
import {
  EmDashRoom, EmDashRoomSite, EmDashWorker, handleRoomUpgrade, PluginBridge,
} from "@emdash-cms/cloudflare/worker";

export { EmDashRoom, EmDashRoomSite, PluginBridge };

export default class extends EmDashWorker {
  async fetch(request: Request) {
    const upgrade = handleRoomUpgrade(request, this.env);
    if (upgrade) return upgrade;
    // 自前のルーティング
    return super.fetch(request);
  }
}
```

## データベース

- **D1**: 雛形は `d1({ binding: "DB", session: "auto", coalesce: true })`。`coalesce` は、同時に出た読み取りを 1 往復にまとめる（実験的）。`session` を使うなら併せて有効にする
- リードレプリカを使うには、D1 側でも有効にする。`placement` で Worker を D1 の近くに固定するなら、レプリカは有効にしない
- `session` は、互換フラグ `global_fetch_strictly_public` と併用できない。併用すると isolate ごとに 5 秒止まり、`A D1 session query hung for 5000ms` が記録される
- **Hyperdrive**: `hyperdrive({ binding: "HYPERDRIVE" })`。`pg >= 8.16.3` を入れ、**クエリキャッシュを切った**設定を使う。有効のままだと、書いた直後の読み取りが古くなり、セットアップが壊れる。接続文字列はパスワードを含むので、作成はユーザーがダッシュボードで行う。sandboxed プラグインは Hyperdrive でも使える
- PostgreSQL の役割の権限、2 つの Hyperdrive 設定を使い分ける方法は、公式の [database](https://docs.emdashcms.com/deployment/database/) を見る

## キャッシュ

2 種類あり、役割が違う。

| | ルートキャッシュ（Workers Cache） | オブジェクトキャッシュ（KV） |
|---|---|---|
| ためるもの | 描いた HTML | クエリの結果 |
| 設定 | `cache: { provider: cacheCloudflare() }` と `routeRules` | `objectCache: kvCache({ binding: "CACHE" })` |
| 効果 | 当たると Worker が動かない | D1 の読み取りが減る |

ルートキャッシュを使うときの注意:

- `cacheCloudflare` は `@astrojs/cloudflare/cache` から import する。`@emdash-cms/cloudflare` の `cloudflareCache()` は 1.0 で無くなった
- 公開ページのルートすべてに規則を付ける。規則が無くても `cacheHint` があるだけで、既定の 2 時間ためられることがある
- `/[...slug]` の規則は `/_emdash/` にも当たるので付けない
- ログイン中の編集者にも、ためたページが返る。編集ツールバーを使うなら `emdash({ toolbar: "client" })`
- 1.6.0 から、存在しない記事の 404 も 60 秒キャッシュされる。`routeRules` のタグが付いていれば、公開した時点で消える
- セットアップ前に開いた空のページが残ることがある。初期データを入れたら `emdash cache invalidate --all` で消す

## 画像とメディア

- メディアは既定で `/_emdash/api/media/file/` から配信される。R2 に公開ドメインを付けたら、`r2({ binding: "MEDIA", publicUrl: "https://media.example.com" })`
- 自動バックアップは、同じバケットの `backups/` に入る。**バケットを公開するときは、この接頭辞を公開しない**
- 画像の縮小には `IMAGES` バインディングを使う。アダプターが自動で足す。Images の無料枠は、月に 5,000 種類の変換まで。無いときや枠を超えたときは、元の大きさのまま配信される

## 秘密の扱い

| 変数 | 用途 |
|---|---|
| `EMDASH_ENCRYPTION_KEY` | プラグインの秘密と SMTP のパスワードの暗号化。無くすと復号できない。DB のバックアップには入らない |
| `EMDASH_SITE_URL` | サイトの公開 URL（秘密ではない）。パスキーとメールのリンクに使う |
| `CF_ACCESS_AUDIENCE` | Cloudflare Access の AUD |

`emdash secrets generate` は、**キーを画面に表示する**。エージェントのシェルで動かすと、会話の記録に残る。生成と登録はユーザーに頼み、次のように 1 操作ずつ案内する。

1. 別のターミナルでプロジェクトを開き、`pnpm exec emdash secrets generate` を実行する。表示された値を、パスワードマネージャーに保存する
2. `pnpm exec cf workers secrets update EMDASH_ENCRYPTION_KEY`（アダプター 14 は `pnpm exec wrangler secret put EMDASH_ENCRYPTION_KEY`）を実行し、入力待ちになったら値を貼って Enter を押す。`wrangler secret put` は、その場で新しい版をデプロイする

`emdash secrets fingerprint <キー>` も、キーを引数に取るのでエージェントは使わない。値を `cloudflare.config.ts`・`wrangler.jsonc`・`import.meta.env` に書かない（ビルド結果に入る）。

キーを替えるときは、新しいキーを先頭に、古いキーをカンマで続ける。すべてのプラグインの秘密を保存し直してから、古いキーを外す。

## マイグレーションとバックアップ

EmDash 自身のテーブルの変更（コアマイグレーション）は、既定の `auto` では新しい版の最初のリクエストで適用される。大きなものは Worker では適用されず、`emdash migrate` を実行するまで 503 を返す。前にしか進まない。

1. デプロイの前に状態を見る: `pnpm build` の後、`pnpm exec emdash migrate --status --cloudflare-config cloudflare.config.ts`（14 は `--wrangler-config wrangler.jsonc`）。D1 では対象の指定が必須。このコマンドは `CLOUDFLARE_API_TOKEN` が要る。無いときは、ログイン済みの wrangler か cf で `SELECT name FROM _emdash_migrations ORDER BY name` を読み、`.emdash/migrations.json` の一覧と比べる
2. 適用待ちがあれば、復元点を作る。D1 の Time Travel は、Free で 7 日、Paid で 30 日まで戻せる。R2 と暗号化キーは戻らない
3. 適用はユーザーの承認を得てから。CI で確実に先に流すなら [core-migrations](https://docs.emdashcms.com/deployment/core-migrations/) を読む

1.3.1 から 1.8.0 では、マイグレーション後の DB でも 1.3.1 のコードが動いた（ローカルの写しで、表示・編集・公開まで）ので、コードだけを巻き戻せる。ほかの版の組み合わせでは、先に手元の写しで試す。

手元に SQL を残すとき、検索を有効にしたサイトでは `wrangler d1 export --remote` をそのまま使えない（FTS5 の仮想テーブルで失敗する）。公式の [Create an offsite D1 dump](https://docs.emdashcms.com/guides/backups/#create-an-offsite-d1-dump) の手順で、4 ファイルに分ける。書き出しにはユーザー情報が入るので、リポジトリの外に置く。

## スキーマを変える

コードのデプロイでは、コレクションとフィールドは変わらない。稼働中のサイトは、管理画面の **Content Types** か `emdash schema ... --url <サイト>` で変える。

- 足すとき: 先にスキーマ、次にそれを使うコード
- 消すとき: 先に使わないコードをデプロイし、その後でフィールドを消す。**消すと列とデータが無くなる**ので、バックアップと、プレビューでの試し消しを済ませ、承認を得る
- 変えた後: 本番の DB の写しをローカルの SQLite に入れ、`emdash export-seed --database <写し>` で `seed/seed.json`（または `.emdash/seed.json`）を最新にする。新しい環境が古い構成で始まるのを防ぐため

## プレビュー環境

本番の DB とバケットを、プレビューにつながない。15 は `cloudflare.config.ts` の `mode` で分け、`astro build --mode preview && cf deploy --prebuilt --mode preview` を使う。14 は Worker Previews か名前付き環境。どちらも公式ガイドの Preview deployments に全文がある。

- パスキーはホスト名ごと。プレビューの URL を `EMDASH_SITE_URL` に渡す。`astro.config.mjs` に本番の `siteUrl` を書くと、プレビューではログインできない
- プレビューの URL は誰でも開ける。空の DB では、最初に開いた人が管理者になれるので、すぐセットアップを済ませるか、Access で守る

## トラブルシューティング

| 症状 | 対処 |
|---|---|
| `D1 binding not found` / `R2 binding not found` | 設定ファイルのバインディング名と、`d1()` / `r2()` の `binding` を揃える |
| デプロイ後に 503 | 大きなマイグレーションが残っている。`emdash migrate --status` で確かめる |
| 予約公開が動かない | `emdash doctor` の `scheduler wiring`。Cron の変更は、反映まで最大 15 分かかる |
| `Email is not configured` | メールの経路が無い。`email-and-forms.md` |
| `exceededCpu` | Free の CPU 上限。Workers Paid にするか、`limits` を上げる |
| 画像が元の大きさのまま | `IMAGES` バインディングが無いか、変換の無料枠を超えた |
| `The Worker doesn't export EmDashRoomSite` | `src/worker.ts` の export が足りない |
