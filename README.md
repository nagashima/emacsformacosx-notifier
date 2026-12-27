# emacsformacosx-notifier

[日本語](README.ja.md)

Emacs installed from [emacsformacosx.com](https://emacsformacosx.com/) does not
tell you when a new version is out. This package does.

It only notifies. It never downloads or installs anything.

> This is an **unofficial** tool, not affiliated with emacsformacosx.com.

```
Emacs 31.2 is available (you have 31.1).
[Open download page]  [Ignore this version]  [Close]
```

## Installation

Requires Emacs 28.1 or later. So far it has only been tested on Emacs 31.1.

### Emacs 30 or later

```elisp
(use-package emacsformacosx-notifier
  :vc (:url "https://github.com/nagashima/emacsformacosx-notifier")
  :if (eq system-type 'darwin)
  :config
  (emacsformacosx-notifier-mode 1))
```

### Emacs 28 and 29

Clone this repository, then:

```elisp
(add-to-list 'load-path "/path/to/emacsformacosx-notifier")
(require 'emacsformacosx-notifier)
(emacsformacosx-notifier-mode 1)
```

## Usage

- `emacsformacosx-notifier-mode` checks automatically, once a week by default.
  If a check fails, it quietly tries again a day later.
- `M-x emacsformacosx-notifier-check` checks right now and always reports the
  result, even for an ignored version.

## Options

| Variable | Default | Description |
|---|---|---|
| `emacsformacosx-notifier-interval-days` | `7` | Days between automatic checks |
| `emacsformacosx-notifier-state-file` | `emacsformacosx-notifier.eld` in your Emacs directory | Records the last check and the ignored version |

## Limitations

- Rebuilds of the same version (such as `31.1-1` to `31.1-2`) are not reported,
  because Emacs only knows itself as `31.1`.
- Pretests and nightly builds are not reported.

## Network access

The only thing fetched is the release feed,
`https://emacsformacosx.com/atom/release`.

## License

[MIT](LICENSE)
