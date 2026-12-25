---
name: emdash-cms
description: "EmDash（Cloudflare 発の TypeScript/Astro ベース CMS、emdash 1.8 基準）の導入判断・セットアップ・構成・更新・運用。新規作成（pnpm create emdash）、既存 Astro サイトへの統合、0.x から 1.x への更新、Cloudflare D1/R2/KV と Node/SQLite、コンテンツモデルと getEmDashCollection、Portable Text、認証、プラグイン開発、メール・フォーム、WordPress 移行、MCP、CLI。トリガー: 『EmDash をセットアップして』『このサイトに EmDash を入れるべきか判断して』『既存の Astro サイトに EmDash を統合して』『EmDash を最新版に上げて』『EmDash でコンテンツタイプを作って』『EmDash プラグインを作って』『WordPress から EmDash に移行して』『EmDash に問い合わせフォームを追加して』。デプロイは /deploy-astro-cloudflare を案内する。"
---

# EmDash CMS Skill

## 概要・適用範囲

EmDash は Cloudflare 発の CMS で、WordPress の精神的後継として設計されている。Astro の integration として動き、管理画面とサイトへのコンテンツ配信を 1 パッケージで担う。スキーマはコードではなくデータベースに入る。ライセンスは MIT。

このスキルが受け持つのは、導入の判断、構成の選択、つまずきやすい所の回避、日本語での案内。API の細部は版とともに変わるので、写しを持たずに公式の資料を引く（次の節）。**デプロイの実行**は `deploy-astro-cloudflare` の担当。同スキルは手動起動専用なので、ユーザーに `/deploy-astro-cloudflare` の起動を案内する。

## 版の確認と、情報の引き方

基準は **emdash 1.8.0（2026-12-14 公開）、2026-12-24 確認**。作業の前に、対象プロジェクトに入っている版と最新版を見る。

```bash
pnpm list emdash @emdash-cms/cloudflare @astrojs/cloudflare astro   # 既存プロジェクト
pnpm view emdash version && pnpm view @astrojs/cloudflare version    # 最新
```

- 1.0.1 以降は semver に従い、破壊的変更はメジャー版だけに入る。**1.x のマイナー差は止まる理由にならない**。使う API だけを下の資料で確かめて進める
- 対象が 0.x、または最新が 2.x 以上のときは、このスキルのコード例を使う前に、公式の更新ガイドと該当 API を読む
- npm の `emdash@1.0.0` は誤公開の版で、正式版ではない（deprecated）。1.0 系の最初の正式版は 1.0.1

調べる順番:

1. **プロジェクト内の公式スキル**: `pnpm create emdash` で作ったプロジェクトには `.agents/skills/` に `building-emdash-site`・`creating-plugins`・`emdash-cli` が入っている（`.claude/skills` からも読める）。スキーマ・seed・クエリ・プラグインの書き方はこれを先に読む。無いプロジェクトには `npx skills add emdash-cms/skills` で入れられる（入れる前にユーザーに確認する）
2. **docs の検索 MCP**: `https://docs.emdashcms.com/mcp`（`search_docs` だけ・認証不要）。雛形の `.mcp.json` に登録済み。検索語は外部に送られるので、案件名・秘密・未公開の情報を入れない
3. **docs とソース**: https://docs.emdashcms.com 、`https://github.com/emdash-cms/emdash` の `docs/src/content/docs/`。入っている版と同じタグ（`emdash@1.8.0` の形）で読む

## 構成の選び方

### 導入するか

- 向いている: ブログ・お知らせ・事例など、更新の多いコンテンツを持つサイト。Astro で作っていて Cloudflare か Node で動かせる
- 慎重に: 更新がほとんど無いサイト（静的なままのほうが軽い）、EC・会員制が中心のサイト、ページビルダーで作った WordPress の移行（`references/wordpress-migration.md` の事前判定）
- 既存サイトでは、更新の多いコレクションだけを先に移し、ほかのページは今のまま残す形から始められる

### プラットフォームとプラン

