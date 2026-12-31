<#
.SYNOPSIS
  Cài bản TNP Vision dựng sẵn lên điện thoại đang cắm USB. Không cần Flutter, không build lại.
.DESCRIPTION
  Bấm đúp CAI_TNP_VISION.bat (cùng thư mục), hoặc:
    powershell -ExecutionPolicy Bypass -File cai_len_may.ps1 [-Apk duong_dan.apk]
  Không ghi -Apk thì lấy tệp TNP-Vision-*.apk mới nhất nằm cùng thư mục.
#>
param([string]$Apk, [string]$May)

$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ma = 'vn.nckh.tnpvision'
$maCu = 'vn.nckh.sgbe'

function Dung($t) { Write-Host ''; Write-Host $t -ForegroundColor Red; exit 1 }
function Hoi($t) { (Read-Host "$t (C = có, Enter = không)").Trim().ToLower() -in @('c', 'co', 'có', 'y') }

$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
if (-not (Test-Path $adb)) {
  $c = Get-Command adb -ErrorAction SilentlyContinue
  if (-not $c) { Dung 'Không thấy adb. Mở Android Studio > SDK Manager, cài "Android SDK Platform-Tools".' }
  $adb = $c.Source
}
if (-not $Apk) {
  $f = Get-ChildItem $PSScriptRoot -Filter 'TNP-Vision-*.apk' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $f) { Dung "Không thấy tệp TNP-Vision-*.apk trong $PSScriptRoot" }
  $Apk = $f.FullName
}
if (-not (Test-Path $Apk)) { Dung "Không thấy tệp $Apk" }
Write-Host "Bản cài: $([IO.Path]::GetFileName($Apk))" -ForegroundColor Cyan

# Chờ điện thoại, tối đa 2 phút
$dt = $May
$daNhac = ''
for ($i = 0; $i -lt 60 -and -not $dt; $i++) {
  $ds = @(& $adb devices 2>$null | Select-Object -Skip 1)
  $dt = $ds | Where-Object { $_ -match '\tdevice$' -and $_ -notmatch '^emulator-' } | ForEach-Object { ($_ -split "`t")[0] } | Select-Object -First 1
  if (-not $dt) {
    $nhac = if ($ds -match '\tunauthorized$') { 'Mở khóa điện thoại, bấm "Cho phép" ở hộp thoại Gỡ lỗi USB...' }
            else { 'Đang chờ điện thoại: cắm cáp và bật Gỡ lỗi USB (Tùy chọn nhà phát triển)...' }
    if ($nhac -ne $daNhac) { Write-Host $nhac -ForegroundColor Yellow; $daNhac = $nhac }
    Start-Sleep -Seconds 2
  }
}
if (-not $dt) { Dung 'Chưa thấy điện thoại. Thử cáp khác (cáp truyền dữ liệu) rồi chạy lại.' }
$ten = "$(& $adb -s $dt shell getprop ro.product.model)".Trim()
Write-Host "Điện thoại: $ten ($dt)"

function Cai { (& $adb -s $dt install -r $Apk 2>&1 | Out-String) }
Write-Host 'Đang cài, chờ khoảng nửa phút. Điện thoại Xiaomi có thể hỏi, bấm "Cài đặt"...'
$ra = Cai
if ($ra -match 'UPDATE_INCOMPATIBLE|VERSION_DOWNGRADE') {
  Write-Host 'Máy đang có một bản TNP Vision ký khóa khác hoặc mới hơn, không cài đè được.' -ForegroundColor Yellow
  if (-not (Hoi 'Gỡ bản đó rồi cài bản này? Cài đặt trong app sẽ về mặc định')) { Dung 'Chưa cài gì.' }
  & $adb -s $dt uninstall $ma | Out-Null
  $ra = Cai
}
if ($ra -notmatch 'Success') {
  if ($ra -match 'USER_RESTRICTED') {
    Dung 'Xiaomi đang chặn: vào Cài đặt > Cài đặt bổ sung > Tùy chọn nhà phát triển, bật "Cài đặt qua USB" (cần đăng nhập tài khoản Mi và có SIM), rồi chạy lại.'
  }
  if ($ra -match 'INSUFFICIENT_STORAGE') { Dung 'Điện thoại hết chỗ trống. Xóa bớt rồi chạy lại.' }
  if ($ra -match 'NO_MATCHING_ABIS') { Dung 'Điện thoại dùng chip 32 bit, bản này chỉ cho chip 64 bit. Dựng bằng tool\kiem_va_build.ps1 -CaiLenMay.' }
  Write-Host $ra
  Dung 'Cài không được, xem dòng lỗi ở trên.'
}
Write-Host 'Đã cài TNP Vision.' -ForegroundColor Green

if (@(& $adb -s $dt shell pm list packages $maCu) -match [regex]::Escape($maCu)) {
  if (Hoi 'Máy còn app SgBe cũ. Gỡ luôn để khỏi nhầm?') {
    & $adb -s $dt uninstall $maCu | Out-Null
    Write-Host 'Đã gỡ SgBe.'
  }
}
& $adb -s $dt shell am start -n "$ma/.MainActivity" | Out-Null
Write-Host 'Đã mở app trên điện thoại. Lần đầu app xin quyền camera, bấm Cho phép.' -ForegroundColor Green
exit 0
