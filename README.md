# Vibe coded, please read before use

# gg-update

An updater for **Muv-Luv Girls Garden X** (EroLabs) that downloads only what changed.

It compares every file of your install with the game's official zip and downloads only the
files that are missing or different, so an update costs a few hundred MB at most instead of
the whole 1.2 GB archive. It can also install the whole game into an empty folder.

- **No dependencies**: no Python and no unzip tool. Linux needs only standard tools, and
  Windows needs only what ships with it.
- **Always the current version**: the download link comes from the EroLabs API.
- **Safe**: every file is checked with CRC32, nothing is deleted, and `.neko` files are
  never overwritten.

> [!NOTE]
> This is an unofficial fan-made tool. It is not affiliated with or endorsed by EroLabs or
> the game's developers.

## Contents

- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Usage](#usage)
- [How it works](#how-it-works)
- [Full install](#full-install)
- [Automatic updates](#automatic-updates)
- [Configuration](#configuration)
- [Notes](#notes)

## Requirements

| Platform | Files | Needs |
|:---|:---|:---|
| Linux (any distro) | [`gg-update.sh`](gg-update.sh) | bash 4.2+, curl, gzip, coreutils, findutils, grep, sed |
| Windows 10 / 11 | [`win/gg-update.bat`](win/gg-update.bat) + [`win/gg-update.ps1`](win/gg-update.ps1) | nothing extra (built-in PowerShell 5.1) |

## Quick start

Put the script in the **game folder**: the folder that holds `muv_luv_girlsgarden_cl.exe`
(or `muv_luv_girlsgardenx_cl.exe`) and the `..._cl_Data` folder.

```text
Muv-Luv Girls Garden X/
├── muv_luv_girlsgarden_cl.exe
├── muv_luv_girlsgarden_cl_Data/
├── ...
├── gg-update.sh          ← Linux
├── gg-update.bat         ← Windows
└── gg-update.ps1         ← Windows
```

**Linux**

```sh
cp gg-update.sh "/path/to/Muv-Luv Girls Garden X/"
cd "/path/to/Muv-Luv Girls Garden X/"
chmod +x gg-update.sh
./gg-update.sh
```

This also works for a game installed in a Wine or Proton prefix: copy the script into the
game folder inside the prefix.

**Windows**

Copy both `gg-update.bat` and `gg-update.ps1` from [`win/`](win/) into the game folder, then
double-click `gg-update.bat`. The window stays open at the end so you can read the result.

> [!IMPORTANT]
> On Windows, `gg-update.bat` and `gg-update.ps1` must stay in the same folder: the `.bat`
> only starts the `.ps1` next to it.

## Usage

```text
./gg-update.sh [option]...      # Linux
gg-update.bat [option]...       # Windows
```

| Option | Effect |
|:---:|:---|
| *(none)* | Check, list the files to update, ask `[Y/n]`, then download |
| `-y` | Download without asking (for cron or Task Scheduler) |
| `-n` | Check only: list the files to update, download nothing |
| `-l` | List the files inside the game zip |
| `-h` | Show help |

`-y` and `-n` cannot be combined. On Windows the options are not case-sensitive.

### Example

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

The question shows the amount that is actually downloaded (compressed data), which is
smaller than the total size of the files. When everything is up to date, nothing is asked.

### Answers

| Question | Enter | `y` / `Y` | Anything else | No input (cron, `< /dev/null`) |
|:---|:---:|:---:|:---:|:---:|
| Update `[Y/n]` | yes | yes | no | no |
| Full install `[y/N]` | **no** | yes | no | no |

## How it works

1. **Find the download link.** The script asks the EroLabs API for the current zip URL.
   - If the API fails, it builds the URL from the `VERSION` variable in the script.
   - Each time the API works, the script writes the new version into its own `VERSION` line,
     so the fallback stays current.
2. **Read the zip's table of contents** with HTTP range requests. This takes a few hundred
   KB; the archive itself is not downloaded.
3. **Compare every file** in the zip with the local copy, by size and CRC32.
4. **Download only what is missing or different**, one file at a time, again with range
   requests.
   - Each file is checked against its CRC32.
   - It is written to a temporary file first and then moved into place, so an interrupted
     run never leaves a half-written game file.

### Rules

- **`.neko` files are never overwritten** once they exist (`StreamingAssets/bc.neko` and
  `rc.neko`). A missing `.neko` file is downloaded.
- **Files that are not in the zip are left alone.** The script never deletes anything.
- **Both folder names work.** The zip names the exe and the data folder
  `muv_luv_girlsgardenx_cl…`; some installs use `muv_luv_girlsgarden_cl…` without the `x`.
  The script keeps whichever names your install already uses.
- **Paths in the zip that would land outside the game folder are refused.**

## Full install

If there is no `..._cl_Data` folder next to the script, it offers to download the whole game:

```console
$ ./gg-update.sh
No muv_luv_girlsgarden(x)_cl_Data folder in /home/user/Games or MuvLuvGirlsGardenX.
Download the whole game (358 files, 1191.6 MB) into /home/user/Games/MuvLuvGirlsGardenX? [y/N]
```

- The default answer is **no**, since you may simply be in the wrong folder.
- **Where the game goes:**
  - If the script's folder holds nothing but the `gg-update.*` files, the game goes right
    into it.
  - Otherwise it goes into a `MuvLuvGirlsGardenX` subfolder, so your other files are not
    mixed with the game's.
- Later runs from the same place find the game in that subfolder and update it (they print
  `Game folder: …`), so there is no need to move the script.
- A full install uses the zip's own names (with `x`).
- `-n` shows where a full install would go and how much it would download.

> [!WARNING]
> `-y` does **not** answer the full-install question, so an unattended run never fills the
> wrong folder with the game. Run the script by hand once for a new install.

## Automatic updates

**Linux (cron)**: every day at 06:00.

```sh
0 6 * * * /path/to/game/gg-update.sh -y >> /path/to/game/gg-update.log 2>&1
```

**Windows (Task Scheduler)**: create a task with this action.

```text
Program:   powershell.exe
Arguments: -NoProfile -ExecutionPolicy Bypass -File "C:\Games\Muv-Luv Girls Garden X\gg-update.ps1" -y
```

> [!TIP]
> In Task Scheduler, call the `.ps1` directly, not the `.bat`. The `.bat` waits for a key
> press when it is started that way, so the task would never finish.

## Configuration

The settings are at the top of each script:

| Bash | PowerShell | Default | Meaning |
|:---|:---|:---|:---|
| `GAME_ID` | `$GameId` | `283` | Game ID in the EroLabs API |
| `VERSION` | `$Version` | *(updated automatically)* | Fallback version, used only when the API fails |
| `BASE_URL` | `$BaseUrl` | `https://stat-r.nwmtfw.com/exe` | Where the zip is hosted, used to build the fallback URL |
| `SUB` | `$Sub` | `MuvLuvGirlsGardenX` | Subfolder name for a full install |

## Notes

> [!CAUTION]
> **Close the game before updating.** On Windows, the exe and DLLs of a running game are
> locked and cannot be replaced. If a run stops halfway, run it again: files that are already
> updated are skipped.

- Every run reads all game files (about 1.5 GB) to compute their CRC32. This takes a few
  seconds on an SSD.
- The exit code is `0` on success, when nothing needed updating and when you cancel, and `1`
  on an error.
- ZIP64 archives and encrypted zip entries are not supported. The game's zip uses neither.
