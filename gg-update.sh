#!/usr/bin/env bash
# gg-update: keep a Muv-Luv Girls Garden X (EroLabs) install up to date by downloading only the
# missing or changed files from the game's zip. Needs only bash, curl, gzip and coreutils.
# Run with -h for usage and options.
set -euo pipefail
shopt -s lastpipe                     # lets `... | load` fill Z in this shell
cd "$(dirname "$0")"

GAME_ID=283                           # Muv-Luv Girls Garden X on EroLabs
VERSION="1208_3_1"                    # fallback only: used when the API fails; updated automatically
BASE_URL="https://stat-r.nwmtfw.com/exe"
SUB=MuvLuvGirlsGardenX                # a full install goes here when the script's folder holds other files

die() { echo "Error: $*" >&2; exit 1; }

usage() {
  cat <<EOF
gg-update: keep a Muv-Luv Girls Garden X (EroLabs) install up to date.

Put this script in the game folder, next to the muv_luv_girlsgarden(x)_cl_Data folder.
It gets the current download link from the EroLabs API, compares every file of the game zip
with the local copy (size and CRC32), and downloads only the files that are missing or
different. Existing .neko files are never overwritten. Files not in the zip are left alone.
If there is no _Data folder next to the script, it offers to download the whole game
(asked separately, default no; -y does not skip that question): into the script's folder
if that holds nothing but the script, otherwise into a $SUB subfolder.
Later runs from the same place find the game in that subfolder and update it.

Usage: ${0##*/} [option]...
  (none)  check, list the files to update, ask [Y/n], then download
  -y      download without asking (e.g. for cron)
  -n      check only: list the files to update, download nothing
  -l      list the files inside the game zip
  -h      show this help
EOF
}

LIST=0 YES=0 DRY=0
for a in "$@"; do
  case $a in
    -l) LIST=1 ;;
    -y) YES=1 ;;
    -n) DRY=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $a (see -h)" ;;
  esac
done
(( YES && DRY )) && die "-y and -n cannot be used together"

# Ask the EroLabs API for the current download link; fall back to VERSION if that fails.
URL=$(curl -fsS --max-time 20 -X POST https://www.ero-labs.com/api/getSingleHGame -d "lang=en&id=$GAME_ID" \
  | grep -o '"windows_url":"[^"]*"' | head -n 1 | cut -d '"' -f 4 | sed 's|\\/|/|g') || URL=""
if [[ "$URL" != http* ]]; then
  echo "API failed, using VERSION=$VERSION" >&2
  URL="${BASE_URL}/${VERSION}_MuvLuvGirlsGardenX.zip"
