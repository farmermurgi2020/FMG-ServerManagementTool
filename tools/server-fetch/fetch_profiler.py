"""Read-only download of the server profiler's files (and logs) over SFTP.

Lists and downloads only: it never writes, renames or deletes anything on the server.
Host, port and username are kept in %USERPROFILE%\\.thunderdome\\sftp.json (outside every repo).
The password is typed into a pop-up on every run and is never stored or printed.

Usage (Python 3 with paramiko; the Windows launcher is `py`):
    py fetch_profiler.py                      files changed since today 00:00 (local time)
    py fetch_profiler.py "2026-12-23 20:55"   files changed since that local time
    py fetch_profiler.py --sandbox ...        also the server's settings (Server/*.ini, *_SandboxVars.lua)
    py fetch_profiler.py --out D:\\some\\folder ...   where to put them (default: %USERPROFILE%\\fmg-profiler-downloads)

What it picks (changed since the given time):
    console text files in the data folder, FMGServerManagement/profiler/*.jfr (the Java recordings),
    the Lua profiler files in Lua/ (42.22) and mod_storage/fmgservermanagement/ (42.23),
    Logs/*DebugLog-server*.txt. A listing of those folders goes to _remote_listing.txt.
"""
import json
import os
import stat
import sys
import time
import tkinter as tk
from tkinter import ttk

import paramiko

CFG_DIR = os.path.join(os.path.expanduser("~"), ".thunderdome")
CFG = os.path.join(CFG_DIR, "sftp.json")
KNOWN_HOSTS = os.path.join(CFG_DIR, "known_hosts")
ROOTS = ["/.cache", "/Zomboid", "/home/container/.cache", "/home/container/Zomboid"]


def log(msg):
    print(time.strftime("[%H:%M:%S] ") + msg, flush=True)


def ask_login():
    cfg = {"host": "", "port": "22", "user": ""}
    if os.path.exists(CFG):
        with open(CFG, encoding="utf-8") as f:
            cfg.update(json.load(f))
    result = {}
    root = tk.Tk()
    root.title("Server SFTP - profiler download (read-only)")
    root.attributes("-topmost", True)
    frm = ttk.Frame(root, padding=12)
    frm.pack()
    entries = {}
    for i, (key, label, show) in enumerate([("host", "Host / IP", ""), ("port", "Port", ""),
                                            ("user", "Username", ""), ("password", "Password", "*")]):
        ttk.Label(frm, text=label).grid(row=i, column=0, sticky="w", pady=3)
        e = ttk.Entry(frm, width=36, show=show)
        e.insert(0, cfg.get(key, "") if key != "password" else "")
        e.grid(row=i, column=1, pady=3)
        entries[key] = e

    def ok(_=None):
        for k, e in entries.items():
            result[k] = e.get().strip() if k != "password" else e.get()
        root.destroy()

    ttk.Button(frm, text="Connect & download", command=ok).grid(row=4, column=0, columnspan=2, pady=8)
    root.bind("<Return>", ok)
    (entries["password"] if cfg["host"] else entries["host"]).focus_force()
    root.mainloop()
    h = result.get("host", "")
    for prefix in ("sftp://", "ssh://"):   # accept the hosting panel's "sftp://host:port" form
        if h.lower().startswith(prefix):
            h = h[len(prefix):]
    h = h.rstrip("/")
    if ":" in h:
        h, p = h.rsplit(":", 1)
        if p.isdigit():
            result["port"] = p
    result["host"] = h
    if not result.get("host") or not result.get("password"):
        log("Cancelled - nothing downloaded.")
        sys.exit(1)
    os.makedirs(CFG_DIR, exist_ok=True)
    with open(CFG, "w", encoding="utf-8") as f:
        json.dump({k: result[k] for k in ("host", "port", "user")}, f, indent=2)
    return result


def listdir(sftp, path):
    try:
        return sftp.listdir_attr(path)
    except IOError:
        return []


def parse_args(argv):
    since, out, sandbox = time.strftime("%Y-%m-%d"), os.path.join(os.path.expanduser("~"), "fmg-profiler-downloads"), False
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--sandbox":
            sandbox = True
        elif a == "--out" and i + 1 < len(argv):
            out = argv[i + 1]
            i += 1
        else:
            since = a
        i += 1
    since_ts = time.mktime(time.strptime(since, "%Y-%m-%d %H:%M" if " " in since else "%Y-%m-%d"))
    return since_ts, out, sandbox


def main():
    since, out_base, sandbox = parse_args(sys.argv[1:])
    login = ask_login()
    out = os.path.join(out_base, time.strftime("%Y-%m-%d_%H%M") + "_profiler")
    os.makedirs(out, exist_ok=True)
    client = paramiko.SSHClient()
    if os.path.exists(KNOWN_HOSTS):
        client.load_host_keys(KNOWN_HOSTS)
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    log("Connecting ...")
    client.connect(login["host"], port=int(login["port"] or 22), username=login["user"],
                   password=login["password"], look_for_keys=False, allow_agent=False, timeout=30)
    client.save_host_keys(KNOWN_HOSTS)
    login["password"] = None
    sftp = client.open_sftp()
    log("Connected (read-only: list + download only).")

    root = ROOTS[0]
    for cand in ROOTS:
        names = {a.filename for a in listdir(sftp, cand)}
        if "Server" in names or "Logs" in names:
            root = cand
            break
    log(f"Data folder: {root}")

    folders = ["", "/FMGServerManagement/profiler", "/Lua", "/mod_storage/fmgservermanagement", "/Logs"]
    if sandbox:
        folders.append("/Server")
    wanted, listing = [], []
    for d in folders:
        listing.append(f"== {root}{d}")
        for a in sorted(listdir(sftp, root + d), key=lambda a: a.filename):
            if stat.S_ISDIR(a.st_mode):
                continue
            listing.append(f"{a.st_size:>12} {time.strftime('%Y-%m-%d %H:%M', time.localtime(a.st_mtime))} {a.filename}")
            n = a.filename.lower()
            if d == "/Server":   # settings: whatever their date
                pick = n.endswith(".ini") or n.endswith("_sandboxvars.lua")
            else:
                pick = a.st_mtime >= since and (
                    (d == "" and "console" in n and n.endswith(".txt"))
                    or d == "/FMGServerManagement/profiler"
                    or (d in ("/Lua", "/mod_storage/fmgservermanagement") and "profiler" in n)
                    or (d == "/Logs" and "debuglog-server" in n))
            if pick:
                wanted.append((root + d + "/" + a.filename, a))
    with open(os.path.join(out, "_remote_listing.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(listing))

    total = len(wanted)
    log(f"{total} files since {time.strftime('%Y-%m-%d %H:%M', time.localtime(since))}")
    for i, (remote, a) in enumerate(wanted, 1):
        name = remote[len(root) + 1:].replace("/", "__")
        log(f"[{i}/{total}] {remote} ({a.st_size // 1024} KB)")
        sftp.get(remote, os.path.join(out, name))
    sftp.close()
    client.close()
    log(f"Done -> {out}")


if __name__ == "__main__":
    main()
