# gg-update: keep a Muv-Luv Girls Garden X (EroLabs) install up to date by downloading only the
# missing or changed files from the game's zip. Uses only what ships with Windows 10+.
# Run with -h for usage and options.
param([switch]$l, [switch]$y, [switch]$n, [Alias('help')][switch]$h)
$ErrorActionPreference = 'Stop'
trap { Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }

if ($h) {
    Write-Host @"
gg-update: keep a Muv-Luv Girls Garden X (EroLabs) install up to date.

Put this script in the game folder, next to the muv_luv_girlsgarden(x)_cl_Data folder.
It gets the current download link from the EroLabs API, compares every file of the game zip
with the local copy (size and CRC32), and downloads only the files that are missing or
different. Existing .neko files are never overwritten. Files not in the zip are left alone.
If there is no _Data folder next to the script, it offers to download the whole game
(asked separately, default no; -y does not skip that question): into the script's folder
if that holds nothing but the script, otherwise into a MuvLuvGirlsGardenX subfolder.
Later runs from the same place find the game in that subfolder and update it.

Usage: gg-update.bat [option]...   (or gg-update.ps1 [option]...)
  (none)  check, list the files to update, ask [Y/n], then download
  -y      download without asking (e.g. for Task Scheduler)
  -n      check only: list the files to update, download nothing
  -l      list the files inside the game zip
  -h      show this help
"@
    exit 0
}
# Without [CmdletBinding()] unknown options land in $args instead of failing, so check them here.
if ($args) { throw "unknown option: $args (see -h)" }
if ($y -and $n) { throw '-y and -n cannot be used together' }
Set-Location -LiteralPath $PSScriptRoot
# Windows PowerShell 5.1 may not enable TLS 1.2 by default.
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$GameId = 283                         # Muv-Luv Girls Garden X on EroLabs
$Version = '1208_3_1'                 # fallback only: used when the API fails; updated automatically
$BaseUrl = 'https://stat-r.nwmtfw.com/exe'
$Sub = 'MuvLuvGirlsGardenX'           # a full install goes here when the script's folder holds other files

# CRC32 as used by zip, compiled from C# because a PowerShell loop would take minutes on large files.
Add-Type -TypeDefinition @'
public static class ZipCrc32 {
    static readonly uint[] T = Make();
    static uint[] Make() {
        var t = new uint[256];
        for (uint i = 0; i < 256; i++) { uint c = i; for (int k = 0; k < 8; k++) c = (c & 1) != 0 ? 0xEDB88320u ^ (c >> 1) : c >> 1; t[i] = c; }
        return t;
    }
    public static uint OfFile(string path) {
        uint r = 0xFFFFFFFFu; var buf = new byte[1 << 20]; int n;
        using (var f = System.IO.File.OpenRead(path))
            while ((n = f.Read(buf, 0, buf.Length)) > 0)
                for (int i = 0; i < n; i++) r = T[(r ^ buf[i]) & 0xFF] ^ (r >> 8);
        return ~r;
    }
}
'@

