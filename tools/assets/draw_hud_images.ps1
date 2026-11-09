# Dibuja las imágenes propias de la interfaz (estilo del juego: contorno azul marino,
# borde crema por fuera, sombra y brillo) en assets/images/:
#   HudHealthFrame / HudHealthFill   barra de vida inclinada
#   HudEnergyFrame / HudEnergyFill   barra de energía inclinada
#   PanelStripes                     rayas diagonales de fondo de los paneles (mosaico)
# Uso: powershell -ExecutionPolicy Bypass -File tools/assets/draw_hud_images.ps1
# Después se suben con la herramienta upload_image del MCP.

Add-Type -AssemblyName System.Drawing

$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$out = Join-Path $root "assets\images"

$navy = [System.Drawing.Color]::FromArgb(255, 22, 26, 58)
$cream = [System.Drawing.Color]::FromArgb(255, 255, 246, 225)
$trough = [System.Drawing.Color]::FromArgb(255, 38, 42, 88)

function New-Canvas([int]$w, [int]$h) {
	$bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$g = [System.Drawing.Graphics]::FromImage($bmp)
	$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
	$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
	$g.Clear([System.Drawing.Color]::Transparent)
	return @($bmp, $g)
}

# Paralelogramo inclinado hacia la derecha: la parte de arriba va "lean" px más a la derecha
function Get-Para([double]$x0, [double]$top, [double]$bottom, [double]$width, [double]$lean) {
	$path = New-Object System.Drawing.Drawing2D.GraphicsPath
	$pts = @(
		(New-Object System.Drawing.PointF([single]($x0 + $lean), [single]$top)),
		(New-Object System.Drawing.PointF([single]($x0 + $lean + $width), [single]$top)),
		(New-Object System.Drawing.PointF([single]($x0 + $width), [single]$bottom)),
		(New-Object System.Drawing.PointF([single]$x0, [single]$bottom))
	)
	$path.AddPolygon($pts)
	return $path
}

# Mismo paralelogramo metido "inset" px hacia dentro
function Get-Inset($b, [double]$inset) {
	$h = $b.Bottom - $b.Top
	$slope = $b.Lean / $h
	$top = $b.Top + $inset
	$bottom = $b.Bottom - $inset
	$x0 = $b.X0 + $slope * $inset + $inset * 1.25
	$lean = $slope * ($bottom - $top)
	$width = $b.Width - 2.5 * $inset
	return @{ X0 = $x0; Top = $top; Bottom = $bottom; Width = $width; Lean = $lean }
}

function Path-Of($b) { return Get-Para $b.X0 $b.Top $b.Bottom $b.Width $b.Lean }