else
  # Save the API's version as the new fallback, but only if it is plain text and the
  # fallback would rebuild exactly the same link: this writes server data into the script.
  v=${URL##*/}; v=${v%_MuvLuvGirlsGardenX.zip}
  if [[ $v != "$VERSION" ]]; then
    if [[ $v =~ ^[A-Za-z0-9_.-]+$ && $URL == "${BASE_URL}/${v}_MuvLuvGirlsGardenX.zip" ]]; then
      # sed -i writes a new file, so this running copy of the script is not disturbed.
      if sed -i "s/^VERSION=\"[^\"]*\"/VERSION=\"$v\"/" "$(basename "$0")"; then
        echo "VERSION updated: $VERSION -> $v"
      else
        echo "Warning: could not update VERSION in $0" >&2
      fi
    else
      echo "Note: API link does not match BASE_URL/<version>_MuvLuvGirlsGardenX.zip, VERSION left as $VERSION" >&2
    fi
  fi
fi
echo "URL: $URL"

# Print bytes START-END of the zip (or -N: the last N bytes). --max-filesize stops a server
# that ignores the range from sending the whole archive.
fetch() {
  local max
  if [[ $1 == -* ]]; then max=${1#-}; else max=$(( ${1#*-} - ${1%-*} + 1 )); fi
  curl -fsS --max-filesize "$max" -r "$1" "$URL"
}
# Load stdin into array Z, one decimal byte per element.
load() { mapfile -t Z < <(od -An -v -tu1 -w1 | tr -d ' '); }
# Little-endian unsigned int of $2 bytes at offset $1 of Z, into R.
le() { R=0; local i; for ((i = $2 - 1; i >= 0; i--)); do R=$(( R << 8 | Z[$1 + i] )); done; }
# Write $1 as 4 little-endian bytes.
le32() { local h; printf -v h '\\x%02x' $(($1 & 255)) $(($1 >> 8 & 255)) $(($1 >> 16 & 255)) $(($1 >> 24 & 255)); printf "$h"; }
# CRC32 of file $1: cksum -a crc32b (coreutils 9.6+) is fast; otherwise read it from the trailer gzip writes.
if cksum -a crc32b < /dev/null > /dev/null 2>&1; then
  crc32() { local o; o=$(cksum -a crc32b < "$1"); echo "${o%% *}"; }
else
  crc32() { local b; b=($(gzip -1 -c < "$1" | tail -c 8 | od -An -tu1 -N4)); echo $(( b[0] | b[1] << 8 | b[2] << 16 | b[3] << 24 )); }
fi
# Size in bytes $1 as KB or MB.
human() {
  local t=$(( ($1 * 10 + 524288) / 1048576 ))   # tenths of a MB, rounded
  if (( $1 >= 1048576 )); then printf '%d.%d MB' $((t / 10)) $((t % 10)); else printf '%d KB' $((($1 + 1023) / 1024)); fi
}
# Ask question $1; Enter means default $2 (y or n). Returns 0 for yes.
# No input at all (e.g. run from cron) counts as no.
ask() {
  local ans
  if ! read -r -p "$1 " ans && [[ -z $ans ]]; then return 1; fi
  [[ -n $ans ]] || ans=$2
  [[ $ans == [yY] ]]
}

# Read the zip's central directory (its table of contents) from the end of the archive.
fetch -65558 | load
for ((p = ${#Z[@]} - 22; p >= 0; p--)); do le $p 4; (( R == 0x06054b50 )) && break; done
(( p >= 0 )) || die "end of zip not found"
le $((p + 12)) 4; cd_size=$R; le $((p + 16)) 4; cd_off=$R
(( cd_size != 0xFFFFFFFF && cd_off != 0xFFFFFFFF )) || die "ZIP64 archives are not supported"
fetch "$cd_off-$((cd_off + cd_size - 1))" | load

declare -A FLAGS METHOD CRC CSIZE USIZE OFF
NAMES=()
for ((p = 0; p + 46 <= ${#Z[@]}; p += 46 + n + e + c)); do
  le $p 4; (( R == 0x02014b50 )) || break
  le $((p + 28)) 2; n=$R; le $((p + 30)) 2; e=$R; le $((p + 32)) 2; c=$R
  printf -v hex '\\x%02x' "${Z[@]:p+46:n}"; printf -v name "$hex"
  NAMES+=("$name")
  le $((p + 8)) 2; FLAGS[$name]=$R;  le $((p + 10)) 2; METHOD[$name]=$R
  le $((p + 16)) 4; CRC[$name]=$R;   le $((p + 20)) 4; CSIZE[$name]=$R
  le $((p + 24)) 4; USIZE[$name]=$R; le $((p + 42)) 4; OFF[$name]=$R
done

if (( LIST )); then
  for name in "${NAMES[@]}"; do printf '%12d  %s\n' "${USIZE[$name]}" "$name"; done
  exit 0
fi

# The zip names the exe and _Data folder with an "x"; some installs use the names without "x".
X=muv_luv_girlsgardenx_cl
# Set LOCAL to the names the install in folder $1 uses; fail if it has no _Data folder.
detect() {
  if [[ -d $1/muv_luv_girlsgarden_cl_Data ]]; then LOCAL=muv_luv_girlsgarden_cl
  elif [[ -d $1/${X}_Data ]]; then LOCAL=$X
  else return 1; fi
}
FULL=0
if detect .; then :
elif detect "$SUB"; then cd "$SUB"; echo "Game folder: $PWD"
else
  # No game here: offer a full install, default no, since this may simply be the wrong folder.
  # -y does not answer this question, so an unattended run never fills a wrong folder.
  LOCAL=$X FULL=1 all=0 size=0
  for m in "${NAMES[@]}"; do
    [[ $m == *'\' || $m == */ ]] && continue
    c=${CSIZE[$m]}; all=$((all + 1)); size=$((size + c))
  done
  # Install right here only if the folder holds nothing but this script; otherwise use a subfolder.
  dest=$PWD
  [[ -z $(find . -mindepth 1 -maxdepth 1 ! -name 'gg-update.*' ! -name '.gg-update-tmp.*' | head -n 1) ]] || dest=$PWD/$SUB
  echo "No muv_luv_girlsgarden(x)_cl_Data folder in $PWD or $SUB."
  if (( DRY )); then echo "Dry run (-n): a full install would download $all files ($(human "$size")) into $dest."; exit 0; fi
  ask "Download the whole game ($all files, $(human "$size")) into $dest? [y/N]" n \
    || { echo "Cancelled, nothing changed."; exit 0; }
  mkdir -p "$dest"; cd "$dest"
fi

# Download zip entry $1 to file $2.
download() {
  local m=$1 out=$2 flags=${FLAGS[$1]} method=${METHOD[$1]} crc=${CRC[$1]} csize=${CSIZE[$1]} usize=${USIZE[$1]} off=${OFF[$1]}
  (( !(flags & 1) )) || die "encrypted: $m"
  (( csize != 0xFFFFFFFF && usize != 0xFFFFFFFF && off != 0xFFFFFFFF )) || die "ZIP64 entry not supported: $m"
  # The data starts after the entry's local header, whose name/extra lengths can differ from the directory's.
  fetch "$off-$((off + 29))" | load
  le 0 4; (( R == 0x04034b50 )) || die "bad local header: $m"
  le 26 2; start=$(( off + 30 + R )); le 28 2; start=$(( start + R ))
  range="$start-$((start + csize - 1))"
  case $method in
    # Deflate: wrap the raw data as a gzip stream; gzip then checks the CRC and size itself.
    8) { printf '\x1f\x8b\x08\0\0\0\0\0\0\xff'; fetch "$range"; le32 "$crc"; le32 "$usize"; } | gzip -dc > "$tmp/out" ;;
    0) if (( csize )); then fetch "$range"; fi > "$tmp/out"
       (( $(crc32 "$tmp/out") == crc )) || die "CRC mismatch: $m" ;;
    *) die "unsupported compression method $method: $m" ;;
  esac
  mkdir -p "$(dirname "$out")"
  mv -f "$tmp/out" "$out"
}

# Pass 1: find the files that are missing or differ, without changing anything.
total=0 same=0 kept=0 dl=0
todo_m=() todo_out=() lines=()
for m in "${NAMES[@]}"; do
  [[ $m != *'\' && $m != */ ]] || continue   # skip folder entries
  rel=${m//\\//}
  # The exe and _Data folder must keep the install's own names (with or without "x").
  [[ $rel == "$X"[._]* ]] && rel=$LOCAL${rel#"$X"}
  # Zip names come from the server: refuse anything that would land outside the game folder.
  [[ -n $rel && $rel != /* && /$rel/ != */../* && /$rel/ != */./* && $rel != *//* ]] || die "unsafe path in zip: $m"
  out=$rel; total=$((total + 1))
  if [[ $rel == *.neko && -e $out ]]; then kept=$((kept + 1)); continue; fi
  usize=${USIZE[$m]} crc=${CRC[$m]} csize=${CSIZE[$m]}   # plain copies: keys with \ are unsafe inside (( ))
  if [[ -f $out ]] && (( $(wc -c < "$out") == usize )) && (( $(crc32 "$out") == crc )); then
    same=$((same + 1)); continue
  fi
  if [[ -e $out ]]; then why=changed; else why=new; fi
  todo_m+=("$m"); todo_out+=("$out"); dl=$((dl + csize))
  lines+=("$(printf '  %-7s  %10s  %s' "$why" "$(human "$usize")" "$out")")
done
echo "Checked $total files in the game folder: ${#todo_m[@]} to update, $same up to date, $kept .neko kept."
(( ${#todo_m[@]} )) || exit 0

# Pass 2: list, then (unless -n) ask and download. A full install was already confirmed above.
(( FULL )) || printf '%s\n' "${lines[@]}"
if (( DRY )); then echo "Dry run (-n): nothing downloaded."; exit 0; fi
if (( FULL || YES )); then
  echo "Downloading $(human "$dl")..."
else
  ask "Download $(human "$dl") and overwrite these ${#todo_m[@]} files? [Y/n]" y \
    || { echo "Cancelled, nothing changed."; exit 0; }
fi

# Temp folder in the game folder: same disk as the targets (mv is a rename) and not in RAM like a tmpfs /tmp.
tmp=$(mktemp -d ./.gg-update-tmp.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
for i in "${!todo_m[@]}"; do
  download "${todo_m[i]}" "${todo_out[i]}"
  echo "Saved: ${todo_out[i]}"
done
echo "Done: ${#todo_m[@]} files updated."
