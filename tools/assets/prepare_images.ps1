<#
	prepare_images.ps1
	Redimensiona (y recorta si se pide) las imágenes de tools/assets/images.json y las
	texturas de VFX del pack a assets/images y assets/vfx, listas para subirlas a Roblox.

	Uso: powershell -File tools/assets/prepare_images.ps1 -EchoRoot <echo-reviewed> -IconsRoot <Free Icon Pack 3.0.1 (Basic)>
	  -OnlyMissing  solo las imágenes que aún no están en assets/images (y sin texturas de VFX)
#>
param(
	[Parameter(Mandatory = $true)][string]$EchoRoot,
	[Parameter(Mandatory = $true)][string]$IconsRoot,
	[switch]$OnlyMissing
)

Add-Type -AssemblyName System.Drawing
$ErrorActionPreference = "Stop"
$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$imagesOut = Join-Path $projectRoot "assets\images"
$vfxOut = Join-Path $projectRoot "assets\vfx"
New-Item -ItemType Directory -Force $imagesOut, $vfxOut | Out-Null

# Rectángulo con alfa > 16 (para recortar el relleno de las barras)
function Get-ContentBounds([System.Drawing.Bitmap]$bitmap) {
	$rect = New-Object System.Drawing.Rectangle 0, 0, $bitmap.Width, $bitmap.Height
	$data = $bitmap.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
	$bytes = New-Object byte[] ($data.Stride * $bitmap.Height)
	[System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
	$bitmap.UnlockBits($data)
	$minX = $bitmap.Width; $minY = $bitmap.Height; $maxX = -1; $maxY = -1
	for ($y = 0; $y -lt $bitmap.Height; $y += 2) {
		$row = $y * $data.Stride
		for ($x = 0; $x -lt $bitmap.Width; $x += 2) {
			if ($bytes[$row + $x * 4 + 3] -gt 16) {
				if ($x -lt $minX) { $minX = $x }
				if ($x -gt $maxX) { $maxX = $x }
				if ($y -lt $minY) { $minY = $y }
				if ($y -gt $maxY) { $maxY = $y }
			}
		}
	}
	return New-Object System.Drawing.Rectangle $minX, $minY, ($maxX - $minX + 2), ($maxY - $minY + 2)
}

function Save-Resized([string]$source, [string]$target, [int]$maxSide, [bool]$crop) {
	$original = [System.Drawing.Bitmap]::FromFile($source)
	try {
		$area = New-Object System.Drawing.Rectangle 0, 0, $original.Width, $original.Height
		if ($crop) { $area = Get-ContentBounds $original }
		$scale = [math]::Min(1.0, $maxSide / [math]::Max($area.Width, $area.Height))
		$width = [math]::Max(1, [int][math]::Round($area.Width * $scale))
		$height = [math]::Max(1, [int][math]::Round($area.Height * $scale))
		$result = New-Object System.Drawing.Bitmap $width, $height, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
		$graphics = [System.Drawing.Graphics]::FromImage($result)
		$graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
		$graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
		$graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
		$attributes = New-Object System.Drawing.Imaging.ImageAttributes
		$attributes.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
		$destination = New-Object System.Drawing.Rectangle 0, 0, $width, $height
		$graphics.DrawImage($original, $destination, $area.X, $area.Y, $area.Width, $area.Height, [System.Drawing.GraphicsUnit]::Pixel, $attributes)
		$graphics.Dispose()
		$result.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
		$result.Dispose()
		return "{0}x{1}" -f $width, $height
	} finally {
		$original.Dispose()
	}
}

$manifest = Get-Content (Join-Path $PSScriptRoot "images.json") -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($image in $manifest.images) {
	$root = if ($image.pack -eq "echo") { $EchoRoot } else { $IconsRoot }
	$source = Join-Path $root $image.source
	$target = Join-Path $imagesOut ($image.name + ".png")
	if ($OnlyMissing -and (Test-Path $target)) { continue }
	$crop = $false
	if ($image.PSObject.Properties.Name -contains "crop") { $crop = [bool]$image.crop }
	$size = Save-Resized $source $target ([int]$image.size) $crop
	"{0,-20} {1}" -f $image.name, $size
}

# Texturas de partículas: 512 px para las grandes y suaves, 256 para el resto
if ($OnlyMissing) { return }
$large = @("ring", "scan", "swirl", "glow", "smoke")
foreach ($file in Get-ChildItem (Join-Path $EchoRoot "vfx\textures") -Filter *.png) {
	$side = if ($large -contains $file.BaseName) { 512 } else { 256 }
	$size = Save-Resized $file.FullName (Join-Path $vfxOut $file.Name) $side $false
	"vfx/{0,-16} {1}" -f $file.BaseName, $size
}
