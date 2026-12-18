#!/usr/bin/env bash
# Runs skills-sync against throwaway repositories in a temporary HOME. No network.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home" GIT_CONFIG_GLOBAL="$TMP/gitconfig" GIT_CONFIG_NOSYSTEM=1 SHELL=/bin/bash
unset SKILLS_DIR REPOS_DIR BIN_DIR MANIFEST XDG_CONFIG_HOME
mkdir -p "$HOME"
git config --global user.name test; git config --global user.email test@example.org
git config --global init.defaultBranch main
fails=0
has() { if grep -qF -- "$2" <<<"$3"; then echo "ok   $1"; else echo "FAIL $1: no '$2' in:"; echo "$3"; fails=1; fi; }
yes_() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=1; fi; }
new_repo() { git init -q --bare "$TMP/$1.git"; git clone -q "$TMP/$1.git" "$TMP/$1" 2>/dev/null; }
push() { git -C "$TMP/$1" add -A && git -C "$TMP/$1" commit -qm "$2" && git -C "$TMP/$1" push -q origin HEAD 2>/dev/null; }

new_repo tool; mkdir "$TMP/tool/bin"; cp "$ROOT/bin/skills-sync" "$TMP/tool/bin/"; cp "$ROOT/skills.example.tsv" "$TMP/tool/"; push tool one
git clone -q "$TMP/tool.git" "$HOME/tool"; S="$HOME/tool/bin/skills-sync"
new_repo demo; mkdir -p "$TMP/demo/skills/demo"; echo v1 > "$TMP/demo/skills/demo/SKILL.md"; push demo one
MANIFEST_FILE="$HOME/.config/skills-sync/skills.tsv"

has "no manifest: says how to create it" "skills-sync setup" "$("$S" status 2>&1)"
out=$("$S" setup 2>&1)
has "setup creates the manifest" "created $MANIFEST_FILE" "$out"
yes_ "setup links the command" '[ "$(readlink -f "$HOME/.local/bin/skills-sync")" = "$(readlink -f "$S")" ]'
has "the example lists nothing until it is edited" "no skills listed" "$("$S" install 2>&1)"

row="demo	$TMP/demo.git	demo	skills/demo"
printf '%s\n' "$row" > "$MANIFEST_FILE"
"$S" setup >/dev/null 2>&1
has "setup keeps an existing manifest" "$row" "$(cat "$MANIFEST_FILE")"
has "install clones and links" "demo: linked" "$("$S" install 2>&1)"
yes_ "the link reaches the skill" '[ "$(cat "$HOME/.claude/skills/demo/SKILL.md")" = v1 ]'
out=$("$S" status 2>&1)
has "status: up to date" "up to date" "$(grep '^demo' <<<"$out")"
has "status: manifest outside git" "manifest: not in a git repository" "$out"

echo v2 > "$TMP/demo/skills/demo/SKILL.md"; push demo two
"$S" update >/dev/null 2>&1
yes_ "update pulls the skill" '[ "$(cat "$HOME/.claude/skills/demo/SKILL.md")" = v2 ]'

new_repo manifest; printf '%s\n' "$row" > "$TMP/manifest/skills.tsv"; push manifest one
git clone -q "$TMP/manifest.git" "$HOME/my-manifest"; ln -sfn "$HOME/my-manifest/skills.tsv" "$MANIFEST_FILE"
printf 'other\t%s\tdemo\tskills/demo\n' "$TMP/demo.git" >> "$TMP/manifest/skills.tsv"; push manifest "Add other"
out=$("$S" update 2>&1)
has "update pulls a linked manifest" "Add other" "$out"
has "update names the skill not installed here" "not installed here: other" "$out"

sed -i 's/^cmd_update() {$/&\n\techo NEW-VERSION/' "$TMP/tool/bin/skills-sync"; push tool two
out=$("$S" update 2>&1)
has "update runs its own new version" "NEW-VERSION" "$out"
yes_ "and runs it once" '[ "$(grep -c NEW-VERSION <<<"$out")" = 1 ]'

rm "$HOME/.claude/skills/demo"; mkdir "$HOME/.claude/skills/demo"; echo mine > "$HOME/.claude/skills/demo/SKILL.md"
has "a real directory is not replaced" "real directory is in the way" "$("$S" install 2>&1)"
"$S" install --adopt >/dev/null 2>&1
yes_ "--adopt keeps the old copy" '[ "$(cat "$HOME"/.claude/skills/.adopted-*/demo/SKILL.md)" = mine ] && [ -L "$HOME/.claude/skills/demo" ]'
has "help prints the whole header" "Nothing is ever deleted" "$("$S" help)"

[ $fails = 0 ] && echo "all passed"
exit $fails
