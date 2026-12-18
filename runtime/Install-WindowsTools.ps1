[CmdletBinding()]
param([switch]$Video,[switch]$Dos,[string]$OfflineCache)
$ErrorActionPreference='Stop'
if (-not ($Video -or $Dos)) { throw 'Select -Video for MP4 conversion, -Dos for DOSBox or both' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Install-SwmePinnedTool([string]$Url,[string]$Hash,[string]$Target,[string]$Entry='', [string]$ArchiveHash='') {
    if (Test-Path -LiteralPath $Target) {
        if ((Get-FileHash -LiteralPath $Target).Hash -ne $Hash) { throw "Different tool already present at $Target" }
        Write-Output "Verified $Target"
        return
    }
    $parent = Split-Path -Parent $Target
    $null = New-Item -ItemType Directory -Path $parent -Force
    $temp = Join-Path $parent ([guid]::NewGuid().ToString('N')+'.tmp')
    $download = "$temp.download"
    try {
        if ($OfflineCache) { Copy-Item -LiteralPath (Join-Path $OfflineCache ([IO.Path]::GetFileName($Url))) -Destination $download }
        else { Invoke-WebRequest -Uri $Url -OutFile $download -UseBasicParsing }
        if ($Entry) {
            if ((Get-FileHash -LiteralPath $download).Hash -ne $ArchiveHash) { throw 'Archive SHA-256 mismatch' }
            $zip=[IO.Compression.ZipFile]::OpenRead($download)
            try { [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($Entry),$temp) } finally { $zip.Dispose() }
        } else { Move-Item -LiteralPath $download -Destination $temp }
        if ((Get-FileHash -LiteralPath $temp).Hash -ne $Hash) { throw 'Binary SHA-256 mismatch' }
        Move-Item -LiteralPath $temp -Destination $Target
        Write-Output "Installed $Target"
    } finally {
        foreach($f in @($temp,$download)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f } }
    }
}
if ($Dos) {
    Install-SwmePinnedTool 'https://nodejs.org/dist/v24.24.0/win-x64/node.exe' '48d1892809ac34d21aed7b21b3fbf6d6a4273b34a6637215e02f2d8fcefcb38e' "$PSScriptRoot/dos/node.exe"
}
if ($Video) {
    Install-SwmePinnedTool 'https://files.pythonhosted.org/packages/d9/07/73b19acba7237928a8199c5526d9370b842bf51db457c4cbe835d7d2b9cd/imageio_ffmpeg-0.8.2-py3-none-win_amd64.whl' '3256173f3f8bffd7df12227c68adf68025edb1832273a9530688a7bb1ed8edec' "$PSScriptRoot/../../Engine/tools/ffmpeg.exe" 'imageio_ffmpeg/binaries/ffmpeg-win-x86_64-v9.0.2.exe' 'c5d528e1daa9c17c71d7a600c31e1a0983ca739a20dd014159b2b7431b0b1ea7'
}
