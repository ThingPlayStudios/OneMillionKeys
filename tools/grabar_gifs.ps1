# Graba los GIF de la documentación (docs/img/*.gif).
#   powershell -File tools/grabar_gifs.ps1 -Godot "C:\ruta\Godot_v4.7-stable_win64.exe"
# Usa el Movie Maker de Godot: cada cuadro se guarda como PNG a 20 fps fijos (aunque la PC sea
# lenta, el video sale fluido). Luego tools/make_gifs.py (Python + Pillow) arma los GIF.
param(
	[Parameter(Mandatory = $true)][string]$Godot,
	[string]$Only = ""
)
$proj = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path $env:TEMP "oneMillionKeys_gifs"
# nombre del gif, escena, pose, segundos de espera antes de cerrar, argumentos extra
$clips = @(
	@("intro", "main.tscn", "intro", 13, ""),
	@("bucle", "main.tscn", "gif_loop", 4.6, ""),
	@("arbol", "main.tscn", "gif_tree", 12.5, ""),
	@("maquinas", "main.tscn", "machines", 5, ""),
	@("montana_baja", "main.tscn", "gif_shrink", 8.5, "")
)
foreach ($c in $clips) {
	if ($Only -ne "" -and $c[0] -ne $Only) { continue }
	$dir = Join-Path $tmp $c[0]
	Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue
	New-Item -ItemType Directory -Force $dir | Out-Null
	$a = @("--path", "`"$proj`"", $c[1], "--resolution", "960x540", "--write-movie", "`"$dir\f.png`"", "--fixed-fps", "20",
		"--", "--shot=`"$dir\ultima.png`"", "--pose=$($c[2])", "--wait=$($c[3])") + ($c[4] -split ' ' | Where-Object { $_ })
	$p = Start-Process -FilePath $Godot -ArgumentList $a -PassThru -WindowStyle Hidden
	if (-not $p.WaitForExit(600000)) { $p.Kill(); "TIMEOUT $($c[0])"; continue }
	"{0}: {1} cuadros" -f $c[0], (Get-ChildItem $dir -Filter "f*.png").Count
}
python (Join-Path $PSScriptRoot "make_gifs.py") $tmp (Join-Path $proj "docs\img")
