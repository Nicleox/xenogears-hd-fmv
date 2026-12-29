<#
.SYNOPSIS
    Xenogears HD FMV: the game's movies upscaled x4 by AI on your graphics card, made from your own discs,
    for Xenogears HD by Vermili0n (https://github.com/Vermili0n/xenogears-hd).

.DESCRIPTION
    1. Finds your Xenogears (USA) disc images (BIN/CUE) in the Games folder of Xenogears HD.
    2. Decodes each movie of the discs with jPSXdec (320 x 224, 15 frames per second).
    3. Upscales every scene x4 with Real-ESRGAN on the graphics card, with the model chosen for it in plan\scenes.json:
       realesr-animevideov3 for the drawn (anime) scenes, realesrgan-x4plus for the 3D scenes, logos and credits.
    4. Encodes each movie as Ogg Theora at 15 frames per second (what the game's Godot engine plays) and puts it in
       <Xenogears HD>\movies\usa.disc1\NN.ogv (and usa.disc2), also linked as usa.disc1.patched for patched discs
       and as usa.undub.disc1 / usa.undub.disc1.patched for the undub (Xenogears HD 1.9 and later).
    The game holds the video to its own movie frame and keeps its own sound. No part of the game is in this repository:
    everything is made from your disc, on your PC.

.EXAMPLE
    .\Convert-Movies.ps1 -GameDir "D:\Games\XenogearsHD"
.EXAMPLE
    .\Convert-Movies.ps1 -Only 1:13,1:16      # only the opening and the title movie of disc 1
#>
[CmdletBinding()]
param(
    # The Xenogears HD folder (the one with Play.cmd). By default: this folder's parent, this folder, or asked.
    [string]$GameDir = '',
    # Disc images (.cue or .bin) to read. By default: the ones in <GameDir>\Games.
    [string[]]$Disc = @(),
    # Where the tools are downloaded (by default: tools\ next to this script).
    [string]$ToolsDir = '',
    # Where the frames are made (by default: work\ next to this script). Needs about 15 GB free while it runs.
    [string]$WorkDir = '',
    # Only these movies, as <disc>:<movie>, e.g. 1:13,2:00.
    [string[]]$Only = @(),
    # Real-ESRGAN's GPU: "auto" (the default: the dedicated card first) or its number (0, 1, ...).
    [string]$Gpu = 'auto',
    # Real-ESRGAN's tile size in pixels (32 or more; 0: its own choice). Smaller needs less graphics memory.
    [ValidateScript({ $_ -eq 0 -or $_ -ge 32 })][int]$Tile = 0,
    # Theora quality, 0 to 10.
    [ValidateRange(0, 10)][int]$Quality = 9,
    # Movies encoded at the same time (on the processor) while the graphics card goes on.
    [ValidateRange(1, 8)][int]$Encoders = 3,
    # Make again the movies already there.
    [switch]$Force,
    # Keep the frames in the work folder.
    [switch]$KeepWork
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$script:Fr = ((Get-UICulture).Name -like 'fr*') -or ((Get-Culture).Name -like 'fr*')
function T([string]$En, [string]$FrText) { if ($script:Fr) { return $FrText } return $En }

$Here = $PSScriptRoot
if (-not $ToolsDir) { $ToolsDir = Join-Path $Here 'tools' }
if (-not $WorkDir) { $WorkDir = Join-Path $Here 'work' }
New-Item -ItemType Directory -Path $ToolsDir, $WorkDir -Force | Out-Null
$LogFile = Join-Path $WorkDir 'log.txt'
function Say([string]$Msg, [string]$Color = 'Gray') {
    $text = '{0} {1}' -f (Get-Date -Format 'HH:mm:ss'), $Msg
    Write-Host $text -ForegroundColor $Color
    Add-Content -LiteralPath $LogFile -Value $text -Encoding UTF8
}
# External tools write notes on stderr: they must not stop the script (each step checks its own result).
function Invoke-Native([string]$Exe, [string[]]$ArgList) {
    $ErrorActionPreference = 'Continue'
    $lines = & $Exe @ArgList 2>&1 | ForEach-Object { "$_" }
    return [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($lines -join "`n") }
}

# ------------------------------------------------------------------ the game
if (-not $GameDir) {
    foreach ($c in @((Split-Path $Here -Parent), $Here, (Get-Location).Path)) {
        if ($c -and (Test-Path -LiteralPath (Join-Path $c 'Play.cmd'))) { $GameDir = $c; break }
    }
}
if (-not $GameDir -and [Environment]::UserInteractive) {
    $GameDir = (Read-Host (T 'Xenogears HD folder (the one with Play.cmd)' 'Dossier de Xenogears HD (celui qui contient Play.cmd)')).Trim('"', ' ')
}
if (-not $GameDir -or -not (Test-Path -LiteralPath (Join-Path $GameDir 'Play.cmd'))) {
    throw (T "Xenogears HD not found: give its folder with -GameDir (the folder with Play.cmd)." "Xenogears HD introuvable : indique son dossier avec -GameDir (celui qui contient Play.cmd).")
}
$GameDir = (Resolve-Path -LiteralPath $GameDir).Path
$MoviesDir = Join-Path $GameDir 'movies'
$Plan = Get-Content -LiteralPath (Join-Path $Here 'plan\scenes.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$Started = Get-Date
Say ("Xenogears HD FMV : " + (T "game in $GameDir" "jeu dans $GameDir")) 'Cyan'

# ------------------------------------------------------------------ tools (official downloads, SHA-256 checked)
$ToolList = @(
    [pscustomobject]@{ Name = 'jPSXdec 2.1'; Dir = 'jpsxdec'; File = 'jpsxdec_v2.1-beta\jpsxdec.jar'
        Url = 'https://github.com/m35/jpsxdec/releases/download/v2.1/jpsxdec_v2.1-beta.zip'
        Sha256 = 'e11787a2e05b6a4b6ee07972439e50da9e6798f0ca505e748f4969b3d91cd45b' },
    [pscustomobject]@{ Name = 'Real-ESRGAN ncnn Vulkan 20220424'; Dir = 'realesrgan'; File = 'realesrgan-ncnn-vulkan.exe'
        Url = 'https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/realesrgan-ncnn-vulkan-20220424-windows.zip'
        Sha256 = 'abc02804e17982a3be33675e4d471e91ea374e65b70167abc09e31acb412802d' },
    [pscustomobject]@{ Name = 'FFmpeg 9.1 (gyan.dev)'; Dir = 'ffmpeg'; File = 'ffmpeg-9.1-full_build-shared\bin\ffmpeg.exe'
        Url = 'https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-full_build-shared.zip'
        Sha256 = 'd010a19b78d5eae62dca8d4c7f195acd56dae8ed6fb85f72821edd9437da2898' }
)
function Install-Tool($Tool) {
    $dest = Join-Path $ToolsDir $Tool.Dir
    $target = Join-Path $dest $Tool.File
    if (Test-Path -LiteralPath $target) { return $target }
    $zip = Join-Path $ToolsDir ($Tool.Dir + '.zip')
    Say (T "Downloading $($Tool.Name)..." "Téléchargement de $($Tool.Name)...")
    Invoke-WebRequest -UseBasicParsing -Uri $Tool.Url -OutFile $zip -UserAgent 'xenogears-hd-fmv'
    $sum = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
    if ($sum -ne $Tool.Sha256) {
        Remove-Item -LiteralPath $zip -Force
        throw (T "$($Tool.Name): the download does not match its SHA-256 ($sum)." "$($Tool.Name) : le téléchargement ne correspond pas à son SHA-256 ($sum).")
    }
    # Unpacked beside the tool's folder, then moved into it: whatever else is already there (with -ToolsDir pointing at
    # a folder of your own tools) stays; only an item of the same name as one in the download is replaced.
    $unpack = Join-Path $ToolsDir ($Tool.Dir + '.new')
    if (Test-Path -LiteralPath $unpack) { Remove-Item -LiteralPath $unpack -Recurse -Force }
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unpack)
    Remove-Item -LiteralPath $zip -Force
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    foreach ($it in @(Get-ChildItem -LiteralPath $unpack -Force)) {
        $to = Join-Path $dest $it.Name
        if (Test-Path -LiteralPath $to) { Remove-Item -LiteralPath $to -Recurse -Force }
        Move-Item -LiteralPath $it.FullName -Destination $to
    }
    Remove-Item -LiteralPath $unpack -Recurse -Force
    if (-not (Test-Path -LiteralPath $target)) { throw "$($Tool.Name): $target ?" }
    Say (T "$($Tool.Name): ready (SHA-256 checked)" "$($Tool.Name) : prêt (SHA-256 vérifié)")
    return $target
}
$JavaExe = $null
$jc = Get-Command java -ErrorAction SilentlyContinue
if ($jc) { $JavaExe = $jc.Source } elseif ($env:JAVA_HOME -and (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME 'bin\java.exe'))) { $JavaExe = Join-Path $env:JAVA_HOME 'bin\java.exe' }
if (-not $JavaExe) { throw (T "jPSXdec needs Java 8 or newer: install it (for example from https://adoptium.net) and run this again." "jPSXdec a besoin de Java 8 ou plus récent : installe-le (par exemple depuis https://adoptium.net) puis relance.") }
$JpsxJar = Install-Tool $ToolList[0]
$EsrganExe = Install-Tool $ToolList[1]
$FfmpegExe = Install-Tool $ToolList[2]
$FfprobeExe = Join-Path (Split-Path $FfmpegExe -Parent) 'ffprobe.exe'
Set-Location -LiteralPath $WorkDir   # jPSXdec writes its own log in the current folder

function Get-FrameCount([string]$Video) {
    if (-not (Test-Path -LiteralPath $Video)) { return 0 }
    $r = Invoke-Native $FfprobeExe @('-v', 'error', '-count_packets', '-select_streams', 'v:0', '-show_entries', 'stream=nb_read_packets', '-of', 'csv=p=0', $Video)
    $num = 0; [void][int]::TryParse(($r.Out -split "`n")[0].Trim(), [ref]$num)
    return $num
}

# The MD5 of a picture's pixels. Not of the PNG file: Java 8 and Java 17 write the same picture as different files.
function Get-PixelMd5([string]$Png) {
    $r = Invoke-Native $FfmpegExe @('-v', 'error', '-i', $Png, '-pix_fmt', 'rgb24', '-f', 'md5', '-')
    if ($r.Out -match 'MD5=([0-9a-f]{32})') { return $Matches[1] }
    return ''
}

# ------------------------------------------------------------------ the graphics card
$script:GpuLogged = $false
$script:UseTile = $Tile       # smaller once the card has needed it
$script:No3D = $false         # true once the 3D model has given mostly empty pictures on this card
$script:Replaced = New-Object System.Collections.ArrayList
function Invoke-Upscale([string]$InDir, [string]$OutDir, [string]$Model, [int]$TileSize, [string]$Threads) {
    $a = @('-i', $InDir, '-o', $OutDir, '-n', $Model, '-s', '4', '-f', 'png', '-j', $Threads)
    if ($TileSize) { $a += @('-t', "$TileSize") }
    if ($Gpu -ne 'auto') { $a += @('-g', $Gpu) }
    $r = Invoke-Native $EsrganExe $a
    if (-not $script:GpuLogged) {
        # Real-ESRGAN lists the cards it sees, e.g. "[0 NVIDIA GeForce RTX 4090 Laptop GPU]  queueC=..."
        $cards = @($r.Out -split "`n" | ForEach-Object { if ($_ -match '^\[(\d+) (.+?)\]\s+queueC') { "$($Matches[1]) = $($Matches[2])" } } | Select-Object -Unique)
        # Windows can list a card a second time through Direct3D 12: not another card, and it can hang.
        $real = @($cards | Where-Object { $_ -notmatch '= Microsoft Direct3D12' })
        if ($real.Count) { $cards = $real }
        if ($cards.Count) { $script:GpuLogged = $true; Say (T "Graphics cards: $($cards -join ', ') (-Gpu $Gpu)" "Cartes graphiques : $($cards -join ', ') (-Gpu $Gpu)") }
    }
}
# The pictures of InDir that are missing or empty in OutDir. Some cards give plain black pictures with a model, without
# any error. A PNG of one colour is tiny, and a real picture x4 is always a bigger file than the picture it comes from.
function Get-EmptyCount([string]$InDir, [string]$OutDir) {
    $n = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $InDir -File)) {
        $u = New-Object IO.FileInfo (Join-Path $OutDir $f.Name)
        if (-not $u.Exists -or $u.Length -lt $f.Length / 2) { $n++ }
    }
    return $n
}

