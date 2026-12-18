# Downloads the Colyseus Godot SDK (pinned version) into client/addons/colyseus.
# The SDK's compiled files are ~420 MB, too big for Git, so each computer runs this once.
#
# Run from the repository root:
#   powershell -ExecutionPolicy Bypass -File tools\install_colyseus_sdk.ps1

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Version = "0.18.10"
$Sha256 = "D2841B3D3CD959EDCE60C6073BA4C321D79FB09F15AFEFE69F57D51204293FAC"
$Url = "https://github.com/colyseus/native-sdk/releases/download/godot-v$Version/colyseus-godot-$Version.zip"

$Root = Split-Path -Parent $PSScriptRoot
$Zip = Join-Path $env:TEMP "colyseus-godot-$Version.zip"
$Extract = Join-Path $env:TEMP "colyseus-godot-$Version"
$Target = Join-Path $Root "client\addons\colyseus"

Write-Host "Downloading Colyseus Godot SDK $Version (about 96 MB)..."
Invoke-WebRequest -Uri $Url -OutFile $Zip

$Hash = (Get-FileHash $Zip -Algorithm SHA256).Hash
if ($Hash -ne $Sha256) {
    throw "The download does not match the expected file (checksum $Hash). Not installing."
}

if (Test-Path $Extract) { Remove-Item $Extract -Recurse -Force }
Expand-Archive $Zip -DestinationPath $Extract
New-Item -ItemType Directory -Force -Path $Target | Out-Null
Copy-Item (Join-Path $Extract "addons\colyseus\*") $Target -Recurse -Force

Write-Host "Installed Colyseus Godot SDK $Version into $Target"