| 項目 | 既定 | 別の選択をする場面 |
|---|---|---|
| 実行環境 | Cloudflare Workers | 自前のサーバーや既存の Node 運用がある → Node.js |
| DB | D1（`d1()`） | 既存の PostgreSQL を使う → `hyperdrive()`。Node は `sqlite()` / `libsql()` / `postgres()`。PostgreSQL では内蔵の全文検索が使えない |
| メディア | R2（`r2()`） | Node は `local()` か `s3()` |
| アダプター | `@astrojs/cloudflare` 15 + `cloudflare.config.ts` + `cf` CLI | 14 + `wrangler.jsonc` で動いている既存サイトは、そのままでよい |
| プラン | Workers Paid を勧める | Free では sandboxed プラグインが動かず、メールは検証済みの宛先にしか送れず、CPU 時間 10ms の上限で管理画面の操作が失敗する報告がある（emdash の issue #4218） |

### 必要な版

| パッケージ | 版 | 備考 |
|---|---|---|
| emdash / @emdash-cms/cloudflare | 1.8.x | 2 つは同じ版に揃える（peer が完全一致） |
| astro | 6 以上（雛形は `^7.5.0`） | |
| @astrojs/cloudflare | 15.x（astro `^7.5.0` が要る） | 14.x も可 |
| @astrojs/react・react・react-dom | 必須 | 管理画面が React。登録を忘れると管理画面が開かない |
| cf | 1.x | アダプター 15 のデプロイと資源の操作 |
| Node.js | 22.16 以上（Astro 7.4 以降を使うなら 22.23.4 以上） | |

`@emdash-cms/plugin-forms` などのプラグインは、本体と別の版番号を持つ。

## 新規サイトの作成

```bash
pnpm create emdash@latest my-site --template cloudflare:blog --pm pnpm --yes
```

- テンプレートは `blog` / `starter` / `marketing` / `portfolio`、プラットフォームは `cloudflare` / `node`。`--yes` を付けないと対話で選べる。sandboxed プラグインを使うなら `--sandboxed-plugins`
- 生成物: `astro.config.mjs`、`cloudflare.config.ts`、`src/worker.ts`、`src/live.config.ts`、`seed/seed.json`、`.mcp.json`、`AGENTS.md`、`.agents/skills/`、`.env`
- `.env` には生成済みの `EMDASH_ENCRYPTION_KEY` が入っている。**開いたり表示したりしない**。本番で使う前に、ユーザーに控えの保管を頼む
- `pnpm dev` を起動し、`http://localhost:4321/_emdash/admin/` を開くとセットアップ画面に進む。最初の管理者が作られるまで、誰でもセットアップできる状態なので、公開 URL に出したらすぐ済ませる

## 既存の Astro サイトへの統合

依頼がこれのときは、着手前に次の 3 点を決めて、ユーザーに確認する。

1. **出力モード**: 公式の案内は `output: "server"`。静的なページが多いサイトでは、`output: "static"` のままアダプターを足し、CMS を読むページだけ `export const prerender = false` にする形もある（emdash 1.3.1 の実サイトで動作を確認。1.8 では、使う前に自分のビルドで確かめる）。prerender したページは、次のビルドまで編集が反映されない
2. **Worker の入口**: EmDash の入口に置き換わる。既存の Worker が `/api/*` などを受けているなら、Astro の API ルートへ移すか、`EmDashWorker` を継承して自前の処理を足す（`references/cloudflare-deploy.md`）
3. **既存ルートとの衝突**: EmDash は `/_emdash/` を占有し、`/sitemap.xml` と `/robots.txt` も返す

手順:

1. 依存を入れる。

   ```bash
   # Cloudflare
   pnpm add emdash @emdash-cms/cloudflare @astrojs/cloudflare @astrojs/react react react-dom
   pnpm add -D cf wrangler
   # Node
   pnpm add emdash @astrojs/node @astrojs/react react react-dom
   ```

