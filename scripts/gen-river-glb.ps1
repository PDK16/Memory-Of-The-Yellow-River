$ErrorActionPreference = "Stop"
$outPath = "D:\MemoryOfTheYellowRiver\entry\src\main\resources\rawfile\scene\yellow_river.glb"
$sitesPath = "D:\MemoryOfTheYellowRiver\entry\src\main\resources\rawfile\sites_seed.json"

# ---------- geo helpers ----------
$river = @(
  @(110.35, 34.55), @(111.10, 34.72), @(111.35, 34.80), @(112.45, 34.92),
  @(113.30, 34.95), @(113.65, 34.95), @(114.40, 34.90), @(114.85, 34.90),
  @(115.20, 35.20), @(115.55, 35.60), @(115.85, 35.95)
)
function ToWorld([double]$lng, [double]$lat) {
  $x = ($lng - 113.1) * 10.0
  $z = (35.25 - $lat) * 10.0
  return @($x, $z)
}
$centers = @()
foreach ($p in $river) { $centers += , (ToWorld $p[0] $p[1]) }

function DistToSeg([double]$px, [double]$pz, [double]$ax, [double]$az, [double]$bx, [double]$bz) {
  $abx = $bx - $ax; $abz = $bz - $az
  $apx = $px - $ax; $apz = $pz - $az
  $denom = $abx * $abx + $abz * $abz
  if ($denom -lt 1e-12) { return [Math]::Sqrt($apx * $apx + $apz * $apz) }
  $t = ($apx * $abx + $apz * $abz) / $denom
  if ($t -lt 0) { $t = 0 } elseif ($t -gt 1) { $t = 1 }
  $qx = $ax + $t * $abx; $qz = $az + $t * $abz
  return [Math]::Sqrt(($px - $qx) * ($px - $qx) + ($pz - $qz) * ($pz - $qz))
}
function RiverDist([double]$x, [double]$z) {
  $best = 1e18
  for ($i = 0; $i -lt ($centers.Count - 1); $i++) {
    $d = DistToSeg $x $z $centers[$i][0] $centers[$i][1] $centers[$i + 1][0] $centers[$i + 1][1]
    if ($d -lt $best) { $best = $d }
  }
  return $best
}
# gentle loess hills, flattened near the river; ridge boosts west (太行/黄土塬) and south (伏牛山)
function TerrainH([double]$x, [double]$z, [double]$rd) {
  $f = ($rd - 2.2) / 6.0
  if ($f -lt 0) { $f = 0 } elseif ($f -gt 1) { $f = 1 }
  $h = 1.5 * [Math]::Sin($x * 0.28 + 1.7) * [Math]::Cos($z * 0.33) + 1.0 * [Math]::Sin(($x + $z) * 0.21)
  if ($h -lt 0) { $h = 0 }
  if ($x -lt -14) { $h += (-14 - $x) * 0.20 }
  if ($z -gt 13) { $h += ($z - 13) * 0.16 }
  return $h * $f
}

# ---------- mesh registry ----------
$script:meshDefs = @()
function Add-Mesh([float[]]$pos, [uint16[]]$idx) {
  $script:meshDefs += , @{ pos = $pos; idx = $idx; posOff = [long]0; idxOff = [long]0 }
}

# ---------- mesh 0: terrain grid ----------
$cols = 25; $rows = 21
$tPos = [float[]]::new($cols * $rows * 3)
$vi = 0
for ($r = 0; $r -lt $rows; $r++) {
  $z = -25.0 + $r * 2.5
  for ($c = 0; $c -lt $cols; $c++) {
    $x = -30.0 + $c * 2.5
    $h = TerrainH $x $z (RiverDist $x $z)
    $tPos[$vi * 3 + 0] = [float]$x
    $tPos[$vi * 3 + 1] = [float]$h
    $tPos[$vi * 3 + 2] = [float]$z
    $vi++
  }
}
$tIdx = [uint16[]]::new(($cols - 1) * ($rows - 1) * 6)
$k = 0
for ($r = 0; $r -lt ($rows - 1); $r++) {
  for ($c = 0; $c -lt ($cols - 1); $c++) {
    $a = $r * $cols + $c; $b = $a + 1
    $cc = ($r + 1) * $cols + $c; $d = $cc + 1
    $tIdx[$k++] = $a; $tIdx[$k++] = $b; $tIdx[$k++] = $d
    $tIdx[$k++] = $a; $tIdx[$k++] = $d; $tIdx[$k++] = $cc
  }
}
Add-Mesh $tPos $tIdx

