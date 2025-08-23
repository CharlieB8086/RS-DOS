#!/usr/bin/env python3
# RS-DOSshell_external.py — opens an EXTERNAL Windows CMD window running its own interactive shell.
# Stdlib-only. Built-ins: greet, echo, clear, find, hash, todo, calc, exit.
import os, sys, subprocess, cmd, shlex, argparse, re, json, hashlib
from dataclasses import dataclass, asdict
from pathlib import Path
from datetime import datetime
from typing import List

# ---------------------- external console launcher (Windows) ----------------------
def _launch_external_console_if_needed():
    """
    Default: spawn a NEW console window on Windows and exit the parent.
    Pass --here to run inside the current console instead.
    On non-Windows, just run in-place.
    """
    if "--here" in sys.argv:
        sys.argv.remove("--here")
        return  # run in current console

    if os.name != "nt":
        return  # non-Windows: no external window magic

    # Avoid infinite respawns
    if os.environ.get("RS-DOS_EXT_CHILD") == "1":
        return

    py = sys.executable
    script = os.path.abspath(__file__)
    env = os.environ.copy()
    env["RS-DOS_EXT_CHILD"] = "1"

    # Prefer CREATE_NEW_CONSOLE to guarantee a separate window
    CREATE_NEW_CONSOLE = getattr(subprocess, "CREATE_NEW_CONSOLE", 0x00000010)
    try:
        subprocess.Popen([py, script, "--child"], env=env, creationflags=CREATE_NEW_CONSOLE)
    except Exception:
        # Fallback: use 'start' via cmd
        cmdline = f'start "RS-DOS Shell" cmd /k "{py} \\"{script}\\" --child"'
        subprocess.Popen([os.environ.get("COMSPEC", "cmd.exe"), "/c", cmdline], env=env, shell=False)
    sys.exit(0)

# --------------------------- utilities (find/hash) ---------------------------
def _iter_files(root: Path, ignore: List[str], exts: List[str]):
    ig = set(ignore or [])
    ex = [e.lower().lstrip(".") for e in (exts or [])]
    for p in root.rglob("*"):
        if p.is_dir():
            if p.name in ig:
                continue
            continue
        if ex and p.suffix.lower().lstrip(".") not in ex:
            continue
        yield p

def find_files(pattern: str, path: Path, regex: bool, ignore_case: bool, count_only: bool, exts: List[str], ignore: List[str]):
    flags = re.IGNORECASE if ignore_case else 0
    rx = re.compile(pattern, flags) if regex else None
    targets = [path] if path.is_file() else list(_iter_files(path, ignore, exts))
    total = 0
    for f in targets:
        try:
            text = f.read_text(encoding="utf-8", errors="ignore")
        except Exception as e:
            print(f"[warn] {f}: {e}")
            continue
        if rx:
            matches = list(rx.finditer(text))
            c = len(matches)
            if c:
                total += c
                if count_only:
                    print(f"{f}: {c}")
                else:
                    # compute line numbers
                    starts = [0]
                    for i, ch in enumerate(text):
                        if ch == "\n": starts.append(i + 1)
                    import bisect
                    for m in matches:
                        idx = m.start()
                        ln = bisect.bisect_right(starts, idx)
                        s0 = starts[ln - 1]
                        s1 = text.find("\n", s0)
                        if s1 == -1: s1 = len(text)
                        line = text[s0:s1].rstrip()
                        print(f"{f}:{ln}: {line}")
        else:
            hay = text if not ignore_case else text.lower()
            needle = pattern if not ignore_case else pattern.lower()
            c = hay.count(needle)
            if c:
                total += c
                if count_only:
                    print(f"{f}: {c}")
                else:
                    for i, line in enumerate(text.splitlines(), start=1):
                        sline = line if not ignore_case else line.lower()
                        if needle in sline:
                            print(f"{f}:{i}: {line}")
    if count_only:
        print(f"TOTAL: {total}")