# Ask the EroLabs API for the current download link; fall back to $Version if that fails.
$Url = $null
try {
    $Url = (Invoke-RestMethod -Method Post -Uri 'https://www.ero-labs.com/api/getSingleHGame' -Body @{ lang = 'en'; id = $GameId } -TimeoutSec 20).data[0].windows_url
} catch {}
if ("$Url" -notlike 'http*') {
    Write-Host "API failed, using VERSION=$Version"
    $Url = "$BaseUrl/${Version}_MuvLuvGirlsGardenX.zip"
} else {
    # Save the API's version as the new fallback, but only if it is plain text and the
    # fallback would rebuild exactly the same link: this writes server data into the script.
    $v = ($Url -split '/')[-1] -replace '_MuvLuvGirlsGardenX\.zip$', ''
    if ($v -cne $Version) {
        if ($v -cmatch '^[A-Za-z0-9_.-]+$' -and $Url -ceq "$BaseUrl/${v}_MuvLuvGirlsGardenX.zip") {
            try {
                # PowerShell has already parsed this file, so rewriting it does not affect this run.
                $src = [IO.File]::ReadAllText($PSCommandPath)
                $new = ([regex]'(?m)^\$Version = ''[^'']*''').Replace($src, "`$`$Version = '$v'", 1)   # $$ = a literal $ in a .NET replacement
                if ($new -ceq $src) { throw 'the $Version line was not found' }
                [IO.File]::WriteAllText($PSCommandPath, $new, (New-Object Text.UTF8Encoding $false))
                Write-Host "VERSION updated: $Version -> $v"
            } catch {
                Write-Host "Warning: could not update VERSION in ${PSCommandPath}: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        } else {
            Write-Host "Note: API link does not match BaseUrl/<version>_MuvLuvGirlsGardenX.zip, VERSION left as $Version"
        }
    }
}
Write-Host "URL: $Url"

# Open bytes $From..$To of the zip ($To = -1 with a negative $From: the last -$From bytes).
function Open-Range([long]$From, [long]$To = -1) {
    $req = [Net.HttpWebRequest]::Create($Url)
    if ($To -lt 0) { $req.AddRange($From) } else { $req.AddRange($From, $To) }
    $resp = $req.GetResponse()
    # A server that ignores the range would send the whole archive.
    if ([int]$resp.StatusCode -ne 206) { $resp.Close(); throw 'Server ignored the byte range request.' }
    $resp
}
function Get-Range([long]$From, [long]$To = -1) {
    $resp = Open-Range $From $To
    try { $ms = New-Object IO.MemoryStream; $resp.GetResponseStream().CopyTo($ms); , $ms.ToArray() } finally { $resp.Close() }
}
function U16($b, $i) { [BitConverter]::ToUInt16($b, $i) }
function U32($b, $i) { [BitConverter]::ToUInt32($b, $i) }

# Read the zip's central directory (its table of contents) from the end of the archive.
$t = Get-Range -65558
for ($p = $t.Length - 22; $p -ge 0 -and (U32 $t $p) -ne 0x06054b50; $p--) {}
if ($p -lt 0) { throw 'End of zip not found.' }
$cdSize = U32 $t ($p + 12); $cdOff = U32 $t ($p + 16)
if ($cdSize -eq [uint32]::MaxValue -or $cdOff -eq [uint32]::MaxValue) { throw 'ZIP64 archives are not supported.' }
$cd = Get-Range $cdOff ($cdOff + $cdSize - 1)

$Entries = [ordered]@{}
for ($p = 0; $p + 46 -le $cd.Length -and (U32 $cd $p) -eq 0x02014b50; $p += 46 + $nLen + $eLen + $cLen) {
    $nLen = U16 $cd ($p + 28); $eLen = U16 $cd ($p + 30); $cLen = U16 $cd ($p + 32)
    $Entries[[Text.Encoding]::UTF8.GetString($cd, $p + 46, $nLen)] = [pscustomobject]@{
        Flags = U16 $cd ($p + 8); Method = U16 $cd ($p + 10); Crc = U32 $cd ($p + 16)
        CSize = U32 $cd ($p + 20); USize = U32 $cd ($p + 24); Offset = U32 $cd ($p + 42)
    }
}

if ($l) {
    foreach ($k in $Entries.Keys) { '{0,12}  {1}' -f $Entries[$k].USize, $k }
    exit 0
}

# Size in bytes as KB or MB.
function Format-Size([long]$b) { if ($b -ge 1MB) { '{0:0.0} MB' -f ($b / 1MB) } else { '{0} KB' -f [math]::Ceiling($b / 1KB) } }
# Ask question $q; Enter means default $default ('y' or 'n'). Returns $true for yes.
# No input at all (e.g. input redirected from NUL) counts as no.
function Confirm-Answer($q, $default) {
    Write-Host -NoNewline "$q "
    $a = [Console]::In.ReadLine()   # $null when there is no input at all; '' when Enter is pressed
    if ($null -eq $a) { return $false }
    $a = $a.Trim(); if ($a -eq '') { $a = $default }
    $a -match '^[yY]$'
}

# The zip names the exe and _Data folder with an "x"; some installs use the names without "x".
$X = 'muv_luv_girlsgardenx_cl'
# The names the install in folder $dir uses, or nothing if it has no _Data folder.
function Get-LocalName($dir) {
    if (Test-Path -LiteralPath (Join-Path $dir 'muv_luv_girlsgarden_cl_Data') -PathType Container) { 'muv_luv_girlsgarden_cl' }
    elseif (Test-Path -LiteralPath (Join-Path $dir "${X}_Data") -PathType Container) { $X }
}
$full = $false
$GameDir = $PSScriptRoot
$LocalName = Get-LocalName $GameDir
if (-not $LocalName -and ($LocalName = Get-LocalName (Join-Path $PSScriptRoot $Sub))) {
    $GameDir = Join-Path $PSScriptRoot $Sub; Write-Host "Game folder: $GameDir"
}
if (-not $LocalName) {
    # No game here: offer a full install, default no, since this may simply be the wrong folder.
    # -y does not answer this question, so an unattended run never fills a wrong folder.
    $LocalName = $X; $full = $true
    $files = @($Entries.Keys | Where-Object { -not ($_.EndsWith('\') -or $_.EndsWith('/')) })
    [long]$size = 0; foreach ($k in $files) { $size += $Entries[$k].CSize }
    # Install right here only if the folder holds nothing but this script; otherwise use a subfolder.
    if (Get-ChildItem -LiteralPath $PSScriptRoot -Force | Where-Object { $_.Name -notlike 'gg-update.*' }) { $GameDir = Join-Path $PSScriptRoot $Sub }
    Write-Host "No muv_luv_girlsgarden(x)_cl_Data folder in $PSScriptRoot or $Sub."
    if ($n) { Write-Host "Dry run (-n): a full install would download $($files.Count) files ($(Format-Size $size)) into $GameDir."; exit 0 }
    if (-not (Confirm-Answer "Download the whole game ($($files.Count) files, $(Format-Size $size)) into ${GameDir}? [y/N]" 'n')) {
        Write-Host 'Cancelled, nothing changed.'; exit 0
    }
}

# Download zip entry $z (named $m) to the full path $out.
function Save-Entry($m, $z, $out) {
    if ($z.Flags -band 1) { throw "Encrypted: $m" }
    if ($z.Method -ne 0 -and $z.Method -ne 8) { throw "Unsupported compression method $($z.Method): $m" }
    if ($z.CSize -eq [uint32]::MaxValue -or $z.USize -eq [uint32]::MaxValue -or $z.Offset -eq [uint32]::MaxValue) { throw "ZIP64 entry not supported: $m" }
    # The data starts after the entry's local header, whose name/extra lengths can differ from the directory's.
    $lh = Get-Range $z.Offset ($z.Offset + 29)
    if ((U32 $lh 0) -ne 0x04034b50) { throw "Bad local header: $m" }
    $start = [long]$z.Offset + 30 + (U16 $lh 26) + (U16 $lh 28)
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out))
    $part = "$out.part"
    try {
        $fs = [IO.File]::Create($part)
        try {
            if ($z.CSize -gt 0) {
                $resp = Open-Range $start ($start + $z.CSize - 1)
                try {
                    $s = $resp.GetResponseStream()
                    if ($z.Method -eq 8) { $s = New-Object IO.Compression.DeflateStream($s, [IO.Compression.CompressionMode]::Decompress) }
                    $s.CopyTo($fs)
                } finally { $resp.Close() }
            }
        } finally { $fs.Close() }
        if ([ZipCrc32]::OfFile($part) -ne $z.Crc) { throw "CRC mismatch after download: $m" }
        Move-Item -LiteralPath $part -Destination $out -Force
    } catch {
        Remove-Item -LiteralPath $part -ErrorAction SilentlyContinue
        throw
    }
}

# Pass 1: find the files that are missing or differ, without changing anything.
$total = 0; $same = 0; $kept = 0; [long]$dl = 0
$todo = New-Object Collections.ArrayList
foreach ($m in $Entries.Keys) {
    if ($m.EndsWith('\') -or $m.EndsWith('/')) { continue }   # skip folder entries
    $rel = $m.Replace('/', '\')
    # The exe and _Data folder must keep the install's own names (with or without "x").
    if ($rel -cmatch "^$X[._]") { $rel = $LocalName + $rel.Substring($X.Length) }
    # Zip names come from the server: refuse anything that would land outside the game folder.
    if ($rel.StartsWith('\') -or $rel.Contains(':') -or ($rel.Split('\') | Where-Object { $_ -in '', '.', '..' })) { throw "Unsafe path in zip: $m" }
    $z = $Entries[$m]
    $out = Join-Path $GameDir $rel   # .NET calls need full paths
    $total++
    $exists = Test-Path -LiteralPath $out -PathType Leaf
    if ($exists -and $rel.EndsWith('.neko')) { $kept++; continue }
    if ($exists -and (Get-Item -LiteralPath $out).Length -eq $z.USize -and [ZipCrc32]::OfFile($out) -eq $z.Crc) { $same++; continue }
    [void]$todo.Add([pscustomobject]@{ Name = $m; Entry = $z; Out = $out; Rel = $rel; Why = $(if ($exists) { 'changed' } else { 'new' }) })
    $dl += $z.CSize
}
Write-Host "Checked $total files in the game folder: $($todo.Count) to update, $same up to date, $kept .neko kept."
if ($todo.Count -eq 0) { exit 0 }

# Pass 2: list, then (unless -n) ask and download. A full install was already confirmed above.
if (-not $full) { foreach ($t in $todo) { Write-Host ('  {0,-7}  {1,10}  {2}' -f $t.Why, (Format-Size $t.Entry.USize), $t.Rel) } }
if ($n) { Write-Host 'Dry run (-n): nothing downloaded.'; exit 0 }
if ($full -or $y) {
    Write-Host "Downloading $(Format-Size $dl)..."
} elseif (-not (Confirm-Answer "Download $(Format-Size $dl) and overwrite these $($todo.Count) files? [Y/n]" 'y')) {
    Write-Host 'Cancelled, nothing changed.'; exit 0
}
foreach ($t in $todo) {
    Save-Entry $t.Name $t.Entry $t.Out
    Write-Host "Saved: $($t.Rel)"
}
Write-Host "Done: $($todo.Count) files updated."

