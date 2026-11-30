# Crea una "junction" de la carpeta del addon dentro de WoW Forever.
# Así editas el código en el proyecto y en el juego basta con /reload.
# Uso: pwsh scripts/link-addon.ps1 -WowPath "C:\Program Files (x86)\World of Warcraft"
param(
    [Parameter(Mandatory = $true)][string]$WowPath,
    [string]$Flavor = "_forever_"
)

$ErrorActionPreference = "Stop"
$source = Join-Path $PSScriptRoot "..\QuestPrereq" | Resolve-Path
$addons = Join-Path $WowPath "$Flavor\Interface\AddOns"
$target = Join-Path $addons "QuestPrereq"

if (-not (Test-Path (Join-Path $WowPath $Flavor))) {
    throw "No existe '$Flavor' dentro de '$WowPath'. ¿Has iniciado WoW Forever al menos una vez?"
}
New-Item -ItemType Directory -Force -Path $addons | Out-Null

if (Test-Path $target) {
    $item = Get-Item $target -Force
    if ($item.LinkType) {
        Write-Host "Ya existe un enlace en $target -> $($item.Target)"
        exit 0
    }
    throw "Ya existe una carpeta real en $target. Muévela o bórrala antes de enlazar."
}

# Las junctions no requieren permisos de administrador
New-Item -ItemType Junction -Path $target -Target $source | Out-Null
Write-Host "Enlazado: $target -> $source"
