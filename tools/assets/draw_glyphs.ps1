# Dibuja los símbolos blancos con contorno azul marino de los botones de cabecera (estilo
# de las referencias: Volver naranja con ◀, Cerrar rojo con ✕) en assets/images/:
#   GlyphBack   triángulo hacia la izquierda
#   GlyphClose  aspa
#   GlyphPlus   más (botón + de las monedas)
#   GlyphPlay   triángulo hacia la derecha (JUGAR)
# Uso: powershell -ExecutionPolicy Bypass -File tools/assets/draw_glyphs.ps1
# Después se suben con la herramienta upload_image del MCP.

Add-Type -AssemblyName System.Drawing

$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$out = Join-Path $root "assets\images"

$navy = [System.Drawing.Color]::FromArgb(255, 22, 26, 58)
$white = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
$size = 256

function New-Canvas() {
	$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$g = [System.Drawing.Graphics]::FromImage($bmp)
	$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
	$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
	$g.Clear([System.Drawing.Color]::Transparent)
	return @($bmp, $g)
}

# Rellena una figura en blanco con un contorno grueso azul marino y redondeado
function Draw-Glyph($g, $path) {
	$pen = New-Object System.Drawing.Pen($navy, 26)
	$pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
	$g.DrawPath($pen, $path)
	$brush = New-Object System.Drawing.SolidBrush($white)
	$g.FillPath($brush, $path)
	$inner = New-Object System.Drawing.Pen($white, 10)
	$inner.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
	$g.DrawPath($inner, $path)
}

function Save($bmp, $g, $name) {
	$g.Dispose()
	$bmp.Save((Join-Path $out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
	$bmp.Dispose()
	Write-Output "$name.png"
}

function Point($x, $y) { return New-Object System.Drawing.PointF([single]$x, [single]$y) }

# Triángulo hacia la izquierda
$c = New-Canvas; $bmp = $c[0]; $g = $c[1]
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddPolygon(@((Point 60 128), (Point 190 50), (Point 190 206)))
Draw-Glyph $g $path
Save $bmp $g "GlyphBack"

# Triángulo hacia la derecha
$c = New-Canvas; $bmp = $c[0]; $g = $c[1]
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.AddPolygon(@((Point 196 128), (Point 66 50), (Point 66 206)))
Draw-Glyph $g $path
Save $bmp $g "GlyphPlay"

# Aspa: dos barras giradas 45°
$c = New-Canvas; $bmp = $c[0]; $g = $c[1]
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.FillMode = [System.Drawing.Drawing2D.FillMode]::Winding
$t = 24; $l = 66
$path.AddPolygon(@((Point (128 - $l - $t) (128 - $l + $t)), (Point (128 - $l + $t) (128 - $l - $t)), (Point (128 + $l + $t) (128 + $l - $t)), (Point (128 + $l - $t) (128 + $l + $t))))
$path.AddPolygon(@((Point (128 + $l - $t) (128 - $l - $t)), (Point (128 + $l + $t) (128 - $l + $t)), (Point (128 - $l + $t) (128 + $l + $t)), (Point (128 - $l - $t) (128 + $l - $t))))
$outline = New-Object System.Drawing.Drawing2D.GraphicsPath
$outline.FillMode = [System.Drawing.Drawing2D.FillMode]::Winding
$outline.AddPath($path, $false)
$pen = New-Object System.Drawing.Pen($navy, 26)
$pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
$g.DrawPath($pen, $outline)
$g.FillPath((New-Object System.Drawing.SolidBrush($white)), $path)
Save $bmp $g "GlyphClose"

# Más
$c = New-Canvas; $bmp = $c[0]; $g = $c[1]
$path = New-Object System.Drawing.Drawing2D.GraphicsPath
$path.FillMode = [System.Drawing.Drawing2D.FillMode]::Winding
$t = 30; $l = 90
$path.AddRectangle((New-Object System.Drawing.RectangleF([single](128 - $l), [single](128 - $t), [single](2 * $l), [single](2 * $t))))
$path.AddRectangle((New-Object System.Drawing.RectangleF([single](128 - $t), [single](128 - $l), [single](2 * $t), [single](2 * $l))))
$pen = New-Object System.Drawing.Pen($navy, 26)
$pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
$g.DrawPath($pen, $path)
$g.FillPath((New-Object System.Drawing.SolidBrush($white)), $path)
Save $bmp $g "GlyphPlus"
