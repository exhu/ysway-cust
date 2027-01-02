#!/usr/bin/env python3
"""List the key shortcuts of the running Sway session.

Reads the config Sway has loaded, so edits show up only after a reload.
Files it includes are read from disk.
"""

import glob
import json
import os
import re
import signal
import subprocess
import sys

MODIFIER_NAMES = {"mod4": "Super", "mod1": "Alt", "control": "Ctrl"}
MODIFIERS = {"shift", "lock", "ctrl", "control", "alt", "super",
             "mod1", "mod2", "mod3", "mod4", "mod5"}
# Bindings for the same keys coexist if they differ in one of these flags
DISTINCT_FLAGS = ("--release", "--locked", "--inhibited", "--border",
                  "--whole-window", "--exclude-titlebar", "--input-device=")
BIND_COMMANDS = {"bindsym", "bindcode", "unbindsym", "unbindcode"}


def swaymsg(message_type):
    try:
        result = subprocess.run(["swaymsg", "-r", "-t", message_type],
                                capture_output=True, text=True)
    except FileNotFoundError:
        sys.exit("list-shortcuts: swaymsg not found; is Sway installed?")
    if result.returncode != 0:
        detail = result.stderr.strip() or "unknown error"
        sys.exit(f"list-shortcuts: cannot reach Sway; is it running? ({detail})")
    return json.loads(result.stdout)


def logical_lines(text):
    """Return config lines without comments, with continued lines joined."""
    joined = []
    pending = ""
    for raw in text.splitlines():
        if not pending and raw.lstrip().startswith("#"):
            continue
        if raw.endswith("\\"):
            pending += raw[:-1]
            continue
        line = (pending + raw).strip()
        pending = ""
        if line == "{" and joined:
            joined[-1] += " {"  # opening brace on its own line
        elif line:
            joined.append(line)
    if pending.strip():
        joined.append(pending.strip())
    return joined


def unquote(text):
    text = text.strip()
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "\"'":
        return text[1:-1]
    return text


class ShortcutParser:
    def __init__(self):
        self.variables = {}
        self.modes = {"default": {}}  # mode -> {binding identity: (keys, action)}
        self.seen_files = set()

    def expand(self, text):
        names = sorted(self.variables, key=len, reverse=True)
        pattern = "|".join([r"\$\$"] + [re.escape(name) for name in names])
        return re.sub(pattern,
                      lambda m: self.variables.get(m.group(), "$"), text)

    def parse(self, text, path):
        self.seen_files.add(os.path.realpath(path))
        blocks = []  # open blocks: ("mode", name), ("bind", prefix) or ("skip", "")
        for line in logical_lines(text):
            if line == "}":
                if blocks:
                    blocks.pop()
                continue
            kind, value = blocks[-1] if blocks else ("", "")
            if kind == "skip":
                if line.endswith("{"):
                    blocks.append(("skip", ""))
                continue
            if kind == "bind":
                line = f"{value} {line}"
            mode = next((v for k, v in reversed(blocks) if k == "mode"), "default")
            self.parse_line(line, mode, blocks, path)

    def parse_line(self, line, mode, blocks, path):
        command, rest = (line.split(None, 1) + [""])[:2]
        command = command.lower()

        if command == "set":
            parts = rest.split(None, 1)
            if len(parts) == 2:
                self.variables[parts[0]] = unquote(self.expand(parts[1]))
        elif command == "include":
            self.include(unquote(self.expand(rest)), path)
        elif command == "mode":
            match = re.match(r"""(?:--pango_markup\s+)?("[^"]*"|'[^']*'|\S+)\s*(.*)""",
                             self.expand(rest))
            if not match:
                return
            name, body = unquote(match[1]), match[2]
            if body == "{":
                self.modes.setdefault(name, {})
                blocks.append(("mode", name))
            elif body:  # one-line form: mode "name" bindsym ...
                self.parse_line(body, name, blocks, path)
        elif command in BIND_COMMANDS:
            if re.fullmatch(r"(--\S+\s+)*\{", rest):
                blocks.append(("bind", f"{command} {rest[:-1].strip()}".strip()))
            else:
                self.bind(command, self.expand(rest), mode)
        elif line.endswith("{"):
            blocks.append(("skip", ""))

    def include(self, pattern, path):
        pattern = os.path.expandvars(os.path.expanduser(pattern))
        pattern = os.path.join(os.path.dirname(path), pattern)
        for name in sorted(glob.glob(pattern)):
            if os.path.realpath(name) in self.seen_files or os.path.isdir(name):
                continue
            try:
                with open(name, encoding="utf-8", errors="replace") as file:
                    text = file.read()
            except OSError as error:
                print(f"list-shortcuts: skipped {name}: {error.strerror}",
                      file=sys.stderr)
                continue
            self.parse(text, name)

    def bind(self, command, rest, mode):
        flags = []
        while rest.startswith("--"):
            flag, _, rest = rest.partition(" ")
            flags.append(flag)
            rest = rest.lstrip()
        parts = rest.split(None, 1)
        if not parts:
            return
        keys = parts[0].split("+")
        is_code = command.endswith("code")
        identity = (
            is_code,
            frozenset(f for f in flags if f.startswith(DISTINCT_FLAGS)),
            frozenset(k.lower() if k.lower() in MODIFIERS else k for k in keys),
        )
        bindings = self.modes.setdefault(mode, {})
        bindings.pop(identity, None)
        if command.startswith("un") or len(parts) < 2:
            return
        label = "+".join(MODIFIER_NAMES.get(k.lower(), k) for k in keys)
        if is_code:
            label += " (keycode)"
        if "--release" in flags:
            label += " (on release)"
        bindings[identity] = (label, parts[1])


def print_shortcuts(modes):
    shown = [(name, list(b.values())) for name, b in modes.items() if b]
    if not shown:
        print("No shortcuts found.")
        return
    width = max(len(keys) for _, rows in shown for keys, _ in rows)
    for index, (name, rows) in enumerate(shown):
        if index:
            print()
        print("Default mode" if name == "default" else f"Mode: {name}")
        for keys, action in rows:
            print(f"  {keys:<{width}}  {action}")


def main():
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)  # quiet when piped into head
    path = swaymsg("get_version")["loaded_config_file_name"]
    parser = ShortcutParser()
    parser.parse(swaymsg("get_config")["config"], path)
    print_shortcuts(parser.modes)


if __name__ == "__main__":
    main()
