# ブランチ戦略

どの型を使うかは、リポジトリの今の構成で決める。新しい型を持ち込まない。

| リポジトリの状態 | 型 |
|---|---|
| `main` に直接コミットしていて、PR を使っていない | `main` に直接コミットする。ブランチは頼まれたときだけ作る |
| PR を使っている、または `main` への直接 push が禁じられている | `main` から作業ブランチを切り、PR で戻す |
| `develop` がある | 下の「develop があるリポジトリ」 |

既定のブランチの名前は `git symbolic-ref --short refs/remotes/origin/HEAD` で確かめる（`main` とは限らない）。

## 命名

`<type>/<issue 番号>-<短い説明>`。説明は kebab-case。Issue が無ければ番号を省く。

| type | 用途 | 例 |
|---|---|---|
| feature | 新機能 | `feature/123-user-authentication` |
| fix | バグ修正 | `fix/session-timeout` |
| hotfix | 本番の緊急修正 | `hotfix/1011-critical-data-loss` |
| release | リリース準備 | `release/v2.0.0` |
| refactor | リファクタリング | `refactor/optimize-database-queries` |
| docs | ドキュメント | `docs/api-reference` |
| experiment | 実験 | `experiment/new-renderer` |

## main から切って PR で戻す

```bash
git fetch origin
git switch -c feature/123-new-feature origin/main
# 変更し、SKILL.md の「コミットの手順」でコミットする
git push -u origin feature/123-new-feature
gh pr create --base main
```

未コミットの変更があるときは、`git switch` で新しいブランチに持ち越される。ほかの人の変更が混ざっていないか、先に `git status --short` で見る。

## develop があるリポジトリ

| 作業 | 分岐元 | 戻し先 | マージ |
|---|---|---|---|
| feature / fix / refactor / docs | develop | develop | Squash merge |
| release | develop | main と develop | マージコミット |
| hotfix | main | main と develop | マージコミット |

- PR が必須のリポジトリでは、`main` と `develop` への反映も PR で行う
- 手元でマージするときは `git merge --no-ff <ブランチ>`。`--no-ff` が無いと早送りになり、マージコミットが残らない
- hotfix と release は、`main` に入れた後にタグを付け（`git tag -a v1.2.1 -m "v1.2.1"`）、`develop` にも戻す。戻し忘れると、次のリリースで修正が消える

## 作業ブランチを最新にする

- まだ push していないブランチ: `git fetch origin` の後に `git rebase origin/<分岐元>`
- push 済みのブランチ: rebase すると履歴の書き換えになり、強制 push が要る。`git merge origin/<分岐元>` を使う。rebase は本人が頼んだときだけ行う

## マージ済みのブランチを消す

1. `git branch --merged origin/<既定のブランチ>` で候補を出す
2. 候補の一覧を本人に見せ、消すものの確認を取る
3. 1 本ずつ `git branch -d <ブランチ>` で消す。`-d` が拒否したら、未マージのコミットがあるので `-D` にせず報告する（Squash merge したブランチも拒否される。PR がマージ済みかを確かめてから、本人に聞く）
