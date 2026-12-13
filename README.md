# emacs-config

My Emacs configuration: a complete `~/.emacs.d`, kept in its own repo.
Clone it as `~/.emacs.d` (or symlink the tracked entries into place)
and start Emacs.

## Layout

- `init.el`, `early-init.el`: entry points. Startup, package setup,
  and loading the modules under `lisp/`.
- `custom-vars.el`: the `custom-file`, kept under version control.
- `user-options.el`: personal knobs, loaded last so they win.
- `lisp/`: the modules, mostly one file per feature area (`*-setup.el`
  for built-ins, plus feature modules), with themes under
  `lisp/themes/` and the org-mode modules under `lisp/org/`.
  Machine-local modules (`lisp/s2-storage.el`, the cloud presentation
  exporter) are not tracked here: init.el loads them when a machine
  deploys the real files.
- `lisp/**/*-test.el`: batch test suites beside the code they cover.
- `eshell/alias`: the one eshell file tracked on purpose; the rest of
  eshell's state is gitignored.
- `scripts/`: `check-emacs-tests` (the test gate) and
  `scripts/bin/run-checks` (the push gate, which delegates to the
  estate's central checks; full mode runs the test suites too), plus a
  macOS helper that re-signs Emacs.app with the microphone
  entitlement.

## Tests

```sh
scripts/bin/run-checks        # full check: gate, then every batch suite
scripts/check-emacs-tests     # just the test suites
```

`check-emacs-tests` runs every `*-test.el` under `lisp/` in batch
Emacs and fails if any suite fails. New test files are picked up
automatically. It deliberately unsets `$NOTES_DIR` so the tests never
touch the real notes vault.

Pushes are gated by `scripts/bin/run-checks` through the global
pre-push hook: the estate's central checks (secret scan, forbidden
private strings, people/notes leak checks, commit rules) run over
exactly the commits a push would add. Agents working in this checkout
follow the deployed AGENTS.md at the repo root.

## Host requirements

The config stores no secret values. What it needs from the host:

| Variable / file | Supplied by | Used by | Default if unset |
|---|---|---|---|
| `$NOTES_DIR` | The host's session environment | `lisp/org/org-setup.el` (`me/notes-dir`), `lisp/keybinds.el`, `lisp/terminal.el` | `~/notes` (the code expands `(or (getenv "NOTES_DIR") "~/notes")`) |
| `$API_SERVER_KEY` | The host's secret provisioning | `lisp/api-key.el` (`me/api-server-key`) | No default: the function signals an error if neither key source exists |
| `~/.local/.secrets/api_server_key` (a file, not a variable) | The host's secret provisioning, mode 0600 | Same reader, `lisp/api-key.el` | Absent where the variable is the source |

The API key is read fresh at call time from the file when it exists
(the file is preferred), or from `$API_SERVER_KEY`. Never commit a key
value to this repo. Anyone running this config must supply `$NOTES_DIR`
(or accept the `~/notes` default) and one of the two key sources
themselves.