# ------------------------------------------------------------------ the discs
function Get-BinOfCue([string]$Cue) {
    foreach ($l in Get-Content -LiteralPath $Cue) {
        if ($l -match '^\s*FILE\s+"([^"]+)"' -or $l -match '^\s*FILE\s+(\S+)') { return (Join-Path (Split-Path $Cue -Parent) $Matches[1]) }
    }
    return $null
}
$Bins = New-Object System.Collections.ArrayList
$Sources = if ($Disc.Count) { @($Disc | ForEach-Object { Get-Item -LiteralPath $_ }) } else { @(Get-ChildItem -LiteralPath (Join-Path $GameDir 'Games') -File -ErrorAction SilentlyContinue) }
foreach ($s in @($Sources | Where-Object { $_.Extension -match '^\.cue$' })) { $b = Get-BinOfCue $s.FullName; if ($b -and (Test-Path -LiteralPath $b) -and -not $Bins.Contains($b)) { [void]$Bins.Add($b) } }
foreach ($s in @($Sources | Where-Object { $_.Extension -match '^\.bin$' })) { if (-not $Bins.Contains($s.FullName)) { [void]$Bins.Add($s.FullName) } }
foreach ($s in @($Sources | Where-Object { $_.Extension -match '^\.(chd|iso|img|pbp)$' })) {
    Say (T "$($s.Name): not read (only BIN/CUE; a CHD can be turned into BIN/CUE with chdman extractcd)." "$($s.Name) : non lu (BIN/CUE seulement ; un CHD se convertit en BIN/CUE avec chdman extractcd).") 'Yellow'
}
if (-not $Bins.Count) { throw (T "No BIN/CUE disc image found in $GameDir\Games." "Aucune image de disque BIN/CUE trouvée dans $GameDir\Games.") }

