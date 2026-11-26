param(
    [Parameter(Mandatory = $true)]
    [string]$InputPath,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [int]$TargetTris = 4000,
    [int]$MaxTex = 512,
    [double]$TargetHeight = 0,
    [switch]$NoOriginBottom,
    [switch]$Collision,
    [ValidateSet("AUTO", "JPEG", "WEBP")]
    [string]$TexFormat = "AUTO"
)

$blenderCmd = Get-Command blender -ErrorAction SilentlyContinue
if ($blenderCmd) {
    $blenderExe = $blenderCmd.Source
} elseif (Test-Path "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe") {
    $blenderExe = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
} else {
    Write-Error "Blender executable not found in PATH or C:\Program Files\Blender Foundation\Blender 5.3"
    exit 1
}

$pyScript = Join-Path $PSScriptRoot "blender_optimize_godot.py"
$argsList = @(
    "--background",
    "--factory-startup",
    "--python", $pyScript,
    "--",
    "--input", $InputPath,
    "--output", $OutputPath,
    "--target-tris", $TargetTris,
    "--max-tex", $MaxTex,
    "--target-height", $TargetHeight,
    "--tex-format", $TexFormat
)

if ($NoOriginBottom) { $argsList += "--no-origin-bottom" }
if ($Collision) { $argsList += "--collision" }

& $blenderExe @argsList
exit $LASTEXITCODE