2. `astro.config.mjs` に `react()` と `emdash()` を足す。

   ```js
   import cloudflare from "@astrojs/cloudflare";
   import react from "@astrojs/react";
   import { d1, r2 } from "@emdash-cms/cloudflare";
   import { defineConfig } from "astro/config";
   import emdash from "emdash/astro";

   export default defineConfig({
     output: "server",
     adapter: cloudflare(),
     integrations: [
       react(), // 管理画面に必須
       emdash({
         database: d1({ binding: "DB", session: "auto", coalesce: true }),
         storage: r2({ binding: "MEDIA" }),
       }),
     ],
   });
   ```

   Node では `import emdash, { local } from "emdash/astro"` と `import { sqlite } from "emdash/db"` を使い、`database: sqlite({ url: "file:./data.db" })`、`storage: local({ directory: "./uploads", baseUrl: "/_emdash/api/media/file" })`、アダプターは `node({ mode: "standalone" })`。

3. `src/live.config.ts` を作る。すでにあれば、`collections` に `_emdash` を足す。

   ```ts
   import { defineLiveCollection } from "astro:content";
   import { emdashLoader } from "emdash/runtime";

   export const collections = {
     _emdash: defineLiveCollection({ loader: emdashLoader() }),
   };
   ```

4. Cloudflare では `cloudflare.config.ts` と `src/worker.ts` を作る（全文は `references/cloudflare-deploy.md`）。
5. `.gitignore` に `.emdash/migrations.json`・`.cloudflare`・`.wrangler`・`.env`・`data.db`・`data.db-*`・`uploads` を足す。
6. Tailwind CSS 4 を併用するなら、`@tailwindcss/vite` を `vite.plugins` に足す（`tailwind.config.js` は作らない）。
7. `pnpm build` を通し、`pnpm dev` で管理画面・記事の公開・公開ページの表示までを確かめる。

暗号化キー（`EMDASH_ENCRYPTION_KEY`）は、プラグインの秘密を保存するときに要る。生成と登録は `references/cloudflare-deploy.md` の「秘密の扱い」に従い、ユーザーに実行してもらう。

## 既存サイトの更新

```bash
npx upgrade-emdash@latest --dry-run   # 計画だけ。ファイルは変わらない
npx upgrade-emdash@latest             # 依存と公式スキルを更新し、.emdash/UPGRADE.md を作る
```