$Found = @{}
$k = 0
foreach ($bin in $Bins) {
    $k++
    $idx = Join-Path $WorkDir ("disc_{0}.idx" -f $k)
    Say (T "Reading the movies of $(Split-Path $bin -Leaf)..." "Lecture des vidéos de $(Split-Path $bin -Leaf)...")
    [void](Invoke-Native $JavaExe @('-jar', $JpsxJar, '-f', $bin, '-x', $idx))
    $vids = @{}
    if (Test-Path -LiteralPath $idx) {
        foreach ($l in Get-Content -LiteralPath $idx) {
            if ($l -match '^#:(\d+)\|ID:\?\[(\d+)\]\|.*Type:Video\|.*Frame Count:(\d+)') { $vids[[int]$Matches[2]] = [pscustomobject]@{ Item = [int]$Matches[1]; Frames = [int]$Matches[3] } }
        }
    }
    $match = $null
    foreach ($p in $Plan.discs.PSObject.Properties) {
        $ok = $true
        foreach ($v in @($p.Value.videos)) { if (-not $vids.ContainsKey([int]$v.id) -or $vids[[int]$v.id].Frames -ne [int]$v.frames) { $ok = $false; break } }
        if ($ok) { $match = $p.Name; break }
    }
    if (-not $match) { Say (T "$(Split-Path $bin -Leaf): not a Xenogears (USA) disc with the planned movies, skipped." "$(Split-Path $bin -Leaf) : pas un disque Xenogears (USA) avec les vidéos prévues, ignoré.") 'Yellow'; continue }
    if ($Found.ContainsKey($match)) { Say (T "$(Split-Path $bin -Leaf): disc $match already found, skipped." "$(Split-Path $bin -Leaf) : disque $match déjà trouvé, ignoré."); continue }
    $Found[$match] = [pscustomobject]@{ Bin = $bin; Index = $idx; Videos = $vids }
    Say (T "$(Split-Path $bin -Leaf): disc $match, $($vids.Count) movies" "$(Split-Path $bin -Leaf) : disque $match, $($vids.Count) vidéos") 'Green'
}
if (-not $Found.Count) { throw (T "No disc with the planned movies was found." "Aucun disque avec les vidéos prévues n'a été trouvé.") }

