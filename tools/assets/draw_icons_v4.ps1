# Dibuja iconos propios con el estilo de los del pack (contorno azul marino, borde crema
# por fuera, degradado y brillo) en assets/images/:
#   IconGear     engranaje de los ajustes (sustituye a la tuerca de IconSettings)
#   ClockFace    esfera del reloj de la ronda (aro naranja y fondo claro)
#   ClockTicks   marcas de las horas (transparente; va encima del sector de tiempo)
# Uso: powershell -ExecutionPolicy Bypass -File tools/assets/draw_icons_v4.ps1
# Después se suben con la herramienta upload_image del MCP.

Add-Type -AssemblyName System.Drawing

$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$out = Join-Path $root "assets\images"

$navy = [System.Drawing.Color]::FromArgb(255, 22, 26, 58)
$cream = [System.Drawing.Color]::FromArgb(255, 255, 246, 225)
$size = 512

function New-Canvas() {
	$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$g = [System.Drawing.Graphics]::FromImage($bmp)
	$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
	$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
	$g.Clear([System.Drawing.Color]::Transparent)
	return @($bmp, $g)
}

function Save-Half($bmp, $g, $name) {
	$g.Dispose()
	# Se dibuja a 512 y se guarda a 256 (bordes más suaves)
	$small = New-Object System.Drawing.Bitmap(256, 256, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$gs = [System.Drawing.Graphics]::FromImage($small)
	$gs.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
	$gs.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
	$gs.Clear([System.Drawing.Color]::Transparent)
	$gs.DrawImage($bmp, 0, 0, 256, 256)
	$gs.Dispose()
	$small.Save((Join-Path $out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
	$small.Dispose()
	$bmp.Dispose()
	Write-Output "$name.png"
}

function Pen($color, $width) {
	$pen = New-Object System.Drawing.Pen($color, $width)
	$pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
	$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
	$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
	return $pen
}

function Gradient($rect, $top, $bottom) {
	return New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $top, $bottom, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
}

function Circle($cx, $cy, $r) {
	$path = New-Object System.Drawing.Drawing2D.GraphicsPath
	$path.AddEllipse([single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
	return $path
}

$c = 256

# ---------------------------------------------------------------- IconGear
$canvas = New-Canvas; $bmp = $canvas[0]; $g = $canvas[1]
$teeth = 8
$tip = 214; $rootR = 168; $points = @()
for ($i = 0; $i -lt $teeth; $i++) {
	$a0 = ($i / $teeth) * 2 * [Math]::PI
	$half = (2 * [Math]::PI / $teeth) / 2
	# raíz → flanco → punta → flanco → raíz
	$offsets = @(-1.0, -0.52, -0.36, 0.36, 0.52)
	$radii = @($rootR, $rootR, $tip, $tip, $rootR)
	for ($k = 0; $k -lt 5; $k++) {
		$a = $a0 + $half * $offsets[$k]
		$points += New-Object System.Drawing.PointF([single]($c + [Math]::Sin($a) * $radii[$k]), [single]($c - [Math]::Cos($a) * $radii[$k]))
	}
}
$gear = New-Object System.Drawing.Drawing2D.GraphicsPath
$gear.AddPolygon($points)
$g.DrawPath((Pen $cream 58), $gear)
$g.DrawPath((Pen $navy 30), $gear)
$rect = New-Object System.Drawing.RectangleF(0, 30, $size, 452)
$g.FillPath((Gradient $rect ([System.Drawing.Color]::FromArgb(255, 226, 233, 255)) ([System.Drawing.Color]::FromArgb(255, 118, 132, 205))), $gear)
# Sombra inferior del cuerpo
$body = Circle $c $c 150
$shade = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(60, 40, 48, 120))
$g.SetClip($gear)
$g.FillEllipse($shade, [single]($c - 220), [single]($c + 40), 440, 300)
$g.ResetClip()
# Aro interior
$ring = Circle $c $c 104
$g.FillPath((Gradient (New-Object System.Drawing.RectangleF(140, 140, 232, 232)) ([System.Drawing.Color]::FromArgb(255, 150, 162, 225)) ([System.Drawing.Color]::FromArgb(255, 205, 214, 250))), $ring)
$g.DrawPath((Pen $navy 18), $ring)
# Agujero
$hole = Circle $c $c 58
$g.FillPath((New-Object System.Drawing.SolidBrush($cream)), $hole)
$g.DrawPath((Pen $navy 20), $hole)
# Brillo
$shine = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 255, 255, 255))
$g.FillEllipse($shine, 128, 92, 120, 46)
Save-Half $bmp $g "IconGear"

# ---------------------------------------------------------------- ClockFace
$canvas = New-Canvas; $bmp = $canvas[0]; $g = $canvas[1]
$outer = Circle $c $c 236
$g.FillPath((New-Object System.Drawing.SolidBrush($cream)), $outer)
$rim = Circle $c $c 222
$g.FillPath((Gradient (New-Object System.Drawing.RectangleF(30, 30, 452, 452)) ([System.Drawing.Color]::FromArgb(255, 255, 205, 90)) ([System.Drawing.Color]::FromArgb(255, 255, 120, 40))), $rim)
$g.DrawPath((Pen $navy 22), $rim)
$face = Circle $c $c 178
$g.FillPath((Gradient (New-Object System.Drawing.RectangleF(78, 78, 356, 356)) ([System.Drawing.Color]::FromArgb(255, 245, 252, 255)) ([System.Drawing.Color]::FromArgb(255, 205, 230, 248))), $face)
$g.DrawPath((Pen $navy 14), $face)
# Brillo del aro
$arc = New-Object System.Drawing.Drawing2D.GraphicsPath
$arc.AddArc(56, 56, 400, 400, 200, 70)
$g.DrawPath((Pen ([System.Drawing.Color]::FromArgb(170, 255, 255, 255)) 16), $arc)
Save-Half $bmp $g "ClockFace"

# ---------------------------------------------------------------- ClockTicks
$canvas = New-Canvas; $bmp = $canvas[0]; $g = $canvas[1]
for ($i = 0; $i -lt 12; $i++) {
	$a = ($i / 12) * 2 * [Math]::PI
	$major = ($i % 3) -eq 0
	$r1 = if ($major) { 128 } else { 142 }
	$r2 = 164
	$w = if ($major) { 20 } else { 11 }
	$x1 = $c + [Math]::Sin($a) * $r1; $y1 = $c - [Math]::Cos($a) * $r1
	$x2 = $c + [Math]::Sin($a) * $r2; $y2 = $c - [Math]::Cos($a) * $r2
	$g.DrawLine((Pen $navy $w), [single]$x1, [single]$y1, [single]$x2, [single]$y2)
}
Save-Half $bmp $g "ClockTicks"
