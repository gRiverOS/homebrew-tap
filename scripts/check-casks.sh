#!/usr/bin/env bash
#
# Validate every cask in Casks/. Takes no arguments; exits 0 when all checks
# pass and non-zero when any fails.
#
# Per cask:
#   1. brew style
#   2. brew audit --strict
#   3. no `delete:` key inside any `uninstall` artifact (project rule)
#
# `brew info --json=v2` and `brew audit` refuse plain file paths ("Homebrew
# requires casks to be in a tap"), so the repo is exposed to Homebrew as a tap
# for the duration of the run and cleaned up afterwards.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TAP_USER="griveros"
TAP_REPO="homebrew-tap"

BREW_REPO="$(brew --repository)"
TAPS_DIR="$BREW_REPO/Library/Taps"

# --- Make the repo visible to Homebrew as a tap -----------------------------
TAP_LINK=""          # symlink we created (removed on exit)
CREATED_USER_DIR=""  # user directory we created (removed on exit if empty)
TRUST_DIR=""         # throwaway Homebrew config dir holding trust.json

# Each step is guarded with `if` rather than `&&`: under `set -e` a failing
# `[[ ]]` test at the head of an `&&` list aborts the function, which would skip
# every later step and leak the temp dir.
cleanup() {
  if [[ -n "$TAP_LINK" && -L "$TAP_LINK" ]]; then rm -f "$TAP_LINK"; fi
  if [[ -n "$CREATED_USER_DIR" ]]; then rmdir "$CREATED_USER_DIR" 2>/dev/null || true; fi
  if [[ -n "$TRUST_DIR" ]]; then rm -rf "$TRUST_DIR"; fi
  return 0
}
trap cleanup EXIT

installed="$TAPS_DIR/$TAP_USER/$TAP_REPO"
if [[ -d "$installed" && "$(cd "$installed" && pwd -P)" == "$REPO_ROOT" ]]; then
  # The repo already is the installed tap.
  TAP_NAME="$TAP_USER/tap"
else
  # If a *different* checkout already occupies the griveros slot (e.g. a dev
  # machine with the real tap installed), do not touch it: use a throwaway
  # tap user instead. In CI the slot is free and the normal name is used.
  user="$TAP_USER"
  if [[ -e "$TAPS_DIR/$user/$TAP_REPO" || -L "$TAPS_DIR/$user/$TAP_REPO" ]]; then
    user="${TAP_USER}-check"
  fi
  if [[ ! -d "$TAPS_DIR/$user" ]]; then
    mkdir -p "$TAPS_DIR/$user"
    CREATED_USER_DIR="$TAPS_DIR/$user"
  fi
  TAP_LINK="$TAPS_DIR/$user/$TAP_REPO"
  ln -s "$REPO_ROOT" "$TAP_LINK"
  TAP_NAME="$user/tap"
fi

# Recent Homebrew refuses to load casks from untrusted taps. Record the trust
# in a throwaway config dir so the user's real ~/.homebrew/trust.json is never
# modified.
TRUST_DIR="$(mktemp -d)"
export XDG_CONFIG_HOME="$TRUST_DIR"
# Homebrew before 6 has no `brew trust` and no trust requirement, so a failure
# here is not fatal: the checks below fail on their own if the tap is unusable.
brew trust --tap "$TAP_NAME" >/dev/null 2>&1 || true

# --- Checks ------------------------------------------------------------------
shopt -s nullglob
casks=("$REPO_ROOT"/Casks/*.rb)
if [[ ${#casks[@]} -eq 0 ]]; then
  echo "ERROR: no casks found in $REPO_ROOT/Casks" >&2
  exit 1
fi

# Reads `brew info --json=v2 --cask` output on stdin; exits 1 and prints the
# offending uninstall entries if any contains a `delete` key.
check_no_delete='
import json, sys
data = json.load(sys.stdin)
bad = []
for cask in data.get("casks", []):
    for artifact in cask.get("artifacts", []):
        if not isinstance(artifact, dict) or "uninstall" not in artifact:
            continue
        for entry in artifact["uninstall"]:
            if isinstance(entry, dict) and "delete" in entry:
                bad.append(entry["delete"])
if bad:
    print(json.dumps(bad))
    sys.exit(1)
'

failures=()   # entries like "notch-prompter: brew style"
results=()

fail() { # fail <token> <rule>
  failures+=("$1: $2")
}

for file in "${casks[@]}"; do
  token="$(basename "$file" .rb)"
  full="$TAP_NAME/$token"
  cask_ok=1
  echo "==> $token"

  echo "--> [1/3] brew style"
  if ! brew style "$file"; then
    fail "$token" "brew style"; cask_ok=0
  fi

  echo "--> [2/3] brew audit --strict"
  if ! brew audit --strict --cask "$full"; then
    fail "$token" "brew audit --strict"; cask_ok=0
  fi

  echo "--> [3/3] no delete: in uninstall"
  if json="$(brew info --json=v2 --cask "$full")"; then
    if offending="$(python3 -c "$check_no_delete" <<<"$json")"; then
      :
    else
      cask_ok=0
      fail "$token" "no delete: in uninstall"
      cat >&2 <<MSG
ERROR: $token: an \`uninstall\` stanza contains a \`delete:\` key: $offending

  Do not use \`delete:\` inside \`uninstall\`. It was added once to remove an old
  app bundle after a rename and it broke every later upgrade:
    - Homebrew runs the delete through \`sudo\`, which fails without an
      interactive terminal (upgrades from scripts, CI, or \`brew upgrade\` in the
      background).
    - The Caskroom's INSTALL_RECEIPT.json freezes the uninstall artifacts of the
      *installed* version, so just removing the stanza from the cask is not
      enough: the receipt had to be edited by hand on every machine.
  Homebrew already removes the previously installed app from its own records,
  so \`delete:\` is never needed. Remove it (keep \`quit:\` etc.).
MSG
    fi
  else
    cask_ok=0
    fail "$token" "no delete: in uninstall (brew info --json=v2 failed)"
  fi

  if [[ $cask_ok -eq 1 ]]; then
    results+=("PASS  $token")
  else
    results+=("FAIL  $token")
  fi
done

echo
echo "==> Summary"
printf '  %s\n' "${results[@]}"

if [[ ${#failures[@]} -gt 0 ]]; then
  echo >&2
  echo "FAILED checks:" >&2
  printf '  - %s\n' "${failures[@]}" >&2
  exit 1
fi
echo "All casks passed."