function Draw-Frame([int]$w, [int]$h, $body, [int]$shadow, [string]$name) {
	$canvas = New-Canvas $w $h
	$bmp = $canvas[0]; $g = $canvas[1]
	$round = [System.Drawing.Drawing2D.LineJoin]::Round

	# Sombra
	$shadowPath = Path-Of $body
	$matrix = New-Object System.Drawing.Drawing2D.Matrix
	$matrix.Translate($shadow, $shadow)
	$shadowPath.Transform($matrix)
	$shadowPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(150, 10, 12, 30), 26)
	$shadowPen.LineJoin = $round
	$g.DrawPath($shadowPen, $shadowPath)
	$g.FillPath((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 10, 12, 30))), $shadowPath)

	# Borde crema por fuera y contorno azul marino
	$path = Path-Of $body
	$creamPen = New-Object System.Drawing.Pen($cream, 26)
	$creamPen.LineJoin = $round
	$g.DrawPath($creamPen, $path)
	$navyPen = New-Object System.Drawing.Pen($navy, 14)
	$navyPen.LineJoin = $round
	$g.DrawPath($navyPen, $path)
	$g.FillPath((New-Object System.Drawing.SolidBrush($navy)), $path)

	# Hueco oscuro con un poco de brillo arriba
	$inner = Get-Inset $body 9
	$innerPath = Path-Of $inner
	$g.FillPath((New-Object System.Drawing.SolidBrush($trough)), $innerPath)
	$shine = Get-Inset $body 11
	$shine.Bottom = $shine.Top + ($shine.Bottom - $shine.Top) * 0.35
	$shine.Lean = $body.Lean / ($body.Bottom - $body.Top) * ($shine.Bottom - $shine.Top)
	$shine.X0 = $shine.X0 + ($body.Lean / ($body.Bottom - $body.Top)) * (($inner.Bottom - 2) - $shine.Bottom)
	$g.FillPath((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(40, 255, 255, 255))), (Path-Of $shine))

	$bmp.Save((Join-Path $out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
	$g.Dispose(); $bmp.Dispose()
	return $inner
}

function Draw-Fill([int]$w, [int]$h, $inner, $topColor, $bottomColor, [string]$name) {
	$canvas = New-Canvas $w $h
	$bmp = $canvas[0]; $g = $canvas[1]
	$fill = Get-Inset $inner 3
	$path = Path-Of $fill
	$rect = New-Object System.Drawing.RectangleF([single]0, [single]$fill.Top, [single]$w, [single]($fill.Bottom - $fill.Top))
	$brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $topColor, $bottomColor, [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
	$g.FillPath($brush, $path)

	$g.SetClip($path)
	# Puntitos (semitono)
	$dot = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(34, 255, 255, 255))
	$step = 16
	for ($y = [int]$fill.Top; $y -lt $fill.Bottom; $y += $step) {
		$shift = if ((($y - [int]$fill.Top) / $step) % 2 -eq 0) { 0 } else { $step / 2 }
		for ($x = 0; $x -lt $w; $x += $step) {
			$g.FillEllipse($dot, [single]($x + $shift), [single]$y, [single]4.5, [single]4.5)
		}
	}
	# Brillo arriba y sombra abajo
	$height = $fill.Bottom - $fill.Top
	$shineRect = New-Object System.Drawing.RectangleF([single]0, [single]$fill.Top, [single]$w, [single]($height * 0.42))
	$shineBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($shineRect, [System.Drawing.Color]::FromArgb(120, 255, 255, 255), [System.Drawing.Color]::FromArgb(0, 255, 255, 255), [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
	$g.FillRectangle($shineBrush, $shineRect)
	$shadeRect = New-Object System.Drawing.RectangleF([single]0, [single]($fill.Bottom - $height * 0.22), [single]$w, [single]($height * 0.22 + 1))
	$g.FillRectangle((New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, 0, 0, 0))), $shadeRect)
	$g.ResetClip()

	$bmp.Save((Join-Path $out "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
	$g.Dispose(); $bmp.Dispose()
	# Zona horizontal que ocupa el relleno (para recortarlo según la vida)
	return @{ Start = $fill.X0 / $w; End = ($fill.X0 + $fill.Lean + $fill.Width) / $w }
}

# Vida
$healthBody = @{ X0 = 40; Top = 34; Bottom = 150; Width = 920; Lean = 34 }
$healthInner = Draw-Frame 1024 200 $healthBody 12 "HudHealthFrame"
$healthTrack = Draw-Fill 1024 200 $healthInner ([System.Drawing.Color]::FromArgb(255, 255, 132, 142)) ([System.Drawing.Color]::FromArgb(255, 222, 40, 70)) "HudHealthFill"

# Energía
$energyBody = @{ X0 = 40; Top = 22; Bottom = 96; Width = 900; Lean = 22 }
$energyInner = Draw-Frame 1024 128 $energyBody 9 "HudEnergyFrame"
$energyTrack = Draw-Fill 1024 128 $energyInner ([System.Drawing.Color]::FromArgb(255, 255, 236, 120)) ([System.Drawing.Color]::FromArgb(255, 255, 146, 30)) "HudEnergyFill"

# Rayas diagonales (mosaico sin cortes: periodo 64 en un lienzo de 128)
$canvas = New-Canvas 128 128
$bmp = $canvas[0]; $g = $canvas[1]
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 255, 255), 22)
for ($k = -3; $k -le 4; $k++) {
	$offset = $k * 64
	$g.DrawLine($pen, [single]($offset - 10), [single]-10, [single]($offset + 138), [single]138)
}
$bmp.Save((Join-Path $out "PanelStripes.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

"HealthTrack {0:N4} {1:N4}" -f $healthTrack.Start, $healthTrack.End
"EnergyTrack {0:N4} {1:N4}" -f $energyTrack.Start, $energyTrack.End
