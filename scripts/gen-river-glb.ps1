$ErrorActionPreference = "Stop"
$outPath = "D:\MemoryOfTheYellowRiver\entry\src\main\resources\rawfile\scene\yellow_river.glb"

# ---------- geometry ----------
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

# ground quad
$groundPos = [float[]]@(
  -30.0, 0.0, -25.0,
   30.0, 0.0, -25.0,
   30.0, 0.0,  25.0,
  -30.0, 0.0,  25.0
)
$groundIdx = [uint16[]]@(0, 1, 2, 0, 2, 3)

# river ribbon
$n = $river.Count
$centers = @()
for ($i = 0; $i -lt $n; $i++) {
  $centers += , (ToWorld $river[$i][0] $river[$i][1])
}
$halfW = 0.45
$riverPos = [float[]]::new($n * 6)
$riverIdx = [uint16[]]::new(($n - 1) * 6)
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
  $y = 0.05
  $riverPos[$i * 6 + 0] = $centers[$i][0] + $px
  $riverPos[$i * 6 + 1] = $y
  $riverPos[$i * 6 + 2] = $centers[$i][1] + $pz
  $riverPos[$i * 6 + 3] = $centers[$i][0] - $px
  $riverPos[$i * 6 + 4] = $y
  $riverPos[$i * 6 + 5] = $centers[$i][1] - $pz
}
for ($i = 0; $i -lt $n - 1; $i++) {
  $a = $i * 2; $b = $i * 2 + 1; $c = ($i + 1) * 2; $d = ($i + 1) * 2 + 1
  $riverIdx[$i * 6 + 0] = $a; $riverIdx[$i * 6 + 1] = $c; $riverIdx[$i * 6 + 2] = $b
  $riverIdx[$i * 6 + 3] = $b; $riverIdx[$i * 6 + 4] = $c; $riverIdx[$i * 6 + 5] = $d
}

# ---------- binary buffer ----------
$ms = New-Object System.IO.MemoryStream
function Pad4([long]$pos) { return (4 - ($pos % 4)) % 4 }
function WriteBytes($stream, [byte[]]$data) { $stream.Write($data, 0, $data.Length) }

$off = 0
$gpLen = $groundPos.Length * 4
$giLen = $groundIdx.Length * 2
$rpOff = $gpLen + $giLen + (Pad4 ($gpLen + $giLen))
$rpLen = $riverPos.Length * 4
$riOff = $rpOff + $rpLen + (Pad4 ($rpOff + $rpLen))
$riLen = $riverIdx.Length * 2
$total = $riOff + $riLen

WriteBytes $ms ([BitConverter]::GetBytes([single]0)) # placeholder, rewritten below
$ms.SetLength(0)

foreach ($v in $groundPos) { WriteBytes $ms ([BitConverter]::GetBytes([float]$v)) }
foreach ($v in $groundIdx) { WriteBytes $ms ([BitConverter]::GetBytes([uint16]$v)) }
$pad = Pad4 $ms.Length
for ($i = 0; $i -lt $pad; $i++) { WriteBytes $ms ([byte[]]@(0)) }
foreach ($v in $riverPos) { WriteBytes $ms ([BitConverter]::GetBytes([float]$v)) }
$pad = Pad4 $ms.Length
for ($i = 0; $i -lt $pad; $i++) { WriteBytes $ms ([byte[]]@(0)) }
foreach ($v in $riverIdx) { WriteBytes $ms ([BitConverter]::GetBytes([uint16]$v)) }
$bin = $ms.ToArray()

# ---------- min/max ----------
$gMinX = -30.0; $gMaxX = 30.0; $gMinZ = -25.0; $gMaxZ = 25.0
$rMinX = 1e9; $rMaxX = -1e9; $rMinZ = 1e9; $rMaxZ = -1e9
for ($i = 0; $i -lt $riverPos.Length; $i += 3) {
  $rMinX = [Math]::Min($rMinX, $riverPos[$i]); $rMaxX = [Math]::Max($rMaxX, $riverPos[$i])
  $rMinZ = [Math]::Min($rMinZ, $riverPos[$i + 2]); $rMaxZ = [Math]::Max($rMaxZ, $riverPos[$i + 2])
}

# ---------- gltf json ----------
$json = @"
{
  "asset": {"version": "2.0", "generator": "gen-river-glb"},
  "scene": 0,
  "scenes": [{"nodes": [0, 1]}],
  "nodes": [{"mesh": 0}, {"mesh": 1}],
  "meshes": [
    {"primitives": [{"attributes": {"POSITION": 0}, "indices": 1, "material": 0}]},
    {"primitives": [{"attributes": {"POSITION": 2}, "indices": 3, "material": 1}]}
  ],
  "materials": [
    {"pbrMetallicRoughness": {"baseColorFactor": [0.29, 0.33, 0.24, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.9}},
    {"pbrMetallicRoughness": {"baseColorFactor": [0.13, 0.42, 0.78, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.35}}
  ],
  "accessors": [
    {"bufferView": 0, "componentType": 5126, "count": 4, "type": "VEC3", "min": [-30.0, 0.0, -25.0], "max": [30.0, 0.0, 25.0]},
    {"bufferView": 1, "componentType": 5123, "count": 6, "type": "SCALAR", "min": [0], "max": [3]},
    {"bufferView": 2, "componentType": 5126, "count": $($riverPos.Length / 3), "type": "VEC3", "min": [$rMinX, 0.05, $rMinZ], "max": [$rMaxX, 0.05, $rMaxZ]},
    {"bufferView": 3, "componentType": 5123, "count": $($riverIdx.Length), "type": "SCALAR", "min": [0], "max": [$($riverPos.Length / 3 - 1)]}
  ],
  "bufferViews": [
    {"buffer": 0, "byteOffset": 0, "byteLength": $gpLen, "target": 34962},
    {"buffer": 0, "byteOffset": $gpLen, "byteLength": $giLen, "target": 34963},
    {"buffer": 0, "byteOffset": $rpOff, "byteLength": $rpLen, "target": 34962},
    {"buffer": 0, "byteOffset": $riOff, "byteLength": $riLen, "target": 34963}
  ],
  "buffers": [{"byteLength": $total}]
}
"@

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
Write-Host "GLB written: $outPath ($($readBack.Length) bytes)"