# ---------- mesh 1/2: bank + river ribbons ----------
$n = $centers.Count
function BuildRibbon([double]$halfW, [double]$y) {
  $pos = [float[]]::new($n * 6)
  $idx = [uint16[]]::new(($n - 1) * 6)
  for ($i = 0; $i -lt $n; $i++) {
    if ($i -lt $n - 1) {
      $dx = $centers[$i + 1][0] - $centers[$i][0]
      $dz = $centers[$i + 1][1] - $centers[$i][1]
    } else {
      $dx = $centers[$i][0] - $centers[$i - 1][0]
      $dz = $centers[$i][1] - $centers[$i - 1][1]
    }
    $len = [Math]::Sqrt($dx * $dx + $dz * $dz)
    $dx /= $len; $dz /= $len
    $px = -$dz * $halfW
    $pz = $dx * $halfW
    $pos[$i * 6 + 0] = [float]($centers[$i][0] + $px)
    $pos[$i * 6 + 1] = [float]$y
    $pos[$i * 6 + 2] = [float]($centers[$i][1] + $pz)
    $pos[$i * 6 + 3] = [float]($centers[$i][0] - $px)
    $pos[$i * 6 + 4] = [float]$y
    $pos[$i * 6 + 5] = [float]($centers[$i][1] - $pz)
  }
  for ($i = 0; $i -lt ($n - 1); $i++) {
    $a = $i * 2; $b = $i * 2 + 1; $c2 = ($i + 1) * 2; $d2 = ($i + 1) * 2 + 1
    $idx[$i * 6 + 0] = $a; $idx[$i * 6 + 1] = $c2; $idx[$i * 6 + 2] = $b
    $idx[$i * 6 + 3] = $b; $idx[$i * 6 + 4] = $c2; $idx[$i * 6 + 5] = $d2
  }
  return @{ pos = $pos; idx = $idx }
}
$bank = BuildRibbon 1.6 0.02
Add-Mesh $bank.pos $bank.idx
$riv = BuildRibbon 0.7 0.06
Add-Mesh $riv.pos $riv.idx

# ---------- mesh 3: site pillars from seed data ----------
$sites = Get-Content $sitesPath -Raw -Encoding UTF8 | ConvertFrom-Json
$pPos = [float[]]::new($sites.Count * 24)
$pIdx = [uint16[]]::new($sites.Count * 30)
$vi = 0; $ii = 0; $base = 0
foreach ($s in $sites) {
  $w = ToWorld ([double]$s.lng) ([double]$s.lat)
  $x = $w[0]; $z = $w[1]
  $h0 = TerrainH $x $z (RiverDist $x $z)
  $top = $h0 + 1.3
  $hb = 0.34; $ht = 0.20
  # bottom 4 (CCW from above), top 4 (tapered)
  $pPos[$vi * 3 + 0]  = [float]($x - $hb); $pPos[$vi * 3 + 1]  = [float]$h0;  $pPos[$vi * 3 + 2]  = [float]($z - $hb)
  $pPos[($vi + 1) * 3 + 0] = [float]($x + $hb); $pPos[($vi + 1) * 3 + 1] = [float]$h0;  $pPos[($vi + 1) * 3 + 2] = [float]($z - $hb)
  $pPos[($vi + 2) * 3 + 0] = [float]($x + $hb); $pPos[($vi + 2) * 3 + 1] = [float]$h0;  $pPos[($vi + 2) * 3 + 2] = [float]($z + $hb)
  $pPos[($vi + 3) * 3 + 0] = [float]($x - $hb); $pPos[($vi + 3) * 3 + 1] = [float]$h0;  $pPos[($vi + 3) * 3 + 2] = [float]($z + $hb)
  $pPos[($vi + 4) * 3 + 0] = [float]($x - $ht); $pPos[($vi + 4) * 3 + 1] = [float]$top; $pPos[($vi + 4) * 3 + 2] = [float]($z - $ht)
  $pPos[($vi + 5) * 3 + 0] = [float]($x + $ht); $pPos[($vi + 5) * 3 + 1] = [float]$top; $pPos[($vi + 5) * 3 + 2] = [float]($z - $ht)
  $pPos[($vi + 6) * 3 + 0] = [float]($x + $ht); $pPos[($vi + 6) * 3 + 1] = [float]$top; $pPos[($vi + 6) * 3 + 2] = [float]($z + $ht)
  $pPos[($vi + 7) * 3 + 0] = [float]($x - $ht); $pPos[($vi + 7) * 3 + 1] = [float]$top; $pPos[($vi + 7) * 3 + 2] = [float]($z + $ht)
  $b0 = $base; $b1 = $base + 1; $b2 = $base + 2; $b3 = $base + 3
  $t0 = $base + 4; $t1 = $base + 5; $t2 = $base + 6; $t3 = $base + 7
  $side = @(
    $b0, $b1, $t1,  $b0, $t1, $t0,
    $b1, $b2, $t2,  $b1, $t2, $t1,
    $b2, $b3, $t3,  $b2, $t3, $t2,
    $b3, $b0, $t0,  $b3, $t0, $t3,
    $t0, $t1, $t2,  $t0, $t2, $t3
  )
  foreach ($v in $side) { $pIdx[$ii++] = [uint16]$v }
  $vi += 8; $base += 8
}
Add-Mesh $pPos $pIdx

