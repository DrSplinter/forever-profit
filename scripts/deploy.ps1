[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$AddOnsPath
)

$ErrorActionPreference = 'Stop'
$addons = Get-Item -LiteralPath $AddOnsPath
if (-not $addons.PSIsContainer -or $addons.PSProvider.Name -ne 'FileSystem' -or $addons.Name -ine 'AddOns') {
    throw 'Provide the path to an existing Interface/AddOns directory.'
}

$source = Join-Path $PSScriptRoot '../addon/ForeverProfit'
$destination = Join-Path $addons.FullName 'ForeverProfit'
if (Test-Path -LiteralPath $destination) {
    throw "Destination already exists: $destination. Move the existing addon outside AddOns before deploying."
}

if ($PSCmdlet.ShouldProcess($destination, 'Install ForeverProfit')) {
    [void](New-Item -Path $destination -ItemType Directory)
    foreach ($file in @('ForeverProfit.toc', 'Smoke.lua')) {
        [System.IO.File]::Copy((Join-Path $source $file), (Join-Path $destination $file))
    }
}
