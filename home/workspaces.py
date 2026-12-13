"""Keep DP-1 and DP-2 in step.

Each workspace set is a pair of named workspaces, "<set>" on DP-1 and "<set>-2"
on DP-2, at the same position on both monitors. niri never removes named
workspaces, even empty ones, so the positions stay put.

    ws default   both monitors to position 1
    ws tepavi    both monitors to position 2; opens ghostty and zed if missing

Safe to run repeatedly: missing workspaces are created, misplaced ones moved back.
"""

import json
import subprocess
import sys
import time

OUTPUTS = ["DP-1", "DP-2"]
SETS = ["default", "tepavi"]  # position on the monitor = place in this list

HOST = "tepavi-dev"
# Own app-id to find the window again; the prefix keeps ghostty window rules matching.
TERMINAL_APP_ID = f"com.mitchellh.ghostty.{HOST}"
ZELLIJ_SESSION = "tepavi"  # attached on login, created if missing
ZED_APP_ID = "dev.zed.Zed"
ZED_URL = f"ssh://{HOST}/~/dev/psysolutions"
ZED_TITLE = "psysolutions"  # matched against zed's window title


def workspace_name(set_name, output_index):
    """niri names are global, so each monitor gets its own: tepavi, tepavi-2."""
    return set_name if output_index == 0 else f"{set_name}-{output_index + 1}"


# --- Talking to niri ---------------------------------------------------------


def query(what):
    """niri's state as JSON: "workspaces" or "windows"."""
    result = subprocess.run(
        ["niri", "msg", "--json", what], check=True, capture_output=True, text=True
    )
    return json.loads(result.stdout)


def action(*args):
    subprocess.run(["niri", "msg", "action", *args], check=True, stdout=subprocess.DEVNULL)


def find_workspace(name):
    return next((ws for ws in query("workspaces") if ws["name"] == name), None)


def window_ids(matches):
    return {w["id"] for w in query("windows") if matches(w)}


# --- Workspaces --------------------------------------------------------------


def free_workspace(workspaces, output, adopt_first):
    """Position of the unnamed workspace on `output` that gets the new name.

    The first set adopts whatever unnamed workspace sits at position 1, so the
    windows already there become "default". Others take the empty one niri
    always keeps at the bottom of each monitor.
    """
    unnamed = [ws for ws in workspaces if ws["output"] == output and ws["name"] is None]
    if adopt_first and any(ws["idx"] == 1 for ws in unnamed):
        return 1
    return max(ws["idx"] for ws in unnamed if ws["active_window_id"] is None)


def ensure_workspace(output, name, position):
    """Make sure workspace `name` exists on `output` at `position`."""
    ws = find_workspace(name)
    if ws is None:
        idx = free_workspace(query("workspaces"), output, adopt_first=position == 1)
        action("focus-monitor", output)  # an index refers to the focused monitor
        action("set-workspace-name", "--workspace", str(idx), name)
        ws = find_workspace(name)

    if ws["output"] != output:
        action("move-workspace-to-monitor", "--reference", name, output)
        ws = find_workspace(name)

    if ws["idx"] != position:
        action("move-workspace-to-index", "--reference", name, str(position))


# --- Windows -----------------------------------------------------------------


def spawn_on(workspace, matches, command, timeout=20):
    """Start `command`, wait for its new window and put it on `workspace`.

    The window is moved by id once it appears, so it lands on the right
    workspace even if focus changed while it was starting.
    """
    before = window_ids(matches)
    action("focus-workspace", workspace)
    action("spawn", "--", *command)

    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        new = window_ids(matches) - before
        if new:
            window = str(min(new))
            action("move-window-to-workspace", "--window-id", window, "--focus", "false", workspace)
            return
        time.sleep(0.2)
    sys.exit(f"no window appeared for: {' '.join(command)}")


def is_terminal(window):
    return window["app_id"] == TERMINAL_APP_ID


def is_zed(window):
    return window["app_id"] == ZED_APP_ID


def is_zed_project(window):
    return is_zed(window) and ZED_TITLE in (window["title"] or "")


def open_tepavi():
    if not window_ids(is_terminal):
        spawn_on(
            workspace_name("tepavi", 0),
            is_terminal,
            ["ghostty", f"--class={TERMINAL_APP_ID}",
             "-e", "ssh", "-t", HOST, "zellij", "attach", "--create", ZELLIJ_SESSION],
        )

    if not window_ids(is_zed_project):
        spawn_on(workspace_name("tepavi", 1), is_zed, ["zeditor", ZED_URL])


# --- Main --------------------------------------------------------------------


def main(argv):
    if len(argv) != 2 or argv[1] not in SETS:
        sys.exit(f"usage: ws <{'|'.join(SETS)}>")
    chosen = argv[1]

    # Every set, in order, so the positions in front of the chosen one are right too.
    for position, set_name in enumerate(SETS, start=1):
        for i, output in enumerate(OUTPUTS):
            ensure_workspace(output, workspace_name(set_name, i), position)

    if chosen == "tepavi":
        open_tepavi()

    # Switch every monitor, ending with focus on the first.
    for i in reversed(range(len(OUTPUTS))):
        action("focus-workspace", workspace_name(chosen, i))


if __name__ == "__main__":
    main(sys.argv)
