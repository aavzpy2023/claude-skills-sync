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

ln -sfn "$HOME/list.tsv" "$MANIFEST_FILE"
DEMO="$HOME/.local/share/skills-sync/repos/demo"; ours="$row"
mkdir -p "$DEMO/skills/demo/__pycache__"; echo x > "$DEMO/skills/demo/__pycache__/a.pyc"
printf '%s\n' "$ours" > "$HOME/list.tsv"
echo v3 > "$TMP/demo/skills/demo/SKILL.md"; push demo three
"$S" update >/dev/null 2>&1
yes_ "a Python cache does not stop the update" '[ "$(cat "$DEMO/skills/demo/SKILL.md")" = v3 ]'
echo mine > "$DEMO/skills/demo/notes.md"
has "other untracked files still do" "uncommitted changes" "$("$S" update 2>&1)"
rm "$DEMO/skills/demo/notes.md"

new_repo ext; echo e1 > "$TMP/ext/SKILL.md"; push ext one
ext="ext	$TMP/ext.git	external/ext	.	external"; EXT="$HOME/.claude/skills/ext/SKILL.md"
printf '%s\n' "$ours" "$ext" > "$HOME/list.tsv"
has "install says an external skill is unread" "ext: external, read it" "$("$S" install 2>&1)"
yes_ "an external skill at the root of its repository is linked" '[ "$(cat "$EXT")" = e1 ]'
has "accept with nothing new" "nothing new" "$("$S" accept ext 2>&1)"
echo e2 > "$TMP/ext/SKILL.md"; push ext "ext two"
out=$("$S" update 2>&1)
has "update announces an external change" "ext: external, not applied, new commits: 1" "$out"
has "and names the file" "SKILL.md" "$out"
has "status marks it external" "1 behind, 0 ahead | external" "$("$S" status 2>&1)"
yes_ "but does not apply it" '[ "$(cat "$EXT")" = e1 ]'
out=$(echo n | "$S" accept ext 2>&1)
has "accept shows the change" "+e2" "$out"
yes_ "accept: no leaves it as it was" '[ "$(cat "$EXT")" = e1 ]'
"$S" accept ext </dev/null >/dev/null 2>&1
yes_ "accept: no answer leaves it as it was" '[ "$(cat "$EXT")" = e1 ]'
echo y | "$S" accept ext >/dev/null 2>&1
yes_ "accept: yes applies it" '[ "$(cat "$EXT")" = e2 ]'
# Larger than a pipe buffer, so that a pager closed early kills git with SIGPIPE. `script` gives git the terminal it
# needs to start a pager at all.
seq 100000 > "$TMP/ext/big.txt"; push ext "ext big"
script -qec "echo y | GIT_PAGER=true '$S' accept ext" /dev/null >/dev/null 2>&1
yes_ "accept still asks when the pager is closed early" '[ -f "$HOME/.claude/skills/ext/big.txt" ]'
has "accept refuses a skill that is not external" "demo is not external" "$("$S" accept demo 2>&1)"
has "accept refuses an unknown skill" "nope is not in" "$("$S" accept nope 2>&1)"

printf 'ext2\t%s\texternal/ext\t.\n' "$TMP/ext.git" >> "$HOME/list.tsv"
echo e3 > "$TMP/ext/SKILL.md"; push ext "ext three"
"$S" update >/dev/null 2>&1
yes_ "a second row of the same repository does not skip the review" '[ "$(cat "$EXT")" = e2 ]'
has "accept names the other skill it updates" "updated too: ext2" "$(echo n | "$S" accept ext 2>&1)"
git -C "$TMP/ext" commit -q --amend -m rewritten; echo y | "$S" accept ext >/dev/null 2>&1
git -C "$TMP/ext" commit -q --amend -m again; git -C "$TMP/ext" push -qf origin HEAD 2>/dev/null
out=$("$S" update 2>&1)
has "rewritten history is reported" "history was rewritten" "$out"
has "and the rest is still updated" "demo: " "$out"

