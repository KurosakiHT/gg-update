# gg-update

> [!WARNING]
> Vibe coded, please read before use.

Updates a **Muv-Luv Girls Garden X** (EroLabs) install by downloading only the files that are
missing or changed, instead of the whole 1.2 GB zip. It can also install the game from scratch.
Unofficial fan tool, not affiliated with EroLabs.

## Requirements

- **Linux**: [`gg-update.sh`](gg-update.sh). Needs bash 4.2+, curl, gzip, coreutils, findutils,
  grep and sed. Also works for installs in a Wine or Proton prefix.
- **Windows 10 / 11**: [`win/gg-update.bat`](win/gg-update.bat) and
  [`win/gg-update.ps1`](win/gg-update.ps1). Nothing extra is needed; keep both files together.

## Usage

Put the script in the game folder, next to the `muv_luv_girlsgarden(x)_cl_Data` folder, and run it:

```sh
./gg-update.sh [option]     # Linux
gg-update.bat [option]      # Windows, or double-click it
```

| Option | Effect |
|:---:|:---|
| *(none)* | Check, list the files to update, ask `[Y/n]`, then download |
| `-y` | Download without asking |
| `-n` | Check only, download nothing |
| `-l` | List the files in the game zip |
| `-h` | Show help |

```console
$ ./gg-update.sh
URL: https://stat-r.nwmtfw.com/exe/1208_3_1_MuvLuvGirlsGardenX.zip
Checked 358 files in the game folder: 2 to update, 354 up to date, 2 .neko kept.
  changed      224 KB  baselib.dll
  new        135.6 MB  GameAssembly.dll
Download 43.7 MB and overwrite these 2 files? [Y/n]
Saved: baselib.dll
Saved: GameAssembly.dll
Done: 2 files updated.
```

## How it works

- **Download link**: the zip URL comes from the EroLabs API. If the API fails, the script uses
  the `VERSION` fallback in the script, which updates itself whenever the API works.
- **What is downloaded**: only the zip's table of contents and the files that need updating,
  using HTTP range requests.
- **Checks**: files are compared by size and CRC32. A downloaded file replaces the old one only
  after it passes its CRC check.
- **What is kept**: existing `.neko` files are never overwritten, and files that are not in the
  zip are never touched.
- **Folder names**: installs with or without the `x` in `muv_luv_girlsgarden(x)_cl` both work,
  and the script keeps your names.

## Full install

If there is no `_Data` folder next to the script, it offers to download the whole game. The
default answer is **no**.

- **Where it goes**: into the script's folder if that holds only the `gg-update.*` files,
  otherwise into a `MuvLuvGirlsGardenX` subfolder.
- **Later runs** from the same place find the game in that subfolder and update it.

> [!IMPORTANT]
> `-y` does not answer this question, so an unattended run never fills the wrong folder.

## Automatic updates

Linux (cron), every day at 06:00:

```sh
0 6 * * * /path/to/game/gg-update.sh -y >> /path/to/game/gg-update.log 2>&1
```

Windows (Task Scheduler): run `powershell.exe` with these arguments. Call the `.ps1`
directly, because the `.bat` waits for a key press.

```text
-NoProfile -ExecutionPolicy Bypass -File "C:\path\to\game\gg-update.ps1" -y
```

## Notes

> [!CAUTION]
> Close the game before updating: Windows locks the files of a running game. If a run stops
> halfway, run it again.

- **Settings** (`GAME_ID`, `VERSION`, `BASE_URL`, `SUB`) are at the top of each script.
- **Exit code**: `0` on success, when there is nothing to do and when you cancel; `1` on an
  error.

## Credits

- [MagisterX/GG_Auto-Updater](https://github.com/MagisterX/GG_Auto-Updater) for the idea of
  getting the download link from the EroLabs API and downloading with plain curl.

## License

[AGPL-3.0](LICENSE)
