# EmDash プラグイン開発

基準: emdash 1.8.0 / @emdash-cms/plugin-cli 0.13.9（2026-12-24 確認）。ここには、形式の選び方・構成・落とし穴だけを書く。API の細部は、プロジェクト内か `emdash-cms/skills` の `creating-plugins` スキルと、公式 docs の [plugins/](https://docs.emdashcms.com/plugins/overview/) を読む。

## 形式の選び方

迷ったら sandboxed から始める。

| 項目 | sandboxed（既定） | native |
|---|---|---|
| 実行環境 | 隔離して動く。Cloudflare は Dynamic Workers、Node は `workerd` の子プロセス | サイトと同じプロセス |
| 登録先 | `sandboxed: []`。`plugins: []` でも動くが、隔離も制限も無くなる | `plugins: []` だけ |
| 導入 | plugin registry から管理画面で入れる。または npm + 設定ファイル | npm + 設定ファイル + 再デプロイ |
| 1 回の呼び出しの制限 | Cloudflare は CPU 50ms・サブリクエスト 30・30 秒。Node は 30 秒だけ | なし |
| capability | 隔離の境界で強制される | `ctx` の API とフックの登録は制限される。ただし `fetch()` や `process.env` を直接使えるので、安全の境界ではない |
| 管理画面 | Block Kit（JSON）と `settingsSchema` | React も使える |

native を選ぶのは、次のどれかが要るときだけ。

1. React の管理画面やウィジェット
2. Portable Text の独自ブロックと、その描画コンポーネント
3. 公開ページへの HTML・スクリプト・スタイルシートの挿入（`page:fragments`）。meta・許可された `link`・JSON-LD だけなら、sandboxed の `page:metadata` で足りる

## 最小コード例

sandboxed は、`emdash-plugin.jsonc`（識別情報と権限）と `src/plugin.ts`（フックとルート）の 2 つで書く。

```jsonc title="emdash-plugin.jsonc"
{
	"$schema": "./node_modules/@emdash-cms/plugin-cli/schemas/emdash-plugin.schema.json",
	"slug": "plugin-hello",
	"publisher": "did:plc:abc123def456",
	"license": "MIT",
	"author": { "name": "Jane Doe", "url": "https://example.com" },
	"security": { "email": "security@example.com" },
	"capabilities": ["content:read"],
	"allowedHosts": [],
	"storage": { "events": { "indexes": ["savedAt"] } }
}
```

```typescript title="src/plugin.ts"
import type { SandboxedPlugin } from "emdash/plugin";

const plugin: SandboxedPlugin = {
	hooks: {
		"content:afterSave": {
			handler: async (event, ctx) => {
				const savedAt = new Date().toISOString();
				const contentId = String(event.content.id);
				await ctx.storage.events.put(`${savedAt}:${contentId}`, {
					savedAt,
					collection: event.collection,
					contentId,
				});
				ctx.log.info("Content save recorded", { collection: event.collection, contentId });
			},
		},
	},
	routes: {
		recent: {
			handler: async (_routeCtx, ctx) => {
				const result = await ctx.storage.events.query({ limit: 10 });
				return { events: result.items }; // items は { id, data }
			},
		},
	},
};

export default plugin;
```

- ルートは `/_emdash/api/plugins/<slug>/<ルート名>` で呼べる。既定は認証必須で、公開するときだけ `public: true` を付ける
- `capabilities`・`allowedHosts`・`storage` を変えたら、必ず版を上げる。入れたサイトは、前の権限に同意した状態だから

native は、descriptor（設定の読み込み時に使う）と `createPlugin`（実行時に動く）を、1 ファイルから名前付きで export する。

```typescript title="src/index.ts"
import { definePlugin } from "emdash";
import type { PluginDescriptor } from "emdash";

export type AnalyticsOptions = { enabled?: boolean };

export function analyticsPlugin(options: AnalyticsOptions = {}): PluginDescriptor<AnalyticsOptions> {
	return {
		id: "analytics",
		version: "0.1.0",
		format: "native",
		entrypoint: "@my-org/plugin-analytics",
		options,
		adminEntry: "@my-org/plugin-analytics/admin",
		adminPages: [{ path: "/dashboard", label: "Dashboard", icon: "chart" }],
	};
}

export function createPlugin(_options: AnalyticsOptions = {}) {
	return definePlugin({
		id: "analytics",
		version: "0.1.0",
		capabilities: ["content:read"],
		storage: { events: { indexes: ["type", "createdAt"] } },
		admin: {
			entry: "@my-org/plugin-analytics/admin",
			pages: [{ path: "/dashboard", label: "Dashboard", icon: "chart" }],
		},
		hooks: {
			"content:afterSave": async (event, ctx) => {
				await ctx.storage.events.put(`evt_${Date.now()}`, {
					type: "content:save",
					contentId: String(event.content.id),
					createdAt: new Date().toISOString(),
				});
			},
		},
		routes: {
			stats: {
				// 引数は 1 つ。sandboxed の (routeCtx, ctx) と違う
				handler: async (ctx) => {
					const today = new Date().toISOString().split("T")[0];
					return { today: await ctx.storage.events.count({ createdAt: { gte: today } }) };
				},
			},
		},
	});
}

export default createPlugin;
```

- `id` と `version` は、descriptor と `definePlugin()` で同じ値にする。`adminEntry` と `admin.entry` も揃える
- 外部と通信するときだけ、`network:request` と `allowedHosts` を足す
- 独自ブロックの描画は、`componentsEntry` が指すモジュールから `export const blockComponents = { youtube: YouTube }`（名前は固定）で渡す

## 登録と sandbox

```js title="astro.config.mjs"
import { sandbox } from "@emdash-cms/cloudflare";

emdash({
	sandboxed: [hello],
	plugins: [analyticsPlugin()],
	sandboxRunner: sandbox(), // Node では "@emdash-cms/sandbox-workerd/sandbox"
});
```

- **Cloudflare**: Workers Paid、`LOADER` バインディング、Worker の入口での `PluginBridge` の export の 3 つが要る。どれかが欠けても、サイトは動いたまま sandboxed プラグインだけが読み込まれない。設定ファイルと入口の書き方は `cloudflare-deploy.md`
- **Node**: `pnpm add @emdash-cms/sandbox-workerd workerd` を入れ、`sandboxRunner` に文字列を渡す。Alpine などの musl のイメージでは動かない
- データベースは D1 でも Hyperdrive でも使える。`sandbox: false` はデバッグ用で、隔離が無くなる。本番では使わない（Cloudflare では起動しない）

## capability とフック

**content・media・comment・byline・email・`page:fragments` のフックは、登録に capability が要る。無いと、ビルドもインストールも成功したまま、そのフックだけが動かない。** 管理画面には何も出ず、サーバーのログに `[hooks] Plugin "<id>" declares <フック名> hook without <capability> capability — skipping` が出る。フックが発火しないときは、コードより先にこのログを見る。

| フック | 要る capability |
|---|---|
| `content:beforeSave` | `content:write` |
| `content:beforeDelete`、`content:after*` | `content:read` |
| `content:beforePublish` / `beforeSchedule` / `beforeUnpublish`（公開を止める） | `hooks.content-policy:register` |
| `media:beforeUpload` | `media:write` |
| `media:afterUpload` | `media:read` |
| `comment:*` | `users:read` |

ここに無いフックと capability の一覧は、公式の [hooks](https://docs.emdashcms.com/reference/hooks/) と [capabilities](https://docs.emdashcms.com/plugins/creating-plugins/capabilities/) を見る。間違えやすい点:

- `ctx.storage`・`ctx.kv`・`ctx.settings` は、capability なしで使える。`ctx.storage` のコレクションは宣言が要る
- 保存と同時に公開するために `content:beforeSave` で `status` を返しても無視される。`content:publish` を宣言して `ctx.content.publish()` を呼ぶ
- 隔離して動かすと、フックの `dependencies`・`errorPolicy`・`timeout` は効かず、読み込んだ順に動く
- `read:content`・`network:fetch` などの古い名前は、manifest の検証と公開で拒否される

## 開発と配布

CLI は `emdash-plugin`（`@emdash-cms/plugin-cli`）。サイト用の `emdash` とは別のコマンドで、`login` も別物（こちらは公開者のログイン）。

```bash
pnpm dlx @emdash-cms/plugin-cli init my-plugin   # 雛形（テストと creating-plugins スキルも入る）
pnpm exec emdash-plugin dev                      # 変更を見てビルドし直す
pnpm exec emdash-plugin validate                 # manifest の検査（通信なし）
pnpm exec emdash-plugin bundle --validate-only   # 公開できる形かの検査
```

- テストは `@emdash-cms/plugin-test`。`createPluginTestHost()` はフックとルートを直接呼ぶ。`createPluginRuntimeTestHost()` は、記事の保存などの実際の操作からプラグインに届くかを確かめる
- 公開先は plugin registry（https://plugins.emdashcms.com ）。Atmosphere アカウントでログインする。**`login` と `publish` は外部に出る操作なので、対象の slug・版・公開者を示し、ユーザーの承認を得てから行う**。ログインはユーザーがブラウザで行う
- 同じ版は公開し直せない。registry は実験的なので、`@emdash-cms/plugin-cli` は版を固定する。手順は公式の [publishing](https://docs.emdashcms.com/plugins/creating-plugins/publishing/)
- native は registry に出せないので npm で配る。旧 marketplace は、すでに入れたプラグインの更新のためだけに残っている。新しく使わない

## 設定と秘密

利用者が変える値は `ctx.settings`、内部の状態は `ctx.kv` に置く。`admin.settingsSchema` で `type: "secret"` にした値は、`EMDASH_ENCRYPTION_KEY` で暗号化して保存される。Block Kit の `secret_input` は表示を隠すだけで、暗号化はしない。API キーなどの値は、ユーザーが管理画面で入力する。

manifest の `admin` に `pages` か `widgets` を書いたら、`admin` という名前のルートが要る。

## トラブルシューティング

| 症状 | 原因と対処 |
|---|---|
| フックが発火しない | capability の宣言漏れ。ログの `skipping` を探す |
| `ctx.content`・`ctx.media`・`ctx.http`・`ctx.users` などが `undefined` | 対応する capability が無い |
| `ctx.email` が `undefined` | `email:send` の宣言か、有効なメールの配信役のどちらかが無い（`email-and-forms.md`） |
| sandboxed プラグインが読み込まれない、管理画面からの導入が `SANDBOX_NOT_AVAILABLE` | `sandboxRunner` が未設定か、使えない。ログの `Plugin sandbox is configured but not available on this platform:` の後に理由が出る。`LOADER`・`PluginBridge`・Workers Paid（Node は `workerd`）を見る |
| `slug` が拒否される | 小文字で始め、小文字・数字・`_`・`-` で 64 文字まで。native の `id` は小文字・数字・`-` にする（`_` は使えない） |
| `bundle` が `network:request` でエラー | `allowedHosts` が空。`network:request:unrestricted` では逆に空にする |
