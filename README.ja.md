# emacsformacosx-notifier

[English](README.md)

[emacsformacosx.com](https://emacsformacosx.com/) から入れた Emacs は、新しいバージョンが出ても知らせてくれません。このパッケージは、それを知らせます。

知らせるだけで、ダウンロードや更新はしません。

> emacsformacosx.com とは無関係の、**非公式**のツールです。

```
Emacs 31.2 is available (you have 31.1).
[Open download page]  [Ignore this version]  [Close]
```

ボタンは左から「ダウンロードページを開く」「このバージョンは無視」「閉じる」です。

## 入れ方

Emacs 28.1 以降が必要です。今のところ、動作を確認したのは Emacs 31.1 だけです。

### Emacs 30 以降

```elisp
(use-package emacsformacosx-notifier
  :vc (:url "https://github.com/nagashima/emacsformacosx-notifier")
  :if (eq system-type 'darwin)
  :config
  (emacsformacosx-notifier-mode 1))
```

### Emacs 28、29

このリポジトリを clone して、次のように書きます。

```elisp
(add-to-list 'load-path "/path/to/emacsformacosx-notifier")
(require 'emacsformacosx-notifier)
(emacsformacosx-notifier-mode 1)
```

## 使い方

- `emacsformacosx-notifier-mode`：自動で確認します（初期設定は週1回）。失敗したときは何も表示せず、1日後にやり直します。
- `M-x emacsformacosx-notifier-check`：今すぐ確認します。無視したバージョンも含めて、必ず結果を出します。

## 設定

| 変数 | 初期値 | 説明 |
|---|---|---|
| `emacsformacosx-notifier-interval-days` | `7` | 自動確認の間隔（日） |
| `emacsformacosx-notifier-state-file` | Emacs の設定フォルダの `emacsformacosx-notifier.eld` | 前回の確認日時と、無視したバージョンの記録 |

## できないこと

- 同じバージョンの作り直し（`31.1-1` から `31.1-2` など）は知らせません。Emacs 自身には `31.1` としか分からないためです。
- プレテスト版とナイトリー版は知らせません。

## 通信先

取得するのは、リリース情報のフィード `https://emacsformacosx.com/atom/release` だけです。

## ライセンス

[MIT](LICENSE)
