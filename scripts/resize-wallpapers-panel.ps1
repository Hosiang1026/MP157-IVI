Add-Type -AssemblyName System.Drawing
$dir = Join-Path $PSScriptRoot "..\assets\wallpapers"
$tw = 1024
$th = 600
Get-ChildItem $dir -Filter *.jpg | ForEach-Object {
    $img = [System.Drawing.Image]::FromFile($_.FullName)
    $before = $_.Length
    $scale = [Math]::Max($tw / $img.Width, $th / $img.Height)
    $rw = [int][Math]::Ceiling($img.Width * $scale)
    $rh = [int][Math]::Ceiling($img.Height * $scale)
    $tmpBmp = New-Object System.Drawing.Bitmap $rw, $rh
    $g1 = [System.Drawing.Graphics]::FromImage($tmpBmp)
    $g1.InterpolationMode = "HighQualityBicubic"
    $g1.PixelOffsetMode = "HighQuality"
    $g1.CompositingQuality = "HighQuality"
    $g1.SmoothingMode = "HighQuality"
    $g1.DrawImage($img, 0, 0, $rw, $rh)
    $img.Dispose()
    $g1.Dispose()
    $x = [int](($rw - $tw) / 2)
    $y = [int](($rh - $th) / 2)
    $rect = New-Object System.Drawing.Rectangle $x, $y, $tw, $th
    $out = $tmpBmp.Clone($rect, $tmpBmp.PixelFormat)
    $tmpBmp.Dispose()
    $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
    $enc = New-Object System.Drawing.Imaging.EncoderParameters 1
    $enc.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, 95L)
    $tmp = "$($_.FullName).tmp.jpg"
    $out.Save($tmp, $codec, $enc)
    $out.Dispose()
    Move-Item -Force $tmp $_.FullName
    Write-Output "$($_.Name) $before -> $((Get-Item $_.FullName).Length)"
}
