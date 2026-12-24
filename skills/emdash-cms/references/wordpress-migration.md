# WordPress から EmDash への移行

基準: emdash 1.8.0 / emdash-exporter 1.2.0（2026-12-24 確認）。正本は公式の [Migrate from WordPress](https://docs.emdashcms.com/migration/from-wordpress/) と [Content import](https://docs.emdashcms.com/migration/content-import/)。

**移るデータは経路で違う。** ACF・SEO・コメントが要る案件で WXR を選ぶと、後から気づくことになる。

| データ | WXR ファイル | `emdash-exporter` 1.2.0 以上 |
|---|---|---|
| 投稿・固定ページ・カスタム投稿タイプ、カテゴリ・タグ、著者、メニュー、再利用ブロック | 移る | 移る |
| メディア | 移る（元のサイトからダウンロード） | 同左 |
| カスタムタクソノミー | EmDash 側に定義があるものだけ | 定義も作れる |
| ACF などのカスタムフィールド | **移らない**（解析画面に候補が出るだけ） | 移行先に対応するフィールドがあれば移る |
| Yoast / Rank Math のタイトルと説明 | **移らない** | 移る（取り込み時に選ぶ） |
| コメント | **移らない** | 移る |
| サイト名・ロゴ・favicon | **移らない** | 移る（取り込み時に選ぶ） |

exporter が 1.2.0 より古いと、コメント・メニュー・ロゴ・favicon が**無言で欠ける**。WordPress の **プラグイン** 画面で版を見てから始める。

## 移行可否の事前判定

インポートに着手する前に、対象 WordPress サイトが「そのまま移行できる」のか「再構築が必要」なのかを判定する。ここを飛ばして全サイトをインポーターに通すと、ページビルダー製コンテンツが崩れたまま移行完了扱いになる。次の順で判定する。

1. **エディタ種別の判定** ─ 投稿本文が何で作られているかを Gutenberg / Classic Editor / ページビルダー（Elementor・Divi・WPBakery 等）のいずれかに分類する。**ページビルダー製だった場合はインポーターに通す前に停止し、「移行ではなく再構築」としてユーザーに報告する**。ページビルダーはレイアウトを独自ショートコード・独自メタに格納するため、Portable Text に変換されず（大半が `htmlBlock` 落ち、あるいは欠落）、実質的にコンテンツを作り直すことになる。

2. **プラグインの棚卸しと 4 分類** ─ 有効なプラグインを次の 4 群に振り分け、移行への影響を見積もる。

   | 分類 | 例 | 移行での扱い |
   |---|---|---|
   | ACF / SEO 系 | Advanced Custom Fields・Yoast・Rank Math | `emdash-exporter` 1.2.0 以上を使えば移る。WXR では移らない。ACF の繰り返し・関連などは JSON で入り、関連の値は WordPress の ID のままなので、テンプレート側の作業が残る。SEO は `seo_title` / `seo_description` フィールドに入る |
   | フォーム・アナリティクス系 | Contact Form 7・WPForms・GA 系 | 設定は書き直しだが移植容易。フォームは `@emdash-cms/plugin-forms` で置換する |
   | カスタムブロック提供系 | 独自 Gutenberg ブロックを足すプラグイン | ブロックは `htmlBlock` に落ちる。表示を保つには Portable Text コンポーネント化が要る |
   | WooCommerce・マルチサイト・コアパッチ系 | WooCommerce・マルチサイト構成・コア内部にパッチを当てるもの | 移植不向き。含まれる場合は当該領域を移行対象外と判定する |

3. **判定結果の報告** ─ インポートに進む前に、(a) 移行可否、(b) 再構築相当になる箇所（ページビルダー製ページ等）、(c) `htmlBlock` 化が見込まれるブロック種を列挙してユーザーに報告する。ここで合意を取ってからインポート工程に入る。

人間向けの受注前チェックリスト（見積もり観点での整理）は `docs/emdash-cms.md` の「WordPress 移行の適用範囲」を参照。

## 取り込み元の選び方

取り込みは、管理画面の **Import**（`/_emdash/admin/import/wordpress`）で行う。

| 取り込み元 | 使う場面 | 取り込み |
|---|---|---|
| exporter（移行キーか、サイトの URL） | WordPress にプラグインを入れられる。**既定はこちら** | できる |
| WXR（`.xml`） | プラグインを入れられない。ACF・SEO・コメントが要らない | できる |
| URL だけ（素の REST） | 公開中の件数を見たいだけ | できない（件数の確認だけ） |

- WXR は 256 MiB まで（変えられない）。Workers では、約 30MB を超えたら exporter を使う
- WordPress.com のサイトも、WXR か exporter を使う
- EmDash はサーバーから WordPress につなぐので、`localhost`・プライベート IP・`.local` のサイトには届かない。手元の WordPress は、公式ガイドのトンネルの手順を使う
- `emdash import wordpress <file>` は、ファイルを JSON に変換するだけで、サイトには取り込まない。`--resume` もこの変換の再開で、管理画面の取り込みの再開ではない

## 手順

1. **控えを取る**: WordPress の DB と `wp-content/uploads` のバックアップ、旧 URL の一覧、パーマリンクの形、メニュー、既存のリダイレクト、投稿タイプごと・ステータスごとの件数
2. **取り込み元を用意する**
   - exporter: [wp-emdash](https://github.com/emdash-cms/wp-emdash) の `plugins/emdash-exporter` を WordPress に入れて有効にし、**ツール → EmDash Migration** で移行キーを作る
   - WXR: **ツール → エクスポート → すべてのコンテンツ**
3. **つなぐ**: 管理画面の **Import** で、移行キーを貼るか、WXR を選ぶ。**移行キーとアプリケーションパスワードは、ユーザーが管理画面に入力する**（エージェントは値を聞かない）。URL でつなぐときは、WordPress のアプリケーションパスワードの画面で承認する
4. **見直す**: 投稿タイプごとの行き先、著者の対応、メニュー・サイト情報・SEO を取り込むかを決める。`Incompatible` は、同じ名前で型の違うフィールドがある印。行き先を変えるか、**Content Types** で直す
5. **取り込む**: 足りないコレクションとフィールドが作られ、記事が入る。既存のフィールドの型は変わらない
6. **メディアを写す**: 元のサイトからダウンロードし、本文の URL を書き換える。終わるまで、元のサイトを公開したままにする。1 件の上限は `maxUploadSize`（既定 50 MB）
7. **確かめる**: 下の「取り込んだ後の確認」

稼働中の EmDash のサイトに取り込むと、スキーマと記事が増える。バックアップを取り、対象のサイトを示して承認を得てから行う。

### やり直すとき

既存の記事は、**コレクション・slug・言語**で見分けて飛ばす。WordPress の ID では見ない。slug を変えてから再実行すると、同じ記事が二重に入る。メディアは中身のハッシュで見分けるので、再実行しても増えない。

## ステータスの対応

| WordPress | EmDash |
|---|---|
| `publish` | `published` |
| `draft`・`pending`・`private`・`trash`・そのほか | `draft` |
| `future`（取り込みの時点より後の日付） | `scheduled` |
| `future`（過去の日付、日付なし） | `draft` |
| パスワード保護の記事（WXR） | `draft`。完了画面に一覧が出る |
| パスワード保護の記事（exporter） | **保護が外れ、上の対応のまま入る。公開記事は公開のまま届く** |

- exporter はパスワード保護の情報を送らない。保護された記事を WordPress 側で先に洗い出し、取り込んだらすぐ下書きに戻す。公開前のサイトで取り込む
- `private` だった記事も `draft` に混ざる。まとめて公開しない
- 下書きにも元の日付が入る。古い下書きを公開すると、公開日が古い日付になる
- 公式の Content import の表は `future` を `draft` と書いているが、実装と Migrate from WordPress の記述は上のとおり（1.8.0）

## 変換の仕様

### Gutenberg から Portable Text へ

| Gutenberg | 結果 |
|---|---|
| 段落・見出し・リスト・引用 | そのまま対応する形（リンクや太字も残る） |
| 画像・ギャラリー・カバー・ファイル・ボタン・表・プルクオート | 対応するブロック |
| コード・整形済み・詩 | `code` |
| 埋め込み・動画・音声 | `embed` |
| カラム・メディアとテキスト | `columns` |
| グループ | 中身だけを展開 |
| 区切り・余白・続きを読む・改ページ | `break` |
| カスタム HTML・ショートコード・未知のブロック | `htmlBlock`（元の HTML とブロック名を保存） |

Classic Editor の HTML も、同じ変換を通る（表も移る）。

**目視で確かめるもの**:

- サーバー側で描くブロック（最新の投稿、プラグインのブロックなど）: 保存された HTML が無いので、**サイトに何も出ない**。編集画面で `htmlBlock` の HTML タブを開くと、元が何だったか分かる
- ショートコード: 動かない。Portable Text の独自ブロックとして作り直す
- 埋め込み: 種類によっては、描画用のコンポーネントが要る

### フィールド・著者・タクソノミー

- **ACF（exporter）**: テキスト・数値・真偽は対応する型、選択・チェックボックス・繰り返し・グループ・関連などは JSON になる。関連の値は WordPress の ID、画像・ファイル・ギャラリーは WordPress 側のメディアを指したまま。テンプレートで使う前に直す
- **著者**: EmDash のユーザーに対応させる。対応が無ければ、ゲストの署名（byline）になる
- **再利用ブロック**: Sections に入る
- **カスタムタクソノミー（WXR）**: EmDash に定義が無いと、報告されて割り当てが飛ばされる。先に定義を作る

## URL のリダイレクト

**管理画面の取り込みは、リダイレクトを作らない。** 手順 1 で控えた旧 URL の一覧から、変わるものを自分で登録する。

- 登録先は、管理画面の **Redirects**（301 / 302 / 307 / 308 / 410 / 451）。`/old/[slug]` と `/old-blog/[...path]` の形でまとめて書ける。件数が多ければ、Cloudflare のリダイレクトルールや `astro.config.mjs` の `redirects` でもよい
- `/?p=123` の形は、EmDash の Redirects では受けられない（クエリ文字列を見ずに照合するため）。要るなら Cloudflare 側で処理する
- `/feed/`・カテゴリ・タグ・著者・日付のアーカイブ、`/wp-content/uploads/` の直リンクも、忘れずに一覧へ入れる

## 取り込んだ後の確認

- 件数が、投稿タイプごと・ステータスごとに元と合うか
- パスワード保護・非公開だった記事が、公開されていないか（ログアウトした状態で開く）
- Gutenberg・Classic・ショートコードを含む記事を、代表で開いて見たか。`htmlBlock` の箇所を見たか
- アイキャッチと本文の画像が、EmDash の URL から出ているか
- 著者・カテゴリ・タグ・メニュー・翻訳が合うか。exporter なら、コメント・サイト情報・SEO も見る
- 旧 URL を巡回し、変わったものがすべて転送されるか
- 型を作り直したか（`astro dev` で `emdash-env.d.ts` が更新される。リモートなら `emdash types --url <サイト>`）

元の WordPress とバックアップは、新しいサイトが安定して動くまで消さない。取り込みが終わったら、移行キーはユーザーが WordPress 側で取り消す。

## トラブルシューティング

| 症状 | 対処 |
|---|---|
| `Couldn't detect WordPress` | 公開のアドレスで届くかを見る。手元のサイトはトンネルが要る |
| ボット対策で止められたと出る | Cloudflare の WAF で `/wp-json/emdash/v1/` と `/wp-content/uploads/` を飛ばす規則を、移行の間だけ足す。Free の Bot Fight Mode は規則で飛ばせないので、その間だけ切る。変更はユーザーの承認を得てから |
| XML が読めない | 書き出しが途中で切れている。WordPress からやり直す。文字コードの変わる編集をしない |
| `PAYLOAD_TOO_LARGE`（413） | WXR が 256 MiB を超えた。exporter を使う |
| 投稿タイプが `Incompatible` | 同じ名前で型の違うフィールドがある。行き先を変えるか、**Content Types** で直す |
| メディアの一部が失敗する | 結果の一覧に URL が出る。ログインが要る画像、消えた画像、`File exceeds the upload size limit`（`maxUploadSize` を上げる）を直し、メディアの手順だけをやり直す |
| 一部の記事が入っていない | 失敗した記事は、下書きにも残らない。結果画面のエラーの一覧で題名と理由を見て、直してから再実行する。予約に失敗したものだけは、下書きで入る |

## コードとプラグインの移植

テーマは Astro で作り直す。プラグインの PHP は動かないので、振る舞いを移す。

| WordPress | EmDash |
|---|---|
| `register_post_type()` / `register_taxonomy()` / `register_meta()` | 管理画面のコレクション・タクソノミー・フィールド |
| `WP_Query` / `get_post()` | `getEmDashCollection()` / `getEmDashEntry()` |
| `the_content` | `<PortableText />`（`emdash/ui`） |
| `add_shortcode()` / `register_block_type()` | Portable Text の独自ブロック |
| `add_action()` / `add_filter()` | プラグインの型つきフック（`content:beforeSave` など） |
| `wp_options` | 利用者が変える値は `ctx.settings`、内部の値は `ctx.kv` |
| `$wpdb` の独自テーブル | `ctx.storage` に宣言したコレクション（DB を直接は触れない） |

- 移植に向く: WordPress のコアに頼らない処理（入力の検査、外部 API、独自の記録、設定、管理用の道具）
- 移植しない: Astro か EmDash が置き換えるもの（ページキャッシュ、リライト、テンプレートの選択、コアの書き換え）。投稿タイプを定義するだけのプラグインは、コレクションを作れば足りる

形式の選び方は `plugin-development.md`。詳細は公式の [Porting plugins](https://docs.emdashcms.com/migration/porting-plugins/) と [Porting themes](https://docs.emdashcms.com/themes/porting-wp-themes/)、公式スキルの `wordpress-plugin-to-emdash`・`wordpress-theme-to-emdash`。
