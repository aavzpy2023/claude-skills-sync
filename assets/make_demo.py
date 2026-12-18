"""Regenerate assets/demo.gif: the real skills-sync against throwaway repositories.

Usage: uv run --with pillow python assets/make_demo.py
Nothing personal goes in: HOME points at a temp folder, and the example URLs are redirected to local
repositories created here, so nothing is read from this computer or from the network.
"""
import os
import subprocess
import tempfile
import textwrap
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "assets" / "demo.gif"
FONT = "/usr/share/fonts/noto/NotoSansMono-Regular.ttf"
COLS, ROWS, SIZE, PAD = 92, 11, 15, 16
BG, FG, PROMPT = (24, 26, 33), (220, 223, 228), (120, 200, 140)
AMBER, MUTED = (229, 180, 95), (140, 146, 158)
BASE = "https://github.com/you/"
STEPS = ["skills-sync install", "skills-sync status", "skills-sync update", "skills-sync status"]
SKILLS = {"release-notes": "1.2.0", "sql-review": "0.4.1", "thesis-style": "2.0.0"}


def sh(cmd: str, env: dict[str, str], cwd: Path) -> str:
    done = subprocess.run(["bash", "-c", cmd], env=env, cwd=cwd, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, check=True)
    return done.stdout


def commit(name: str, version: str, message: str, env: dict[str, str], tmp: Path) -> None:
    work = tmp / "work" / name
    (work / ".claude-plugin").mkdir(parents=True, exist_ok=True)
    (work / ".claude-plugin" / "plugin.json").write_text('{"version": "%s"}' % version)
    skill = work / "skills" / name
    skill.mkdir(parents=True, exist_ok=True)
    (skill / "SKILL.md").write_text(f"{name} {version}\n")
    sh(f"git add -A && git commit -qm '{message}' && git push -q origin HEAD", env, work)


def build(tmp: Path) -> dict[str, str]:
    home = tmp / "home"
    (tmp / "work").mkdir(parents=True)
    (tmp / "remote").mkdir()
    home.mkdir()
    env = {"PATH": f"{home}/.local/bin:{os.environ['PATH']}", "HOME": str(home), "SHELL": "/bin/bash",
           "GIT_CONFIG_GLOBAL": str(tmp / "gitconfig"), "GIT_CONFIG_NOSYSTEM": "1", "LC_ALL": "C.UTF-8"}
    sh(f"git config --global user.name demo; git config --global user.email demo@example.org;"
       f"git config --global init.defaultBranch main;"
       f"git config --global url.'{tmp}/remote/'.insteadOf '{BASE}'", env, tmp)
    for name in ["skills-sync", "my-skills", *SKILLS]:
        sh(f"git init -q --bare remote/{name}.git && git clone -q {BASE}{name}.git work/{name}", env, tmp)
    for name, version in SKILLS.items():
        commit(name, version, "First version", env, tmp)

    tool, mine = tmp / "work" / "skills-sync", tmp / "work" / "my-skills"
    sh(f"mkdir bin && cp '{REPO}/bin/skills-sync' bin/ && cp '{REPO}/skills.example.tsv' . && git add -A "
       "&& git commit -qm tool && git push -q origin HEAD", env, tool)
    rows = "".join(f"{n}\t{BASE}{n}.git\t{n}\tskills/{n}\n" for n in SKILLS)
    (mine / "skills.tsv").write_text(rows)
    sh("git add -A && git commit -qm list && git push -q origin HEAD", env, mine)
    sh(f"git clone -q {BASE}skills-sync.git skills-sync && git clone -q {BASE}my-skills.git my-skills "
       "&& mkdir -p .config/skills-sync && ln -s ~/my-skills/skills.tsv .config/skills-sync/skills.tsv "
       "&& skills-sync/bin/skills-sync setup", env, home)
    return env


def color(line: str) -> tuple[int, int, int]:
    if "behind" in line and "up to date" not in line:
        return AMBER
    if line.startswith(("SKILL ", "cloning", "skills-sync itself", "manifest:")):
        return MUTED
    return FG


def frame(lines: list[tuple[str, tuple[int, int, int]]], font: ImageFont.FreeTypeFont) -> Image.Image:
    size = (PAD * 2 + int(font.getlength("M") * COLS), PAD * 2 + ROWS * (SIZE + 6))
    img = Image.new("RGB", size, BG)
    draw = ImageDraw.Draw(img)
    for row, (text, fill) in enumerate(lines[-ROWS:]):
        draw.text((PAD, PAD + row * (SIZE + 6)), text, font=font, fill=fill)
    return img


def main() -> None:
    font = ImageFont.truetype(FONT, SIZE)
    frames: list[Image.Image] = []
    durations: list[int] = []
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        env = build(tmp)
        for number, step in enumerate(STEPS):
            if number == 1:  # someone publishes a new version after the install
                commit("sql-review", "0.5.0", "Check indexes on foreign keys", env, tmp)
            for k in range(0, len(step) + 1, 2):
                frames.append(frame([("$ " + step[:k] + "▌", PROMPT)], font))
                durations.append(50)
            output = sh(step, env, tmp).replace(str(tmp / "home"), "~").rstrip()
            screen = [("$ " + step, PROMPT)]
            for line in output.splitlines():
                screen += [(part, color(line)) for part in textwrap.wrap(line, COLS, drop_whitespace=False) or [""]]
            frames.append(frame(screen, font))
            durations.append(4500)
    frames[0].save(OUT, save_all=True, append_images=frames[1:], duration=durations, loop=0, optimize=True, disposal=2)
    print(f"{OUT} - {len(frames)} frames, {OUT.stat().st_size / 1e3:.0f} kB")


if __name__ == "__main__":
    main()
