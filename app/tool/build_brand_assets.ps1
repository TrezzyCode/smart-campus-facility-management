# Export platform icon sizes from the approved transparent mark. Run from app/.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$projectRoot = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $projectRoot 'assets/brand/uniserve_mark.png'
$mark = [System.Drawing.Bitmap]::new($sourcePath)

function Export-BrandPng {
    param(
        [string]$RelativePath,
        [int]$Size,
        [double]$Inset = 0.08,
        [bool]$Opaque = $true
    )

    $target = Join-Path $projectRoot $RelativePath
    $folder = Split-Path -Parent $target
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $bitmap = [System.Drawing.Bitmap]::new(
        $Size, $Size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb
    )
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear($(if ($Opaque) {
            [System.Drawing.Color]::FromArgb(255, 248, 246, 242)
        } else {
            [System.Drawing.Color]::Transparent
        }))
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $margin = [int][Math]::Round($Size * $Inset)
        $rect = [System.Drawing.Rectangle]::new(
            $margin, $margin, $Size - 2 * $margin, $Size - 2 * $margin
        )
        $graphics.DrawImage($mark, $rect)
        $bitmap.Save($target, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

try {
    Export-BrandPng 'android/app/src/main/res/drawable-nodpi/uniserve_logo.png' 512 0
    Export-BrandPng 'android/app/src/main/res/drawable-nodpi/smart_campus_logo.png' 512 0
    Export-BrandPng 'android/app/src/main/res/drawable-nodpi/startup_mark.png' 432 0.08 $false
    Export-BrandPng 'android/app/src/main/res/drawable-night-nodpi/startup_mark.png' 432 0.08 $false
    foreach ($entry in @(
        @('mdpi', 48), @('hdpi', 72), @('xhdpi', 96),
        @('xxhdpi', 144), @('xxxhdpi', 192)
    )) {
        Export-BrandPng "android/app/src/main/res/mipmap-$($entry[0])/ic_launcher.png" $entry[1] 0
    }
    Export-BrandPng 'web/favicon.png' 48 0
    Export-BrandPng 'web/icons/Icon-192.png' 192 0
    Export-BrandPng 'web/icons/Icon-512.png' 512 0
    Export-BrandPng 'web/icons/Icon-maskable-192.png' 192 0.20
    Export-BrandPng 'web/icons/Icon-maskable-512.png' 512 0.20
    Export-BrandPng 'promo/public/uniserve-logo.png' 512 0
    Copy-Item -LiteralPath $sourcePath -Destination (
        Join-Path $projectRoot 'design/showcase-react/public/uniserve_mark.png'
    ) -Force
} finally {
    $mark.Dispose()
}
