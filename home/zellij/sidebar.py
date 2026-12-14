"""Status sidebar for the zellij "tepavi" layout.

The containers of one compose project, then the state of some systemd user
units. Redraws every few seconds, and at once when the pane is resized.

    zellij-sidebar [--project NAME] [--interval SECONDS] [UNIT...]

The project defaults to the zellij session name. Containers are matched by
compose's project label rather than by directory: the working_dir label goes
stale when a repo moves. `docker inspect` gives JSON with exact start times,
exit codes and health, so nothing is parsed out of docker's human-readable
status text. docker and systemctl come from PATH, to follow the host's runtime.
"""

import argparse
import json
import os
import re
import signal
import subprocess
import sys
from datetime import datetime, timezone


def rgb(hex_color):
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return f"\x1b[38;2;{r};{g};{b}m"


# Tokyo Night, as in home/zellij.nix.
GREEN = rgb("#9ece6a")
YELLOW = rgb("#e0af68")
RED = rgb("#f7768e")
DIM = rgb("#565f89")
BLUE = rgb("#7aa2f7")
BOLD = "\x1b[1m"
RESET = "\x1b[0m"


def run(*cmd):
    """stdout of cmd, or raise RuntimeError with the first line of stderr."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise RuntimeError(str(e)) from e
    if p.returncode != 0:
        lines = (p.stderr or p.stdout).strip().splitlines()
        raise RuntimeError(lines[0] if lines else f"exit {p.returncode}")
    return p.stdout


def since(timestamp):
    """Docker's RFC 3339 timestamp -> compact age: 45s, 12m, 3h, 2d."""
    # fromisoformat takes at most microseconds; docker gives nanoseconds.
    timestamp = re.sub(r"(\.\d{6})\d*", r"\1", timestamp.replace("Z", "+00:00"))
    started = datetime.fromisoformat(timestamp)
    seconds = (datetime.now(timezone.utc) - started).total_seconds()
    for unit, size in (("d", 86400), ("h", 3600), ("m", 60)):
        if seconds >= size:
            return f"{int(seconds // size)}{unit}"
    return f"{max(int(seconds), 0)}s"


def container_rows(project):
    """(color, service, status) per container of the project."""
    ids = run("docker", "ps", "-aq",
              "--filter", f"label=com.docker.compose.project={project}").split()
    if not ids:
        return []
    rows = []
    for c in json.loads(run("docker", "inspect", *ids)):
        state = c["State"]
        service = c["Config"]["Labels"].get("com.docker.compose.service",
                                            c["Name"].lstrip("/"))
        status = state["Status"]
        if status == "running":
            health = (state.get("Health") or {}).get("Status")
            age = since(state["StartedAt"])
            if health == "unhealthy":
                rows.append((RED, service, f"{age} sick"))
            elif health == "starting":
                rows.append((YELLOW, service, f"{age} …"))
            else:
                rows.append((GREEN, service, age))
        elif status == "exited":
            code = state["ExitCode"]
            # A one-shot service that finished cleanly is not a problem.
            rows.append((DIM if code == 0 else RED, service, f"exit {code}"))
        elif status == "dead":
            rows.append((RED, service, status))
        else:  # restarting, paused, created, removing
            rows.append((YELLOW, service, status))
    return sorted(rows, key=lambda r: r[1])


def unit_row(unit):
    props = {}
    try:
        out = run("systemctl", "--user", "show", unit,
                  "-p", "LoadState", "-p", "ActiveState", "-p", "SubState")
        props = dict(line.split("=", 1) for line in out.splitlines()
                     if "=" in line)
    except RuntimeError:
        pass
    active = props.get("ActiveState", "")
    if props.get("LoadState", "not-found") == "not-found":
        return DIM, unit, "absent"
    if active == "active":
        return GREEN, unit, props.get("SubState", active)
    if active == "failed":
        return RED, unit, "failed"
    if active in ("activating", "deactivating", "reloading"):
        return YELLOW, unit, active
    return DIM, unit, active


def row(width, color, name, status):
    """Colored dot, name, status right-aligned; clipped to the width."""
    room = max(width - len(status) - 4, 1)
    if len(name) > room:
        name = name[:room - 1] + "…"
    return f" {color}●{RESET} {name:<{room}} {DIM}{status}{RESET}"


def render(project, units):
    try:
        width = os.get_terminal_size(sys.stdout.fileno()).columns
    except OSError:
        width = 30
    lines = [f" {BOLD}{BLUE}{project or '?'}{RESET}"]
    if not project:
        lines.append(f" {DIM}no project (not in zellij?){RESET}")
    else:
        try:
            rows = container_rows(project)
            lines += [row(width, *r) for r in rows]
            if not rows:
                lines.append(f" {DIM}no containers{RESET}")
        except (RuntimeError, ValueError, KeyError) as e:
            lines.append(f" {RED}docker: {e}{RESET}")
    if units:
        lines += ["", f" {BOLD}{BLUE}services{RESET}"]
        lines += [row(width, *unit_row(u)) for u in units]
    # Home, draw over the old frame, clear what is left below: no flicker.
    frame = "".join(f"{line}\x1b[K\n" for line in lines)
    sys.stdout.write(f"\x1b[H{frame}\x1b[J")
    sys.stdout.flush()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--project",
                        default=os.environ.get("ZELLIJ_SESSION_NAME", ""))
    parser.add_argument("--interval", type=float, default=2)
    parser.add_argument("units", nargs="*")
    args = parser.parse_args()

    # Wait for SIGWINCH or the interval, whichever comes first, so a resize
    # redraws at once. Blocked, the signal queues up for sigtimedwait.
    signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGWINCH})
    sys.stdout.write("\x1b[?25l")
    try:
        while True:
            render(args.project, args.units)
            signal.sigtimedwait({signal.SIGWINCH}, args.interval)
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write("\x1b[?25h")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
