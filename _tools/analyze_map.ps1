param([string]$Base = "d:/Товер_Дефенс/_extracted_graphics")
Add-Type -AssemblyName System.Drawing

function Analyze($path, $label) {
    $bmp = New-Object System.Drawing.Bitmap($path)
    "{0}: {1}x{2}" -f $label, $bmp.Width, $bmp.Height
    $wallMinX = 999999; $wallMinY = 999999; $wallMaxX = -1; $wallMaxY = -1; $wallN = 0
    $woodMinX = 999999; $woodMinY = 999999; $woodMaxX = -1; $woodMaxY = -1; $woodN = 0
    $colors = @{}
    for ($y = 0; $y -lt $bmp.Height; $y += 2) {
        for ($x = 0; $x -lt $bmp.Width; $x += 2) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.A -lt 128) { continue }
            $r = $c.R; $g = $c.G; $b = $c.B
            $key = ("{0:x2}{1:x2}{2:x2}" -f [int]($r/32)*32, [int]($g/32)*32, [int]($b/32)*32)
            if ($colors.ContainsKey($key)) { $colors[$key]++ } else { $colors[$key] = 1 }
            $mx = [Math]::Max($r, [Math]::Max($g, $b)); $mn = [Math]::Min($r, [Math]::Min($g, $b))
            if (($mx - $mn) -lt 26 -and 70 -le $mx -and $mx -le 205) {
                $wallN++
                if ($x -lt $wallMinX) { $wallMinX = $x }
                if ($y -lt $wallMinY) { $wallMinY = $y }
                if ($x -gt $wallMaxX) { $wallMaxX = $x }
                if ($y -gt $wallMaxY) { $wallMaxY = $y }
            } elseif ($r -gt 60 -and $r -gt $g -and $g -gt $b -and ($r - $b) -gt 25 -and $r -lt 200) {
                $woodN++
                if ($x -lt $woodMinX) { $woodMinX = $x }
                if ($y -lt $woodMinY) { $woodMinY = $y }
                if ($x -gt $woodMaxX) { $woodMaxX = $x }
                if ($y -gt $woodMaxY) { $woodMaxY = $y }
            }
        }
    }
    if ($wallN -gt 50) { "  gray-stone: n=$wallN bbox x[$wallMinX..$wallMaxX] y[$wallMinY..$wallMaxY]" }
    if ($woodN -gt 50) { "  wood:        n=$woodN bbox x[$woodMinX..$woodMaxX] y[$woodMinY..$woodMaxY]" }
    $top = $colors.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 8
    "  top: " + (($top | ForEach-Object { "#$($_.Key)($($_.Value))" }) -join " ")
    $bmp.Dispose()
}

Analyze "$Base/pixel_art_pack/pixel_native/map/castle_map.png" "castle_map"
Analyze "$Base/pixel_art_pack/pixel_native/map/castle_map_wood.png" "castle_map_wood"
Analyze "$Base/pixel_art_pack/pixel_native/units/archer_blue.png" "archer_blue"
Analyze "$Base/pixel_art_pack/pixel_native/structures/wall_segment.png" "wall_segment"
Analyze "$Base/pixel_art_pack/pixel_native/structures/gate_wood.png" "gate_wood"
Analyze "$Base/pixel_art_pack/pixel_native/structures/tower.png" "tower"
