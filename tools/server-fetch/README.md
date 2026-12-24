# Server profiler download

`fetch_profiler.py` downloads the server profiler's files from the game server over SFTP, **read-only** (it only lists
and downloads). Then analyse the `.jfr` files with the scripts in `../jfr` (server main thread name: `main`).

- Needs Python 3 with `paramiko` (`py -m pip install paramiko`).
- Host, port and username are remembered in `%USERPROFILE%\.thunderdome\sftp.json`, outside the repo.
  The password is typed into a pop-up on every run and never stored or printed.

```
py fetch_profiler.py                              files changed since today 00:00 (local time)
py fetch_profiler.py "2026-12-23 20:55"           files changed since that local time
py fetch_profiler.py --sandbox "2026-12-23 21:30" also Server/*.ini and *_SandboxVars.lua (any date)
py fetch_profiler.py --out D:\some\folder ...     download folder (default %USERPROFILE%\fmg-profiler-downloads)
```

It picks: the console text files, `FMGServerManagement/profiler/*.jfr`, the Lua profiler files (`Lua/` on 42.22,
`mod_storage/fmgservermanagement/` on 42.23) and `Logs/*DebugLog-server*.txt`, plus `_remote_listing.txt` of those folders.
The Java recording writes a file every 30 minutes and at shutdown, so a run shows up at the next half hour.
Never commit the downloads.