# ------------------------------------------------------------------ the folders the game looks in
# The game asks for a disc's movies under the disc's id: usa.discN, usa.discN.patched for a patched copy (fan
# translations), usa.undub.discN and usa.undub.discN.patched for the undub (Japanese voices, also the French
# translation's undub). The undub's movies are the same pictures, so the same file goes under each name
# (hard links: no extra space). Movies already made get their links too, without being made again.
function Set-MovieLinks([string]$Target) {
    $dir = Split-Path $Target -Parent
    $leaf = Split-Path $Target -Leaf
    $base = Split-Path $dir -Leaf
    $names = @("$base.patched")
    if ($base -match '^usa\.(disc\d)$') { $names += @("usa.undub.$($Matches[1])", "usa.undub.$($Matches[1]).patched") }
    $src = Get-Item -LiteralPath $Target
    foreach ($n in $names) {
        $alt = Join-Path (Join-Path (Split-Path $dir -Parent) $n) $leaf
        New-Item -ItemType Directory -Path (Split-Path $alt -Parent) -Force | Out-Null
        if (Test-Path -LiteralPath $alt) {
            $old = Get-Item -LiteralPath $alt
            if ($old.Length -eq $src.Length -and $old.LastWriteTimeUtc -eq $src.LastWriteTimeUtc) { continue }
            Remove-Item -LiteralPath $alt -Force
        }
        try { New-Item -ItemType HardLink -Path $alt -Target $Target | Out-Null } catch { Copy-Item -LiteralPath $Target -Destination $alt }
    }
}

