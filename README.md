<div align="center">

# 🔗 claude-skills-sync

### One list. Every skill. Every computer.

Keep each Claude Code skill in its own git repository,
and have the same ones, up to date, on every computer you use.

![Claude Code](https://img.shields.io/badge/Claude%20Code-skills-D97757?style=flat)
![Bash](https://img.shields.io/badge/bash-4.4%2B-4EAA25?style=flat&logo=gnubash&logoColor=white)
![Python](https://img.shields.io/badge/python-3-3776AB?style=flat&logo=python&logoColor=white)
![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20macOS%20%7C%20WSL-lightgrey?style=flat)
[![tests](https://github.com/aavzpy2023/claude-skills-sync/actions/workflows/tests.yml/badge.svg)](https://github.com/aavzpy2023/claude-skills-sync/actions/workflows/tests.yml)
![License](https://img.shields.io/badge/license-MIT-blue?style=flat)

<img src="assets/demo.gif" alt="skills-sync install clones and links three skills, status shows one of them behind, and update brings it up to date" width="820">

<sub>Real output, with made-up skills.</sub>

</div>

---

## Why

Skills copied by hand drift: each computer ends up with its own version, and nothing tells you which one is the good
one. Here the repository is the only copy, so there is nothing to drift.

| You want to | Run |
|---|---|
| Set up a new computer | `skills-sync install` |
| Know whether you are running the latest version | `skills-sync status` |
| Bring every skill up to date | `skills-sync update` |
| Review and apply a change in somebody else's skill | `skills-sync accept <skill>` |

It never deletes a skill's files, and it never runs a skill.

## Quick start

You need [Git](https://git-scm.com/downloads) installed: it is what downloads this tool and every skill in your list.

```bash
git clone https://github.com/aavzpy2023/claude-skills-sync ~/claude-skills-sync
~/claude-skills-sync/bin/skills-sync setup
```

`setup` makes the `skills-sync` command available and creates your list, `~/.config/skills-sync/skills.tsv`. If
`~/.local/bin` is not on your PATH, it prints the line to add. Put one row per skill in the list, then:

```bash
skills-sync install     # clone and link what is missing
skills-sync status      # what is installed, and whether it is current
skills-sync update      # pull everything
```

New skills show up in the next Claude Code session.

## Your list of skills

One row per skill, its columns **separated by tabs**:

```tsv
handoff	https://github.com/aavzpy2023/handoff.git	handoff	skills/handoff
```

| Column | What it is |
|---|---|
| name | the skill's name, and its folder in `~/.claude/skills` |
| clone URL | https, or SSH for a private repository your key can read |
| local directory | the folder the repository is cloned into, under `$REPOS_DIR` |
| path | where the skill is inside the repository: the folder that holds `SKILL.md`, or `.` if it is at the root |
| `external` | optional: marks a skill that is not yours, so its changes wait for your approval |

Two skills can live in the same repository: give both rows the same URL and local directory.

**To share the list between computers**, keep it in a repository of your own, which can be private, and link it:

```bash
git clone <your repository> ~/my-skills
ln -sfn ~/my-skills/skills.tsv ~/.config/skills-sync/skills.tsv
```

`update` pulls that repository too, so a skill you add on one computer is announced on the others.

### Skills written by others

A skill is instructions and scripts that Claude Code follows with your permissions. Mark the ones you did not write
with `external` in the fifth column:

```tsv
some-skill	https://github.com/author/repo.git	external/repo	skills/some-skill	external
```

`update` then says what is new in them without applying it. `skills-sync accept some-skill` shows the commits and the
diff of the skill's folder, asks, and moves the repository to that exact commit. Files changed outside that folder are
counted, not shown, with the command to see them: look at them if the skill uses anything outside its own folder. The
first `install` has no earlier version to compare with, so read the skill then.

Only the skill's folder is linked. If the repository is a plugin with hooks, commands or MCP servers, those parts are
not installed: use `/plugin` in Claude Code for it.

### Removing a skill

```bash
skills-sync remove some-skill
```

It takes away the link and the row in your list, and leaves the repository where it is: it may hold work of yours.
Commit and push the list if you share it. On your other computers `update` then names the link that stayed behind, and
the same command takes it away there.

Deleting only the row is not enough: the link stays, and Claude Code goes on using the skill.

## How it works

```mermaid
flowchart LR
    M[("skills.tsv<br/><i>your list</i>")] -->|says where each skill lives| R

    subgraph R["Repositories: the source of truth"]
        R1["repo A<br/><code>skills/one</code>"]
        R2["repo B<br/><code>skills/two</code>"]
    end

    subgraph S["~/.claude/skills: links, not copies"]
        L1["one"]
        L2["two"]
    end

    L1 -.->|symlink| R1
    L2 -.->|symlink| R2
    C([Claude Code]) -->|reads| S
    G([skills-sync update]) -->|pulls| R
```

- **The repository is the source of truth.** Edit and commit a skill in its own repository, as always.
- **Links, not copies.** Pulling a repository is the update. Nothing is copied, so nothing drifts silently.
- **The list never pins a version.** It says where a skill is, not which commit.

## Commands

| Command | What it does |
|---|---|
| `skills-sync setup` | link the command into `~/.local/bin` and create your list if there is none |
| `skills-sync status` | version, whether the entry is a link, and how far each repository is from its remote. `--no-fetch` works offline |
| `skills-sync install` | clone what is missing and link it. Never replaces a real directory |
| `skills-sync install --adopt` | the same, but moves a real directory to `~/.claude/skills/.adopted-<timestamp>/` and links in its place |
| `skills-sync update` | fast-forward this tool, your list and every repository in it. One with uncommitted work is reported, not pulled |
| `skills-sync accept <skill>` | show what changed in an `external` skill, ask, and apply it. Skills in the same repository move together |
| `skills-sync remove <skill>` | take away its link and its row in your list. The repository stays |
| `skills-sync help` | the above, from the script |

No file of a skill is ever deleted, and no skill runs during any of this. For a skill that is not marked `external`, `update`
brings whatever its repository publishes next, so leave the mark out only where you trust that.

## Configuration

| Variable | Default | What it is |
|---|---|---|
| `MANIFEST` | `~/.config/skills-sync/skills.tsv` | your list |
| `REPOS_DIR` | `~/.local/share/skills-sync/repos` | where the repositories are cloned |
| `SKILLS_DIR` | `~/.claude/skills` | where Claude Code looks for skills |
| `BIN_DIR` | `~/.local/bin` | where `setup` links the command |

If your repositories are already cloned somewhere, set `REPOS_DIR` to that folder in your shell's startup file.

**On Windows, use WSL**, and run Claude Code inside WSL too. In Git Bash the script stops and says so. macOS ships
an older bash: install a current one with `brew install bash`.

<details>
<summary><b>Troubleshooting</b></summary>

| Message | Cause |
|---|---|
| `could not clone ...` | wrong URL, or no access to a private repository from this computer |
| `copy, DRIFTED` | the entry is a real directory that differs from the repository. Compare them before `--adopt`: the difference may be work that was never pushed |
| `a real directory is in the way` | `install` without `--adopt`, by design |
| `uncommitted changes, not pulled` | commit or stash in that repository, then `update` again |
| `external, not applied` | a skill marked `external` has new commits: `skills-sync accept <skill>` shows them |
| `its history was rewritten or diverged` | the author replaced commits you already had, or you have commits of your own. Look at the repository before going on |
| `two rows are named ...` | a name can be used once: the second row would take over the link of the first |
| `pull failed, ...` | the branch diverged, or the network failed. The message shows git's own error |
| `not in manifest` | a skill that your list does not name, so `update` does not touch it |
| `linked here but not in the manifest` | its row is gone, maybe removed on another computer: `skills-sync remove <skill>` takes the link away |

</details>

## Tests

```bash
bash tests/test_skills_sync.sh
```

They run in a temporary HOME with throwaway repositories, without network.

## Works well with

| | | |
|---|---|---|
| 🔗 | **claude-skills-sync** | Keeps your skills installed and up to date on every computer |
| 🤝 | [**Handoff**](https://github.com/aavzpy2023/handoff) | Carries the open work from one session to the next |
| 🧠 | [**ClaudeBrain**](https://github.com/aavzpy2023/ClaudeBrain) | Archives every session word for word, and finds any of them later |

## License

[MIT](LICENSE)