new_repo many; mkdir -p "$TMP/many/skills/one" "$TMP/many/skills/two"
echo a1 > "$TMP/many/skills/one/SKILL.md"; echo b1 > "$TMP/many/skills/two/SKILL.md"; push many one
one="one	$TMP/many.git	external/many	skills/one	external"
printf '%s\n' "$one" "$ours" > "$HOME/list.tsv"; "$S" install >/dev/null 2>&1
echo b2 > "$TMP/many/skills/two/SKILL.md"; push many "two changes"
out=$("$S" update 2>&1)
has "update says when the skill's folder did not change" "none changes its folder" "$out"
yes_ "and does not list the other files" '! grep -q SKILL.md <<<"$out"'
echo a2 > "$TMP/many/skills/one/SKILL.md"; push many "one changes"
out=$(echo n | "$S" accept one 2>&1)
has "accept shows the skill's folder" "+a2" "$out"
yes_ "and not the rest of the repository" '! grep -q "+b2" <<<"$out"'
has "but counts it" "outside the folders of your skills: 1." "$out"
printf 'two\t%s\texternal/many\tskills/two\texternal\n' "$TMP/many.git" >> "$HOME/list.tsv"
out=$(echo y | "$S" accept one 2>&1)
has "accept shows every listed skill it moves" "+b2" "$out"
yes_ "with nothing left to count" '! grep -q "Not shown" <<<"$out"'
yes_ "and applies it" '[ "$(cat "$HOME/.claude/skills/one/SKILL.md")" = a2 ]'

printf '%s\n' "$ours" "$ours" > "$HOME/list.tsv"
has "a repeated name is refused" "two rows are named demo" "$("$S" install 2>&1)"
printf '%s\n' "${ext}s" > "$HOME/list.tsv"
has "a misspelt external is refused" "can only be" "$("$S" update 2>&1)"
printf 'ext\t%s\texternal/ext\t\texternal\n' "$TMP/ext.git" > "$HOME/list.tsv"
has "an empty path does not hide external" "path column is empty" "$("$S" update 2>&1)"

printf 'ext\t%s\texternal/ext\t.\texternal\n' "$TMP/ext.git" > "$HOME/list.tsv"; rm -f "$HOME/.claude/skills/ext2"
git init -q "$HOME/lists"
printf '# my list\n%s\next2\t%s\texternal/ext\t.\n%s\n' "$ext" "$TMP/ext.git" "$ours" > "$HOME/lists/skills.tsv"
ln -sfn "$HOME/lists/skills.tsv" "$MANIFEST_FILE"; "$S" install >/dev/null 2>&1
out=$("$S" remove ext 2>&1)
yes_ "remove takes the link away" '[ ! -L "$HOME/.claude/skills/ext" ]'
yes_ "and only that row, through the linked manifest" '[ -L "$MANIFEST_FILE" ] && [ "$(cut -f1 "$HOME/lists/skills.tsv" | tr "\n" ,)" = "# my list,ext2,demo," ]'
yes_ "and leaves the repository" '[ -f "$HOME/.local/share/skills-sync/repos/external/ext/SKILL.md" ]'
has "remove names the skills that share the repository" "use that repository: ext2" "$out"
has "remove reminds to push the list" "Commit and push the list" "$out"
has "remove refuses an unknown skill" "nope is not in" "$("$S" remove nope 2>&1)"
has "remove refuses a path" "not a path" "$("$S" remove demo/ 2>&1)"

printf '%s\n' "$ours" > "$HOME/lists/skills.tsv"
ln -s "$HOME/elsewhere" "$HOME/.claude/skills/foreign"
out=$("$S" update 2>&1)
has "update names a link that left the manifest" "skills-sync remove ext2" "$out"
yes_ "but leaves it" '[ -L "$HOME/.claude/skills/ext2" ]'
yes_ "and says nothing of links it did not make" '! grep -q foreign <<<"$out"'
has "remove refuses a link it did not make" "not a link made by" "$("$S" remove foreign 2>&1)"
rm -rf "$HOME/.local/share/skills-sync/repos/external"
"$S" remove ext2 >/dev/null 2>&1
yes_ "remove works without the row, and with the repository gone" '[ ! -L "$HOME/.claude/skills/ext2" ]'

rm "$HOME/.claude/skills/demo"; mkdir "$HOME/.claude/skills/demo"; echo mine > "$HOME/.claude/skills/demo/SKILL.md"
has "remove leaves a real directory alone" "left alone" "$("$S" remove demo 2>&1)"
yes_ "with its files" '[ "$(cat "$HOME/.claude/skills/demo/SKILL.md")" = mine ]'
has "update with an empty list says so" "no skills listed" "$("$S" update 2>&1)"

has "help prints the whole header" "No file of a skill is ever deleted" "$("$S" help)"

[ $fails = 0 ] && echo "all passed"
exit $fails
