# gRiverOS/homebrew-tap

Homebrew tap for my macOS apps.

## Usage

```bash
brew install --cask gRiverOS/tap/notch-prompter
```

Since Homebrew 6, non-official taps are untrusted by default. Installing with the fully qualified name above trusts that single cask and works in one step.

To use the short name instead, trust the whole tap first:

```bash
brew trust gRiverOS/tap
brew tap gRiverOS/tap
brew install --cask notch-prompter
```

## Casks

| Cask | Description |
|---|---|
| [notch-prompter](https://github.com/gRiverOS/notch-prompter) | Teleprompter that hangs from the MacBook notch |

## Checks

Every push and pull request runs `scripts/check-casks.sh` on a macOS runner. For each cask it runs `brew style`, `brew audit --strict`, and one project rule: no `delete:` key inside an `uninstall` stanza.

That last rule exists because a `delete:` was added once to clean up an app bundle after a rename, and it broke every later upgrade. Homebrew performs the delete through `sudo`, which fails without an interactive terminal, and the Caskroom freezes the uninstall artifacts of the installed version, so removing the stanza afterwards was not enough. Homebrew already removes the previously installed app on its own.

Run the checks locally with:

```bash
scripts/check-casks.sh
```

## License

The casks in this tap are MIT licensed. Each application keeps its own license.