- `.emdash/UPGRADE.md` に、またいだ変更とマイグレーションの差分が出る。1 項目ずつ、このプロジェクトに当たるかを見る
- 使えるのは emdash 0.35.0 以上。それより古いサイトは、バックアップを取ってから 0.35.0 に上げ、その後で使う
- 0.x から 1.x へは [公式の更新ガイド](https://docs.emdashcms.com/upgrade-to-v1/) を読む。主な破壊的変更: `emdash dev` の廃止（`astro dev` を使う）、`cloudflareCache()` の廃止（`@astrojs/cloudflare/cache` の `cacheCloudflare()` を使う）、`Comments` / `CommentForm` の import 元が `emdash/ui/comments` に、`experimental.registry` が `registry` に
- マイグレーションは前にしか進まない。追加があるときは、**起動・デプロイの前に復元できるバックアップを取る**。既定では、新しい版の最初のリクエストで自動適用される
- 1.4.0 から `cacheHint` は `lastModified` を持たず、CMS を読むページに Astro が付けていた `Cache-Control: no-cache` が付かなくなる。更新前と同じにするなら、ページで `Astro.response.headers.set("Cache-Control", "no-cache")` を付ける
- アダプターを 14 から 15 に上げるのは別の作業として扱う。15 は Wrangler の設定ファイルを読まず、`cloudflare.config.ts` が無いとビルドが止まる。変換は `pnpm exec cf migrate --dry-run` で差分を見てから

## コンテンツモデルとクエリ

コレクションとフィールドは、管理画面の **Content Types**、`emdash schema`、または新規サイトの `seed/seed.json` で作る。seed は空の DB にだけ効き、稼働中のサイトには影響しない。

型は `astro dev` の間、`emdash-env.d.ts` に自動で書かれる（手で直さない。リンターの対象から外す）。リモートの型だけが要るときに `emdash types --url <サイト>` を使う。

```astro
---
import { decodeSlug, getEmDashEntry } from "emdash";
import { Image, PortableText } from "emdash/ui";

const slug = decodeSlug(Astro.params.slug);
if (!slug) return Astro.rewrite("/404");

const { entry: post, error, cacheHint } = await getEmDashEntry("posts", slug);
if (error) throw error;
if (Astro.cache?.enabled) Astro.cache.set(cacheHint);
if (!post) return Astro.rewrite("/404");
---
{post.data.featured_image && <Image image={post.data.featured_image} priority />}
<h1>{post.data.title}</h1>
<PortableText value={post.data.content} />
```

```ts
import { getEmDashCollection } from "emdash";

// 公開済みが既定。並び替えは DB の列名（snake_case）で書く
const { entries, error, nextCursor, hasMore, cacheHint } = await getEmDashCollection("posts", {
  where: { category: "news" }, // タクソノミー名かフィールド名。複数キーは AND、配列は OR
  orderBy: { published_at: "desc" },
  limit: 10, // 続きは cursor か offset（併用しない）
});
```

- フィールド型は 17 種（`string` / `text` / `url` / `slug` / `number` / `integer` / `boolean` / `datetime` / `select` / `multiSelect` / `portableText` / `image` / `file` / `reference` / `json` / `repeater` / `blocks`）。ページを部品で組むなら `blocks` と `emdash/ui` の `Blocks`
- `reference` の値は `data` に入らない。`getEmDashEntry` の `references` オプションで取り出す
- 独自の Portable Text ブロックは `<PortableText components={{ type: { ... }, marks: { ... } }} />` で描画を差し替える

## 認証

- ログインはパスキーが基本。`authProviders` に GitHub / Google / Microsoft / Atmosphere を足せる。マジックリンクと招待メールには、メールの設定が要る
- Cloudflare Access を使うなら `auth: access({ ... })`。設定すると、ほかのログイン方法は無効になる
- ページ側では `Astro.locals.user` を見る。ロールは数値で、Subscriber 10 / Contributor 20 / Author 30 / Editor 40 / Admin 50
- パスキーはホスト名に結び付く。**セットアップは本番のドメインで行う**か、先に `EMDASH_SITE_URL` を設定する。後からドメインを変えると、前のパスキーは使えない

## プラグイン

- **sandboxed（既定）**: 隔離して動く。Cloudflare では Workers Paid と `LOADER` バインディング、Node では `@emdash-cms/sandbox-workerd` が要る
- **native**: サイトと同じプロセスで動く。React の管理画面、Portable Text の描画コンポーネント、ページへのスクリプト挿入が要るときだけ選ぶ

フックは、必要な capability を宣言していないと**エラーにならずに無視される**。開発の手順・capability・配布（plugin registry）は `references/plugin-development.md`。

## メール・フォーム・WordPress 移行

- メールは `cloudflareEmail()`（Cloudflare Email Service）か、本体に内蔵の SMTP。フォームは `@emdash-cms/plugin-forms`。`references/email-and-forms.md`
- WordPress 移行は、始める前に移行できるサイトかを判定する。`references/wordpress-migration.md`

## サイトの MCP サーバー

`https://<サイト>/_emdash/api/mcp` は、記事・スキーマ・メディア・設定を操作する MCP サーバー（docs の検索 MCP とは別物）。既定で有効で、Bearer トークンが要る。要らなければ `mcp: false`。トークンのスコープは作業に要る分だけにし、`admin` を既定にしない。ツールの一覧は `tools/list` で見る。

## 落とし穴

実際のサイトで起きたことと、公式が挙げているもの。

| 症状 | 原因と対処 |
|---|---|
| ビルドが `Found wrangler.jsonc but no cloudflare.config.ts` で止まる | アダプター 15 は Wrangler の設定を読まない。`cf migrate` で変換するか、14 のまま使う |
| 管理画面が「Loading EmDash...」のまま | `integrations` に `react()` が無い。リバースプロキシを挟むなら `/_astro` も転送する |
| クエリが live collection のエラーを返す | `src/live.config.ts` に `_emdash` が無い |
| 管理画面や API が 404 | `trailingSlash: "always"`（1.3.1 で発生）。`"ignore"` にする |
| 存在しない記事で 500（`ForbiddenRewrite`） | prerender した 404 ページへ `Astro.rewrite()` した。404 も都度描画にするか、404 の中身を部品にして `Astro.response.status = 404` で描く |
| 画像が `[object Object]` になる | 画像フィールドはオブジェクト。`emdash/ui` の `Image` に渡す |
| 一覧で SEO 欄の画像・説明が空 | `data.seo` が付くのは 1 件取得のときだけ。一覧に出す画像は、通常のフィールドに持たせる |
| リンクが切れる・関連データが空 | `entry.id` は URL 用（slug）、`entry.data.id` は DB の ID。リンクには前者、API には後者 |
| `/sitemap-<コレクション>.xml` が 404 | コレクションの SEO が無効。seed の `supports` に `"seo"` を入れるか、管理画面で有効にする。個別ページの無いコレクションは Routable を切る |
| 公開したのに古いページが出る | ルートキャッシュ。`cacheHint` を渡しているかを見る。DB を直接変えたときは `emdash cache invalidate` |
| 予約公開が動かない | Cron Trigger か `scheduled` ハンドラが無い。`pnpm exec emdash doctor` の `scheduler wiring` で確かめる（D1 の構成では `database` の項目は失敗するが、無視してよい） |
| 別ホストからパスキーを登録できない（`Invalid origin`） | 許可するオリジンを `EMDASH_ALLOWED_ORIGINS` で渡す。`astro.config` の `allowedOrigins` は、1.8.0 でも実行時に渡らない（`buildSerializableConfig` に無い） |
| `/_emdash` を Access で守ったら画像が出ない | `/_emdash/api/media/file/`・`/_emdash/api/search`・`/_emdash/api/comments/` 用に、Bypass のアプリケーションを別に作る（公式の Set up Access の手順 2） |
| `sitemap-0.xml` に `/_emdash/visual-editing/comments/` が載る（`@astrojs/sitemap` + 1.8.0） | `sitemap({ filter: (page) => !new URL(page).pathname.startsWith("/_emdash/") })` で除く |
| 新規の記事が English になる | Astro の `i18n` が無い。日本語だけのサイトは `i18n: { defaultLocale: "ja", locales: ["ja"] }` を足す（ローカルで確認。既存の English の記事の公開ページはそのまま表示された） |
| 記事の「執筆者」の候補が空 | 候補は、管理画面の「執筆者」（Bylines）で登録した人だけ。まず登録があるかを見る。「ユーザー」から選ぶ「投稿者」とは別の欄で、「投稿者」は最初の保存の後に出る |
| 新規の記事で、公開と予約公開の欄が出ない | 「下書きを保存」を一度押すと出る |

## 確認を取ってから行うこと

次は、対象（環境・DB 名・サイトの URL）を示し、ユーザーの承認を得てから実行する。取り消せないか、公開中のサイトに影響するため。

- デプロイ、D1 / R2 / KV の作成、本番・プレビューの DB へのマイグレーションや SQL の実行
- 稼働中のサイトの `emdash schema remove-field` / `schema delete`、`emdash site import`

ローカルの開発・ビルド・型の生成・読み取りのコマンドは、確認なしで進めてよい。

秘密（暗号化キー・API トークン・SMTP のパスワード・DB の接続文字列）は、エージェントが生成・入力・表示しない。ユーザーが別のターミナルか管理画面で入力する。

## 詳細資料

- `references/cloudflare-deploy.md` ─ Cloudflare の設定ファイル、Worker の入口、DB・キャッシュ・画像、秘密、バックアップ、プレビュー
- `references/cli.md` ─ `emdash` CLI の選び方
- `references/plugin-development.md` ─ プラグインの形式・capability・配布
- `references/email-and-forms.md` ─ メールの経路とフォーム
- `references/wordpress-migration.md` ─ 移行の判定と手順
- 有料ページ・ボットへの課金（x402）: https://docs.emdashcms.com/guides/x402-payments/
