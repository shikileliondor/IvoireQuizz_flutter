param([string]$Root)
Add-Type -AssemblyName System.Drawing
$out = Join-Path $Root 'docs/play-store-assets'

# 1. Icone 512 x 512 (PNG 32 bits)
$src = [System.Drawing.Image]::FromFile((Join-Path $Root 'assets/icon/app_icon.png'))
$icon = New-Object System.Drawing.Bitmap 512, 512, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($icon)
$g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'HighQuality'; $g.PixelOffsetMode = 'HighQuality'
$g.Clear([System.Drawing.Color]::White)
$g.DrawImage($src, 0, 0, 512, 512)
$g.Dispose(); $icon.Save((Join-Path $out 'icone-512.png'), [System.Drawing.Imaging.ImageFormat]::Png); $icon.Dispose(); $src.Dispose()

# 2. Image de presentation 1024 x 500
$w = 1024; $h = 500
$bmp = New-Object System.Drawing.Bitmap $w, $h, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
$rect = New-Object System.Drawing.Rectangle 0, 0, $w, $h
$orange = [System.Drawing.Color]::FromArgb(255, 0xF7, 0x7F, 0x00)
$deep = [System.Drawing.Color]::FromArgb(255, 0xE0, 0x5A, 0x00)
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $orange, $deep, 20.0
$g.FillRectangle($bg, $rect)
# Bande vert-blanc-orange discrete en bas
$green = [System.Drawing.Color]::FromArgb(255, 0x00, 0x9E, 0x60)
$g.FillRectangle((New-Object System.Drawing.SolidBrush $green), 0, ($h - 14), $w, 14)
# Cercle clair derriere la mascotte
$halo = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(45, 255, 255, 255))
$g.FillEllipse($halo, 640, 40, 400, 400)
# Mascotte
$m = [System.Drawing.Image]::FromFile((Join-Path $Root 'assets/mascot/effobi_victoire.png'))
$mh = 400; $mw = [int]($m.Width * $mh / $m.Height)
$g.DrawImage($m, (842 - [int]($mw / 2)), 42, $mw, $mh)
$m.Dispose()
# Textes
$white = [System.Drawing.Brushes]::White
$titleFont = New-Object System.Drawing.Font 'Segoe UI Black', 76, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$subFont = New-Object System.Drawing.Font 'Segoe UI', 34, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$tagFont = New-Object System.Drawing.Font 'Segoe UI', 26, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString('IvoireQuiz', $titleFont, $white, 56, 120)
$g.DrawString('Le quiz de la culture ivoirienne', $subFont, $white, 62, 225)
$soft = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(235, 255, 255, 255))
$dot = [string][char]0x00B7; $e = [string][char]0x00E9
$g.DrawString("Campagne  $dot  Ligue  $dot  D$($e)fis entre amis", $tagFont, $soft, 62, 300)
$g.Dispose()
$bmp.Save((Join-Path $out 'image-presentation-1024x500.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
Get-ChildItem $out | Select-Object Name, Length