# ------------------------------------------------------------------ the work list
$Jobs = New-Object System.Collections.ArrayList
foreach ($dn in @($Found.Keys | Sort-Object)) {
    $pd = $Plan.discs.$dn
    foreach ($v in @($pd.videos)) {
        $key = '{0}:{1:D2}' -f $dn, [int]$v.id
        if ($Only.Count -and -not (@($Only) | ForEach-Object { $_ -split ',' } | Where-Object { $_ -match '^(\d+):(\d+)$' -and [int]$Matches[1] -eq [int]$dn -and [int]$Matches[2] -eq [int]$v.id })) { continue }
        $file = Join-Path (Join-Path $MoviesDir $pd.folder) ('{0:D2}.ogv' -f [int]$v.id)
        if (-not $Force -and (Get-FrameCount $file) -eq [int]$v.frames) { Set-MovieLinks $file; Say (T "$key already there" "$key déjà là"); continue }
        [void]$Jobs.Add([pscustomobject]@{ Key = $key; Disc = $dn; Folder = $pd.folder; Video = $v; Source = $Found[$dn]; Target = $file })
    }
}
$TotalFrames = 0; foreach ($j in $Jobs) { $TotalFrames += [int]$j.Video.frames }
Say (T "$($Jobs.Count) movies to make ($TotalFrames frames)" "$($Jobs.Count) vidéos à faire ($TotalFrames images)") 'Cyan'

# ------------------------------------------------------------------ encoding, in the background
$Pending = New-Object System.Collections.ArrayList
$script:Done = 0; $script:Failed = 0
function Complete-Encode($Enc) {
    $got = Get-FrameCount $Enc.Tmp
    if ($got -ne $Enc.Frames) { $script:Failed++; Say (T "$($Enc.Key): encoding failed ($got of $($Enc.Frames) frames)" "$($Enc.Key) : encodage raté ($got images sur $($Enc.Frames))") 'Red'; return }
    New-Item -ItemType Directory -Path (Split-Path $Enc.Target -Parent) -Force | Out-Null
    Move-Item -LiteralPath $Enc.Tmp -Destination $Enc.Target -Force
    # The same file under the other ids the game may ask for (patched copies, the undub): see Set-MovieLinks.
    Set-MovieLinks $Enc.Target
    if (-not $KeepWork) { Remove-Item -LiteralPath $Enc.Dir -Recurse -Force -ErrorAction SilentlyContinue }
    $script:Done++
    Say ("{0} : {1} ({2:N1} Mo)" -f $Enc.Key, $Enc.Target, ((Get-Item -LiteralPath $Enc.Target).Length / 1MB)) 'Green'
}
function Wait-Encodes([int]$Max) {
    while ($true) {
        foreach ($e in @($Pending)) { if ($e.Proc.HasExited) { [void]$Pending.Remove($e); Complete-Encode $e } }
        if ($Pending.Count -le $Max) { return }
        Start-Sleep -Milliseconds 1500
    }
}

