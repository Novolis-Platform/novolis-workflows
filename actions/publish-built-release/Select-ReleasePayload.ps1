# Select only complete uploads from this run. The artifact directory, not a
# shared filename prefix, identifies the producing app and platform.
function Select-ReleasePayload([object[]]$Rows, [string]$Source) {
    $included = @()
    $omitted = @()
    $nameCounts = @{}
    foreach ($row in $Rows) {
        $prefix = switch ($row.channel) {
            'windows-inno' { 'windows' }
            'linux-tar'    { 'linux' }
            'android-apk'  { 'android' }
            default { throw "Unknown release channel: $($row.channel)" }
        }
        $directory = Join-Path $Source "$prefix-$($row.key)"
        $kinds = @($row.declared_release_artifacts)
        if (!$kinds.Count -or !$kinds[0]) { throw "Missing artifact declarations for $($row.key)/$($row.channel)" }
        $extensions = @{ windowsInstaller = '.exe'; windowsPortable = '.zip'; linuxTarGz = '.tar.gz'; androidApk = '.apk' }
        $files = if (Test-Path -LiteralPath $directory -PathType Container) {
            Get-ChildItem -LiteralPath $directory -File -Recurse
        }
        $byKind = @{}
        $stems = @($row.key, $row.artifact_prefix, $row.setup_base, $row.linux_exe_name,
            [IO.Path]::GetFileNameWithoutExtension([string]$row.exe_name)) | Where-Object { $_ }
        foreach ($kind in $kinds) {
            if (!$extensions.ContainsKey($kind)) { throw "Unknown release artifact kind: $kind" }
            $matching = @($files | Where-Object {
                if (!$_ -or $_.Length -eq 0 -or !$_.Name.EndsWith($extensions[$kind], [StringComparison]::OrdinalIgnoreCase)) { return $false }
                $name = $_.Name
                @($stems | Where-Object { $name.Contains($_, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
            })
            if ($matching.Count -eq 1) { $byKind[$kind] = $matching[0] }
        }
        if ($byKind.Count -ne $kinds.Count -or @($files | Where-Object { $_ }).Count -ne $byKind.Count) {
            $omitted += "$($row.key) / $($row.channel)"
            continue
        }
        foreach ($file in $byKind.Values) {
            $nameCounts[$file.Name]++
        }
        $included += [pscustomobject]@{ Row = $row; Files = $byKind }
    }
    $included = @($included | Where-Object {
        $entry = $_
        if (@($entry.Files.Values | Where-Object { $nameCounts[$_.Name] -gt 1 }).Count) {
            $omitted += "$($entry.Row.key) / $($entry.Row.channel) (duplicate asset name)"
            return $false
        }
        return $true
    })
    if (!$included.Count) { throw 'No complete app/channel artifact sets to publish. No release was created.' }
    [pscustomobject]@{ Included = $included; Omitted = $omitted }
}
