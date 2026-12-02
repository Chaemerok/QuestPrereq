# Crea una "junction" de la carpeta del addon dentro de WoW Forever.
# Así editas el código en el proyecto y en el juego basta con /reload.
# El addon es la raíz del repositorio (el .toc está en la raíz).
# Uso: powershell -ExecutionPolicy Bypass -File scripts\link-addon.ps1 -WowPath "C:\Program Files (x86)\World of Warcraft"
param(
    [Parameter(Mandatory = $true)][string]$WowPath,
    [string]$Flavor = "_forever_"
)

$ErrorActionPreference = "Stop"
$source = (Join-Path $PSScriptRoot ".." | Resolve-Path).Path
$addons = Join-Path $WowPath "$Flavor\Interface\AddOns"
$target = Join-Path $addons "QuestPrereq"

if (-not (Test-Path (Join-Path $WowPath $Flavor))) {
    throw "No existe '$Flavor' dentro de '$WowPath'. ¿Has iniciado WoW Forever al menos una vez?"
}
New-Item -ItemType Directory -Force -Path $addons | Out-Null

# Get-Item -Force también ve un enlace roto (Test-Path da False si su destino ya no existe)
$item = Get-Item $target -Force -ErrorAction SilentlyContinue
if ($item) {
    if (-not $item.LinkType) {
        throw "Ya existe una carpeta real en $target. Muévela o bórrala antes de enlazar."
    }
    $current = @($item.Target)[0]
    if ($current -and ($current.TrimEnd('\') -eq $source.TrimEnd('\'))) {
        Write-Host "Ya existe un enlace en $target -> $source"
        exit 0
    }
    # Enlace a otra carpeta (p.ej. la antigua subcarpeta QuestPrereq\): se quita SOLO el enlace, no su contenido
    Write-Host "El enlace apuntaba a $current; se cambia a $source"
    [System.IO.Directory]::Delete($target)
}

# Las junctions no requieren permisos de administrador
New-Item -ItemType Junction -Path $target -Target $source | Out-Null
Write-Host "Enlazado: $target -> $source"