def hash_file(file: Path, algo: str, chunk: int):
    try:
        h = hashlib.new(algo)
    except ValueError:
        print(f"Unknown algorithm: {algo}")
        return
    with file.open("rb") as f:
        while True:
            b = f.read(chunk)
            if not b: break
            h.update(b)
    print(h.hexdigest())

# --------------------------- To-do storage ---------------------------
@dataclass
class Item:
    id: int
    text: str
    done: bool
    created: str

def _db_dir() -> Path:
    p = Path.home() / ".RS-DOS"
    p.mkdir(exist_ok=True)
    return p

def _db_path() -> Path:
    return _db_dir() / "todo.json"

def _load_items() -> List[Item]:
    p = _db_path()
    if not p.exists(): return []
    try:
        return [Item(**x) for x in json.loads(p.read_text(encoding="utf-8"))]
    except Exception:
        return []

def _save_items(items: List[Item]) -> None:
    _db_path().write_text(json.dumps([asdict(i) for i in items], indent=2), encoding="utf-8")

def _next_id(items: List[Item]) -> int:
    return (max((i.id for i in items), default=0) + 1)

# --------------------------- Interactive shell ---------------------------
class KitShell(cmd.Cmd):
    prompt = "RS-DOS> "
    intro = "Welcome to RS-DOS Shell — type 'help' for commands, 'exit' to quit."

    # greet
    def do_greet(self, arg):
        """greet NAME [-s|--shout]  : Say hello (optionally LOUD)."""
        p = argparse.ArgumentParser(prog="greet", add_help=False)
        p.add_argument("name")
        p.add_argument("-s", "--shout", action="store_true")
        try:
            a = p.parse_args(shlex.split(arg))
        except SystemExit:
            print("usage: greet NAME [-s|--shout]"); return
        msg = f"Hello, {a.name}!"
        if a.shout: msg = msg.upper()
        print(msg)

    # echo
    def do_echo(self, arg):
        """echo TEXT...               : Print a line of text."""
        print(arg)

    # clear
    def do_clear(self, arg):
        """clear                      : Clear the screen."""
        os.system("cls" if os.name == "nt" else "clear")

    # exit/quit
    def do_exit(self, arg):
        """exit                       : Quit the shell."""
        print("Bye.")
        return True
    def do_quit(self, arg):
        """quit                       : Alias for exit."""
        return self.do_exit(arg)

    # find
    def do_find(self, arg):
        """find PATTERN [PATH] [options]
Options:
  -r, --regex            Use regex pattern
  -i, --ignore-case      Case-insensitive
  -c, --count            Show counts only
  -e EXT ...             Filter by extensions (e.g. -e py -e txt)
  --ignore NAME ...      Ignore dir names (default: .git node_modules __pycache__)
"""
        p = argparse.ArgumentParser(prog="find", add_help=False)
        p.add_argument("pattern")
        p.add_argument("path", nargs="?", default=".")
        p.add_argument("-r", "--regex", action="store_true")
        p.add_argument("-i", "--ignore-case", action="store_true")
        p.add_argument("-c", "--count", action="store_true")
        p.add_argument("-e", "--ext", nargs="*", default=[])
        p.add_argument("--ignore", nargs="*", default=[".git","node_modules","__pycache__"])
        try:
            a = p.parse_args(shlex.split(arg))
        except SystemExit:
            print(self.do_find.__doc__); return
        find_files(a.pattern, Path(a.path), a.regex, a.ignore_case, a.count, a.ext, a.ignore)

    # hash
    def do_hash(self, arg):
        """hash FILE [-a ALGO] [--chunk N]  : Compute file hash (sha256 default)."""
        p = argparse.ArgumentParser(prog="hash", add_help=False)
        p.add_argument("file")
        p.add_argument("-a", "--algo", default="sha256")
        p.add_argument("--chunk", type=int, default=65536)
        try:
            a = p.parse_args(shlex.split(arg))
        except SystemExit:
            print(self.do_hash.__doc__); return
        hash_file(Path(a.file), a.algo, a.chunk)

    # todo
    def do_todo(self, arg):
        """todo add TEXT... | list [-a] | done ID | rm ID | clear --yes"""
        sp = argparse.ArgumentParser(prog="todo", add_help=False)
        sub = sp.add_subparsers(dest="sub")
        p_add = sub.add_parser("add", add_help=False); p_add.add_argument("text", nargs=argparse.REMAINDER)
        p_list = sub.add_parser("list", add_help=False); p_list.add_argument("-a", "--all", action="store_true")
        p_done = sub.add_parser("done", add_help=False); p_done.add_argument("id", type=int)
        p_rm = sub.add_parser("rm", add_help=False); p_rm.add_argument("id", type=int)
        p_clear = sub.add_parser("clear", add_help=False); p_clear.add_argument("-y", "--yes", action="store_true")
        try:
            a = sp.parse_args(shlex.split(arg))
        except SystemExit:
            print(self.do_todo.__doc__); return

        if a.sub == "add":
            text = " ".join(a.text).strip()
            if not text: print("Refuse to add empty item."); return
            items = _load_items()
            it = Item(_next_id(items), text, False, datetime.utcnow().isoformat(timespec="seconds")+"Z")
            items.append(it); _save_items(items)
            print(f"Added #{it.id}: {it.text}")
        elif a.sub == "list":
            items = _load_items()
            rows = [i for i in items if (a.all or not i.done)]
            if not rows: print("(no items)"); return
            for i in rows:
                mark = "✓" if i.done else " "
                print(f"[{mark}] {i.id:>3}  {i.text}  (created {i.created})")
        elif a.sub == "done":
            items = _load_items()
            for i in items:
                if i.id == a.id:
                    i.done = True; _save_items(items); print(f"Done: #{a.id}"); return
            print(f"No item {a.id}")
        elif a.sub == "rm":
            items = _load_items()
            new = [i for i in items if i.id != a.id]
            if len(new) == len(items): print(f"No item {a.id}"); return
            _save_items(new); print(f"Removed #{a.id}")
        elif a.sub == "clear":
            if not a.yes: print("Refuse to clear without --yes"); return
            _save_items([]); print("Cleared all items.")
        else:
            print(self.do_todo.__doc__)

    # calc
    def do_calc(self, arg):
        """calc add NUM ... | calc mul NUM ..."""
        p = argparse.ArgumentParser(prog="calc", add_help=False)
        sub = p.add_subparsers(dest="sub")
        aadd = sub.add_parser("add", add_help=False); aadd.add_argument("nums", nargs="+", type=float)
        amul = sub.add_parser("mul", add_help=False); amul.add_argument("nums", nargs="+", type=float)
        try:
            a = p.parse_args(shlex.split(arg))
        except SystemExit:
            print(self.do_calc.__doc__); return
        if a.sub == "add":
            print(sum(a.nums))
        elif a.sub == "mul":
            out = 1.0
            for n in a.nums: out *= n
            print(int(out) if out.is_integer() else out)
        else:
            print(self.do_calc.__doc__)

    # run OS commands with !
    def default(self, line: str):
        if line.startswith("!"):
            os.system(line[1:])
        else:
            print(f"Unknown command: {line!r}. Try 'help'.")

# ---------------------------------- main ----------------------------------
def main():
    _launch_external_console_if_needed()
    if "--child" in sys.argv:
        sys.argv.remove("--child")
    # Nice title on Windows
    if os.name == "nt":
        try:
            import ctypes
            ctypes.windll.kernel32.SetConsoleTitleW("RS-DOS Shell")
        except Exception:
            pass
    KitShell().cmdloop()

if __name__ == "__main__":
    main()