Write-Host "meshes=$($script:meshDefs.Count) sites=$($sites.Count)"

# ---------- binary buffer ----------
$ms = New-Object System.IO.MemoryStream
function Pad4([long]$pos) { return (4 - ($pos % 4)) % 4 }
function WriteBytes($stream, [byte[]]$data) { $stream.Write($data, 0, $data.Length) }

$offset = [long]0
foreach ($m in $script:meshDefs) {
  $m.posOff = $offset
  $offset += $m.pos.Length * 4
  $offset += Pad4 $offset
  $m.idxOff = $offset
  $offset += $m.idx.Length * 2
  $offset += Pad4 $offset
}
$total = $offset

foreach ($m in $script:meshDefs) {
  foreach ($v in $m.pos) { WriteBytes $ms ([BitConverter]::GetBytes([float]$v)) }
  $pad = Pad4 $ms.Length
  for ($i = 0; $i -lt $pad; $i++) { WriteBytes $ms ([byte[]]@(0)) }
  foreach ($v in $m.idx) { WriteBytes $ms ([BitConverter]::GetBytes([uint16]$v)) }
  $pad = Pad4 $ms.Length
  for ($i = 0; $i -lt $pad; $i++) { WriteBytes $ms ([byte[]]@(0)) }
}
$bin = $ms.ToArray()

# ---------- gltf json ----------
function F2S([double]$v) { return $v.ToString("R", [System.Globalization.CultureInfo]::InvariantCulture) }
function PosMinMaxStr([float[]]$pos) {
  $mn = @(1e18, 1e18, 1e18); $mx = @(-1e18, -1e18, -1e18)
  for ($i = 0; $i -lt $pos.Length; $i += 3) {
    for ($j = 0; $j -lt 3; $j++) {
      if ($pos[$i + $j] -lt $mn[$j]) { $mn[$j] = $pos[$i + $j] }
      if ($pos[$i + $j] -gt $mx[$j]) { $mx[$j] = $pos[$i + $j] }
    }
  }
  $mnStr = (F2S $mn[0]) + ", " + (F2S $mn[1]) + ", " + (F2S $mn[2])
  $mxStr = (F2S $mx[0]) + ", " + (F2S $mx[1]) + ", " + (F2S $mx[2])
  return @{ mn = $mnStr; mx = $mxStr }
}

