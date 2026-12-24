# EmDash のメールとフォーム

基準: emdash 1.8.0 / @emdash-cms/plugin-forms 0.2.17（2026-12-24 確認）。正本は公式の [Email Setup](https://docs.emdashcms.com/guides/email/) と [Deploy to Cloudflare](https://docs.emdashcms.com/deployment/cloudflare/) の Email の節。

## 全体の流れ

```
Forms などのプラグイン（email:send）        EmDash 本体（マジックリンク・招待など）
        │ ctx.email.send()                          │
        ▼                                           │
  email:beforeSend                                  │
        ▼                                           ▼
  email:deliver ─ 配信役（有効なのは常に 1 つ）
        ├─ cloudflareEmail()   → Cloudflare Email Service（send_email バインディング）
        └─ 内蔵の SMTP         → 手持ちの SMTP サーバー（管理画面か EMAIL_SMTP_* で設定）
        ▼
  email:afterSend（プラグインが送ったメールだけ）
```

マジックリンクや招待などの本体のメールは、認証の情報を含むので `email:beforeSend` と `email:afterSend` を通らない。

配信役が無いと、マジックリンクは `Email is not configured` になり、招待はリンクを手で渡すことになり、プラグインの `ctx.email` は `undefined` になる。

**開発で動いても、本番の確認にはならない。** `astro dev` では、ほかに配信役が無ければ、メールは送られずにターミナルに出る（`GET /_emdash/api/dev/emails` でも見られる）。この仕組みは本番には無い。

## 配信役の選び方

| | `cloudflareEmail()` | 内蔵の SMTP |
|---|---|---|
| 向いている | Cloudflare で動かし、送信元のドメインも Cloudflare にある | Node で動かす、または契約済みの SMTP を使う |
| 要るもの | 送信ドメインの登録、`EMAIL` バインディング、プラグインの登録 | SMTP のホスト・ユーザー・パスワード。Cloudflare では `nodejs_compat` |
| 費用 | 下の「料金と上限」 | SMTP の契約による |

設定ファイルに書いたプラグインは、最初のデプロイから有効になる。配信役のプラグインが 1 つなら自動で選ばれる。複数あるときと、プラグインを入れたまま SMTP を使うときだけ、**Settings → Email** で選ぶ。確認は、同じ画面の **Send Test Email**。

## `cloudflareEmail()`

1. 送信ドメインを登録する。Cloudflare ダッシュボードの **Compute → Email Service → Email Sending**、または `pnpm exec wrangler email sending enable <ドメイン>`。DNS を変える操作なので、対象のドメインを示して承認を得る。反映は通常 5〜15 分、長いと 24 時間
2. バインディングを足す。`cloudflare.config.ts` の `worker.env` に `EMAIL: bindings.sendEmail(),`。アダプター 14 は `wrangler.jsonc` に `"send_email": [{ "name": "EMAIL" }]`
3. プラグインを登録してデプロイし、**Settings → Email** からテスト送信する

```js title="astro.config.mjs"
import { cloudflareEmail } from "@emdash-cms/cloudflare/plugins";

emdash({
	plugins: [
		cloudflareEmail({
			from: { email: "cms@mails.example.com", name: "My Site" }, // 登録済みのドメイン
			replyTo: "hello@example.com", // 任意。メッセージ側の replyTo が優先
			// binding: "EMAIL",          // 任意。既定は "EMAIL"
		}),
	],
});
```

EmDash のメールは、宛先 1 件・cc・replyTo・テキスト・HTML だけを持つ。BCC と添付は使えない。

### 料金と上限

Email Sending は public beta で、GA の告知は見つからない（2026-12-24 時点）。値は変わるので、見積もりの前に [Pricing](https://developers.cloudflare.com/email-service/platform/pricing/) と [Limits](https://developers.cloudflare.com/email-service/platform/limits/) を見る。

- Workers Free: 検証済みの宛先にだけ送れる。**問い合わせの自動返信のように、任意の相手に送るなら Workers Paid が要る**
- Workers Paid: 月 3,000 通まで込み、超過は 1,000 通ごとに 0.35 ドル。検証済みの宛先への送信は、どのプランでも無料
- 1 通は添付込みで 25 MiB、宛先は to・cc・bcc の合計で 50 件まで。新しいアカウントは、1 日の上限が低く始まる

## 内蔵の SMTP

どちらかで設定する。パスワードの入力はユーザーが行う。エージェントは値を聞かず、表示もしない。

- **管理画面**: **Settings → Email** で SMTP を選び、入力して保存する。パスワードの保存に `EMDASH_ENCRYPTION_KEY` が要る。環境変数より優先される
- **環境変数**: `EMAIL_SMTP_HOST`・`EMAIL_SMTP_USER`・`EMAIL_SMTP_PASS` が必須。`EMAIL_SMTP_PORT` の既定は 587。`EMAIL_SMTP_USER` がメールアドレスでないなら、`EMAIL_SMTP_FROM_EMAIL` か `EMAIL_SMTP_FROM` も要る。Cloudflare での登録は `cloudflare-deploy.md` の「秘密の扱い」と同じ手順。Node は `.env` を自動で読まないので、`node --env-file=.env` で起動する

TLS が必須で、ポート 25 は使えない。

## 自作の配信プラグイン

SMTP で送れないサービスの HTTP API を使うときだけ作る。Node 向けには、コミュニティ製の [`emdash-smtp`](https://github.com/masonjames/emdash-smtp) が Resend・SendGrid などに対応している（公式ガイドが案内。このスキルでは動作を確かめていない）。

```ts
import { definePlugin } from "emdash";
import type { PluginDescriptor } from "emdash";
import type { EmailDeliverEvent } from "emdash/plugin";

export function createPlugin() {
	return definePlugin({
		id: "my-email",
		version: "1.0.0",
		capabilities: ["hooks.email-transport:register"], // ctx.http を使うなら network:request と allowedHosts も
		hooks: {
			"email:deliver": {
				exclusive: true,
				timeout: 30_000, // 既定の 5 秒では、外部への接続に足りないことがある
				handler: async ({ message }: EmailDeliverEvent) => {
					// message: { to, cc?, replyTo?, subject, text, html? }
					// 失敗は throw する。握りつぶすと、送れたことになる
				},
			},
		},
	});
}

export function myEmail(): PluginDescriptor {
	return {
		id: "my-email",
		version: "1.0.0",
		entrypoint: "@my-org/my-email", // このモジュールを解決できる名前
		format: "native",
		options: {},
		capabilities: ["hooks.email-transport:register"],
	};
}
```

Worker のバインディングの読み方とエラーの扱いは、公式の実装 `packages/cloudflare/src/plugins/cloudflare-email.ts` を見る。

## Forms プラグイン

```bash
pnpm add @emdash-cms/plugin-forms @cloudflare/kumo@2.19.0 @phosphor-icons/react @lingui/react@^5.9.4 react react-dom
```

`@cloudflare/kumo` は完全一致、`@lingui/react` は 5 系が要る。版を付けないと、合わない最新版が入る。上の値は 0.2.17 のもので、別の版では `pnpm view @emdash-cms/plugin-forms peerDependencies` に合わせる。

```js title="astro.config.mjs"
import { formsPlugin } from "@emdash-cms/plugin-forms";

emdash({ plugins: [formsPlugin()] });
```

`formsPlugin()` の `defaultSpamProtection` は、型にはあるが実装で使われていない。スパム対策はフォームごとに選ぶ。

### フォームの設定

| 項目 | 内容 |
|---|---|
| `spamProtection` | `honeypot`（既定。隠しフィールド） / `turnstile` / `none` |
| `notifyEmails` | 送信のたびに知らせる宛先。返信先は、送信者のアドレスになる |
| `digestEnabled` / `digestHour` | 1 日 1 回のまとめに替える。`digestHour` は **UTC**（日本時間の 9 時なら `0`）。既定は 9 |
| `autoresponder` | 送信者への自動返信（件名と本文）。フォームにメールの項目が要る |
| `confirmationMessage` / `redirectUrl` | 送信後の文面か、移動先 |
| `webhookUrl` | 送信のたびに POST する URL |
| `retentionDays` | 送信データを残す日数。`0` は無期限 |

- まとめのメールと、期限切れのデータの削除は cron で動く。Cloudflare では Cron Trigger と `scheduled` ハンドラが要る（`cloudflare-deploy.md`）
- 送信データは管理画面の **Submissions** で見る。CSV と JSON の書き出しも同じ画面。個人情報が入るので、書き出したファイルをリポジトリに置かない

### Turnstile

1. Cloudflare ダッシュボードの **Turnstile** でウィジェットを作り、サイトのドメインを登録する
2. Forms プラグインの設定画面に、Site Key と Secret Key をユーザーが入力する。Secret Key の保存には `EMDASH_ENCRYPTION_KEY` が要る
3. フォームの `spamProtection` を `turnstile` にする。ウィジェットは自動で表示される

Secret Key が無いまま `turnstile` にすると、送信は `Turnstile is not configured`（500）で失敗する。

### ページに置く

- 本文の中: エディターで **Form** ブロックを入れ、フォームを選ぶ
- 本文の外: `import { Form } from "@emdash-cms/plugin-forms/ui"` を使い、`<Form id="contact-form" />`（ID か slug）を置く
- 見た目: `@emdash-cms/plugin-forms/styles` を自分で import する。自動では入らない

## 問い合わせフォームを作る手順

1. 配信役を決める。自動返信を使うなら、任意の相手に送れる構成（Workers Paid か SMTP）にする
2. 配信役を用意する。`cloudflareEmail()` は上の手順 1〜2（`cloudflare.config.ts` では `EMAIL: bindings.sendEmail()`）、SMTP は上の設定
3. `astro.config.mjs` に `formsPlugin()` を登録する。`cloudflareEmail()` を使うなら、同じ `plugins` に並べる
4. `pnpm build` を通し、`/deploy-astro-cloudflare` でデプロイする
5. **Settings → Email** で配信役を確かめ、**Send Test Email** で届くことを見る
6. 管理画面の **Forms** でフォームを作り、`notifyEmails`・自動返信・スパム対策を設定する
7. フォームをページに置く
8. 公開したページから 1 件送り、**Submissions** に入ったこと、通知と自動返信が届いたことを確かめる

## 届かないとき

| 症状 | 原因と対処 |
|---|---|
| フォームは送信できるが、通知も自動返信も来ない。エラーもログも無い | 配信役が無い。`ctx.email` が無いと、即時の通知と自動返信は**無言で飛ばされる**。**Settings → Email** を見る |
| ログに `Digest: email not configured` | 同じ原因。まとめのメールだけは警告が出る |
| ログに `Failed to send notification email` | 配信役はあるが、送信で失敗した。テスト送信のエラーを見る |
| `send_email binding "EMAIL" not found` | バインディングが無いか、名前が `binding` と違う |
| 自分には届くが、ほかの相手に届かない | Workers Free では、検証済みの宛先にしか送れない |
| `Invalid sender address for SMTP delivery` | `EMAIL_SMTP_USER` がメールアドレスでない。送信元の変数を足す |
| 開発では動いたのに、本番で動かない | 開発のターミナル出力が、配信役の無いことを隠していた |
| 迷惑メールに入る | 送信ドメインの SPF・DKIM・DMARC を設定する |

## 参照

- 公式ガイド: `docs/src/content/docs/guides/email.mdx`、`docs/src/content/docs/deployment/cloudflare.mdx`（Email の節）
- Forms の実装: `packages/plugins/forms/src/`（`types.ts`・`handlers/submit.ts`・`handlers/cron.ts`）
- capability とフック: `plugin-development.md`