# ------------------------------------------------------------------ each movie
$Models = $Plan.models
foreach ($job in $Jobs) {
    $v = $job.Video
    $frames = [int]$v.frames
    $vdir = Join-Path $WorkDir ('disc{0}_{1:D2}' -f $job.Disc, [int]$v.id)
    if (Test-Path -LiteralPath $vdir) { Remove-Item -LiteralPath $vdir -Recurse -Force }
    foreach ($sub in 'src', 'seq', 'inA', 'inG', 'up') { New-Item -ItemType Directory -Path (Join-Path $vdir $sub) -Force | Out-Null }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    # 1. the frames of the disc (no sound: the game plays its own)
    $item = $job.Source.Videos[[int]$v.id].Item
    [void](Invoke-Native $JavaExe @('-jar', $JpsxJar, '-x', $job.Source.Index, '-i', "$item", '-dir', (Join-Path $vdir 'src'), '-vf', 'png', '-noaud', '-num', 'Header'))
    foreach ($png in @(Get-ChildItem -LiteralPath (Join-Path $vdir 'src') -File -Filter '*.png')) {
        if ($png.Name -match '\[#(\d+)\]\.png$') { Move-Item -LiteralPath $png.FullName -Destination (Join-Path $vdir ('seq\f{0:D5}.png' -f [int]$Matches[1])) }
    }
    $have = @(Get-ChildItem -LiteralPath (Join-Path $vdir 'seq') -File).Count
    if ($have -ne $frames) { $script:Failed++; Say (T "$($job.Key): $have frames decoded of $frames, skipped" "$($job.Key) : $have images décodées sur $frames, ignorée") 'Red'; continue }
    $check = Join-Path $vdir ('seq\f{0:D5}.png' -f [int]$v.checkFrame)
    if ((Get-PixelMd5 $check) -ne [string]$v.checkPixelMd5) {
        Say (T "$($job.Key): the frames differ from the plan's disc (another release?): the scene plan may not fit." "$($job.Key) : les images diffèrent du disque du plan (autre version ?) : le plan des scènes peut ne pas convenir.") 'Yellow'
    }
    # 2. each frame to the model of its scene (hard links: no copy)
    $count = @{ A = 0; G = 0 }
    foreach ($rg in @($v.ranges)) {
        $first = [int]$rg[0]; $last = [int]$rg[1]; $m = [string]$rg[2]
        for ($f = $first; $f -le $last; $f++) {
            $name = 'f{0:D5}.png' -f $f
            $src = Join-Path $vdir "seq\$name"; $dst = Join-Path $vdir "in$m\$name"
            try { New-Item -ItemType HardLink -Path $dst -Target $src | Out-Null } catch { Copy-Item -LiteralPath $src -Destination $dst }
            $count[$m]++
        }
    }
    # 3. x4 on the graphics card
    $upDir = Join-Path $vdir 'up'
    $empty = 0
    foreach ($m in 'A', 'G') {
        if (-not $count[$m]) { continue }
        $in = Join-Path $vdir "in$m"
        $empty = $count[$m]
        if ($m -ne 'G' -or -not $script:No3D) {
            Invoke-Upscale $in $upDir ([string]$Models.$m) $script:UseTile '2:4:4'
            $empty = Get-EmptyCount $in $upDir
            if ($empty) {
                Say (T "$($job.Key): $empty empty pictures of $($count[$m]) from the graphics card ($($Models.$m)); again with small tiles..." "$($job.Key) : $empty images vides sur $($count[$m]) rendues par la carte graphique ($($Models.$m)) ; nouvel essai par petits morceaux...") 'Yellow'
                $small = if ($script:UseTile -gt 0 -and $script:UseTile -lt 100) { 32 } else { 100 }
                Invoke-Upscale $in $upDir ([string]$Models.$m) $small '1:1:1'
                $empty = Get-EmptyCount $in $upDir
                if (-not $empty) { $script:UseTile = $small }
            }
        }
        if ($empty -and $m -eq 'G') {
            # The whole 3D part, not only the empty pictures: the model must not change inside a shot.
            if (-not $script:No3D) { Say (T "$($job.Key): the 3D model ($($Models.G)) does not work on this graphics card: its 3D scenes are made with the drawn scenes' model ($($Models.A)), which keeps less texture. Another card (-Gpu) or a newer driver may do better." "$($job.Key) : le modèle 3D ($($Models.G)) ne marche pas sur cette carte graphique : ses scènes 3D sont faites avec le modèle des dessins animés ($($Models.A)), qui garde moins de texture. Une autre carte (-Gpu) ou un pilote plus récent peut faire mieux.") 'Yellow' }
            if ($empty -ge $count[$m] / 2) { $script:No3D = $true }   # not a passing fault: not tried again for the next movies (black pictures of the movie itself do not count as empty)
            Invoke-Upscale $in $upDir ([string]$Models.A) $script:UseTile '2:4:4'
            $empty = Get-EmptyCount $in $upDir
            if (-not $empty) { [void]$script:Replaced.Add($job.Key) }
        }
        if ($empty) { break }
    }
    if ($empty) { $script:Failed++; Say (T "$($job.Key): $empty empty pictures from the graphics card, skipped (try another card with -Gpu, or a newer driver)" "$($job.Key) : $empty images vides rendues par la carte graphique, ignorée (essaie une autre carte avec -Gpu, ou un pilote plus récent)") 'Red'; continue }
    $up = @(Get-ChildItem -LiteralPath (Join-Path $vdir 'up') -File).Count
    if ($up -ne $frames) { $script:Failed++; Say (T "$($job.Key): $up frames upscaled of $frames (graphics card?), skipped" "$($job.Key) : $up images agrandies sur $frames (carte graphique ?), ignorée") 'Red'; continue }
    Say ("{0} : {1} ({2:N0} s ; {3} {4}, {5} {6})" -f $job.Key, (T "$frames frames upscaled" "$frames images agrandies"), $clock.Elapsed.TotalSeconds, $count.A, (T 'drawn' 'dessin animé'), $count.G, '3D')
    # 4. Theora at 15 frames per second: frame 1 is the movie's start (video time = (frame - 1) / 15)
    Wait-Encodes ($Encoders - 1)
    $tmp = Join-Path $vdir 'movie.ogv'
    $line = '-hide_banner -loglevel error -y -framerate 15 -start_number 1 -i "{0}" -c:v libtheora -q:v {1} -g 30 -pix_fmt yuv420p -an "{2}"' -f (Join-Path $vdir 'up\f%05d.png'), $Quality, $tmp
    $proc = Start-Process -FilePath $FfmpegExe -ArgumentList $line -WindowStyle Hidden -PassThru
    [void]$Pending.Add([pscustomobject]@{ Key = $job.Key; Proc = $proc; Tmp = $tmp; Target = $job.Target; Frames = $frames; Dir = $vdir })
}
Wait-Encodes 0
if (-not $KeepWork) {
    # the indexes and jPSXdec's own logs
    Get-ChildItem -LiteralPath $WorkDir -File | Where-Object { $_.Name -like 'disc_*.idx' -or $_.Name -in @('debug00.log', 'index.log', 'save.log') } | Remove-Item -Force -ErrorAction SilentlyContinue
}
if ($script:Replaced.Count) { Say (T "3D scenes made with the drawn scenes' model: $($script:Replaced -join ', ')" "Scènes 3D faites avec le modèle des dessins animés : $($script:Replaced -join ', ')") 'Yellow' }
$mins = ((Get-Date) - $Started).TotalMinutes
Say (T ("Done in {0:N0} min: {1} movies made, {2} failed. They are in {3}." -f $mins, $script:Done, $script:Failed, $MoviesDir) ("Terminé en {0:N0} min : {1} vidéos faites, {2} en échec. Elles sont dans {3}." -f $mins, $script:Done, $script:Failed, $MoviesDir)) $(if ($script:Failed) { 'Yellow' } else { 'Cyan' })