$accParts = @(); $bvParts = @(); $meshParts = @(); $nodeParts = @()
for ($i = 0; $i -lt $script:meshDefs.Count; $i++) {
  $m = $script:meshDefs[$i]
  $mm = PosMinMaxStr $m.pos
  $accParts += "{`"bufferView`": $(2 * $i), `"componentType`": 5126, `"count`": $($m.pos.Length / 3), `"type`": `"VEC3`", `"min`": [$($mm.mn)], `"max`": [$($mm.mx)]}"
  $accParts += "{`"bufferView`": $(2 * $i + 1), `"componentType`": 5123, `"count`": $($m.idx.Length), `"type`": `"SCALAR`", `"min`": [0], `"max`": [$($m.pos.Length / 3 - 1)]}"
  $bvParts += "{`"buffer`": 0, `"byteOffset`": $($m.posOff), `"byteLength`": $($m.pos.Length * 4), `"target`": 34962}"
  $bvParts += "{`"buffer`": 0, `"byteOffset`": $($m.idxOff), `"byteLength`": $($m.idx.Length * 2), `"target`": 34963}"
  $meshParts += "{`"primitives`": [{`"attributes`": {`"POSITION`": $(2 * $i)}, `"indices`": $(2 * $i + 1), `"material`": $i}]}"
  $nodeParts += "{`"mesh`": $i}"
}
$matParts = @(
  '{''pbrMetallicRoughness'': {''baseColorFactor'': [0.55, 0.52, 0.36, 1.0], ''metallicFactor'': 0.0, ''roughnessFactor'': 1.0}}',
  '{''pbrMetallicRoughness'': {''baseColorFactor'': [0.80, 0.72, 0.52, 1.0], ''metallicFactor'': 0.0, ''roughnessFactor'': 0.95}}',
  '{''pbrMetallicRoughness'': {''baseColorFactor'': [0.13, 0.42, 0.78, 1.0], ''metallicFactor'': 0.0, ''roughnessFactor'': 0.3}}',
  '{''pbrMetallicRoughness'': {''baseColorFactor'': [0.85, 0.32, 0.18, 1.0], ''metallicFactor'': 0.0, ''roughnessFactor'': 0.8}}'
)
$nodeIds = (@(0..($script:meshDefs.Count - 1)) -join ", ")

$json = "{`"asset`": {`"version`": `"2.0`", `"generator`": `"gen-river-glb v2`"}, `"scene`": 0, " +
  "`"scenes`": [{`"nodes`": [$nodeIds]}], " +
  "`"nodes`": [$($nodeParts -join ', ')], " +
  "`"meshes`": [$($meshParts -join ', ')], " +
  "`"materials`": [$($matParts -join ', ')], " +
  "`"accessors`": [$($accParts -join ', ')], " +
  "`"bufferViews`": [$($bvParts -join ', ')], " +
  "`"buffers`": [{`"byteLength`": $total}]}" + " "

$jsonBytes = [System.Text.Encoding]::UTF8.GetBytes($json)
$jsonPad = (4 - ($jsonBytes.Length % 4)) % 4
$jsonLen = $jsonBytes.Length + $jsonPad

$totalFile = 12 + 8 + $jsonLen + 8 + $bin.Length

$out = New-Object System.IO.MemoryStream
WriteBytes $out ([BitConverter]::GetBytes([uint32]0x46546C67))
WriteBytes $out ([BitConverter]::GetBytes([uint32]2))
WriteBytes $out ([BitConverter]::GetBytes([uint32]$totalFile))
WriteBytes $out ([BitConverter]::GetBytes([uint32]$jsonLen))
WriteBytes $out ([BitConverter]::GetBytes([uint32]0x4E4F534A))
WriteBytes $out $jsonBytes
for ($i = 0; $i -lt $jsonPad; $i++) { WriteBytes $out ([byte[]]@(0x20)) }
WriteBytes $out ([BitConverter]::GetBytes([uint32]$bin.Length))
WriteBytes $out ([BitConverter]::GetBytes([uint32]0x004E4942))
WriteBytes $out $bin

$bytes = $out.ToArray()
[System.IO.File]::WriteAllBytes($outPath, $bytes)

# ---------- verify ----------
$readBack = [System.IO.File]::ReadAllBytes($outPath)
$magic = [System.Text.Encoding]::ASCII.GetString($readBack[0..3])
$ver = [BitConverter]::ToUInt32($readBack, 4)
$lenField = [BitConverter]::ToUInt32($readBack, 8)
Write-Host "magic=$magic version=$ver lengthField=$lenField actual=$($readBack.Length)"
if ($magic -ne "glTF" -or $ver -ne 2 -or $lenField -ne $readBack.Length) {
  throw "GLB header verification failed"
}
# parse the embedded JSON chunk to validate structure
$chunkLen = [BitConverter]::ToUInt32($readBack, 12)
$jsonText = [System.Text.Encoding]::UTF8.GetString($readBack, 20, $chunkLen).Trim()
$null = $jsonText | ConvertFrom-Json
Write-Host "GLB JSON valid, written: $outPath ($($readBack.Length) bytes)"
