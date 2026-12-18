# Materialize the phone + tablet project next to the PC checkout, without symlinks.
$ErrorActionPreference = 'Stop'
$dest = Join-Path (Split-Path $PSScriptRoot -Parent) 'SWME-Mobile'
$stamp = Join-Path $dest '.swme-source-hashes'
$prior = @{}
if (Test-Path -LiteralPath $stamp) {
    foreach ($line in (Get-Content -LiteralPath $stamp)) {
        if ($line -match '^([A-F0-9]{64}) (.+)$') { $prior[$Matches[2]] = $Matches[1] }
    }
}
$plan = @{}
foreach ($dir in 'art','examples','studio','swme_preview','runtime') {
    foreach ($item in (Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot $dir) -File -Recurse)) {
        $rel = $item.FullName.Substring($PSScriptRoot.Length + 1).Replace('\','/')
        if ($rel -like 'runtime/dos/*' -or $rel -like 'runtime/android/*' -or $rel -like '*.log') { continue }
        $plan[$rel] = $item.FullName
    }
}
foreach ($rel in 'example.json','panel.tscn','Godot-LICENSE.txt','tests/editor.gd','tests/editor.gd.uid') {
    $plan[$rel] = Join-Path $PSScriptRoot $rel
}
foreach ($item in (Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'mobile') -File)) {
    if ($item.Name -eq '.gdignore') { continue }
    $plan[($item.Name -replace 'project\.godot\.in$','project.godot')] = $item.FullName
}
$next = @()
$updates = @()
foreach ($rel in ($plan.Keys | Sort-Object)) {
    $out = Join-Path $dest $rel
    $sha = (Get-FileHash -LiteralPath $plan[$rel] -Algorithm SHA256).Hash
    $next += "$sha $rel"
    if (Test-Path -LiteralPath $out) {
        $actual = (Get-FileHash -LiteralPath $out -Algorithm SHA256).Hash
        if ($sha -eq $actual) { continue }
        if ($prior[$rel] -ne $actual) { throw "Mobile copy modified: $rel. Merge it into the source before updating." }
    }
    $updates += $rel
}
foreach ($rel in $updates) {
    $out = Join-Path $dest $rel
    [void][IO.Directory]::CreateDirectory((Split-Path $out -Parent))
    Copy-Item -LiteralPath $plan[$rel] -Destination $out
}
[IO.File]::WriteAllLines($stamp,[string[]]$next)
Write-Output "SWME-Mobile: $($updates.Count) updated, $($plan.Count) checked."
