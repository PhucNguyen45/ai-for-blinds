# Chạy trọn pipeline chưng cất bằng một lệnh: dựng dữ liệu -> huấn luyện E2B -> trả lời test (gốc + học trò) -> báo cáo.
# Mỗi đợt dữ liệu mới: xuất gói xuat_distill_vN rồi chạy lại với -Goi trỏ tới gói đó.
#
# Ví dụ (chạy thử nhỏ):
#   powershell -ExecutionPolicy Bypass -File ai\distill\chay.ps1 -Goi E:\dataset_khiem_thi\viblind_vqa\xuat_distill_v3 -Ten thu -Buoc 150
# Chạy đủ 1 epoch:
#   powershell -ExecutionPolicy Bypass -File ai\distill\chay.ps1 -Goi E:\dataset_khiem_thi\viblind_vqa\xuat_distill_v3 -Ten e2b_kd1
param(
    [Parameter(Mandatory = $true)][string]$Goi,
    [string]$Ten = "thu",
    [int]$Buoc = 0,            # 0 = theo -Epoch
    [double]$Epoch = 1,
    [int]$SoLuot = 200,        # số lượt test để chấm (0 = toàn bộ)
    [int]$ToiDa = 0,
    [double]$CatDau = 0,       # thêm bản hội thoại bắt đầu từ câu hỏi sau (chống lối tắt câu đầu = từ chối)           # chỉ lấy N hội thoại train (0 = tất cả)
    [string]$Python = "D:\sgbe-train\.venv\Scripts\python.exe",
    [string]$Goc = "D:\sgbe-train\distill",
    [string[]]$Them = @(),     # gói bổ sung chỉ thêm vào train (vd xuat_tong_hop của them_tong_hop.py)
    [switch]$BoQuaHuanLuyen,
    [switch]$NangLuc           # đo thêm bộ 5 năng lực (393 câu, ~20 phút mỗi mô hình)
)
$ErrorActionPreference = "Continue"  # stderr của python (cảnh báo Unsloth) không phải lỗi; kiểm bằng mã thoát
$env:HF_HOME = "D:\sgbe-train\hf_cache"
$env:HF_HUB_OFFLINE = "1"
$env:PYTHONIOENCODING = "utf-8"
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$tenGoi = (Split-Path -Leaf $Goi) + $(if ($Them.Count) { "_them" } else { "" })
$duLieu = Join-Path $Goc "$tenGoi\du_lieu"
$chay = Join-Path $Goc "$tenGoi\$Ten"

function Invoke-Buoc([string]$moTa, [string[]]$thamSo) {
    Write-Host "== $moTa  $(Get-Date -Format 'HH:mm:ss')"
    & $Python -X utf8 @thamSo
    if ($LASTEXITCODE -ne 0) { throw "Lỗi ở bước: $moTa (mã $LASTEXITCODE)" }
}

Invoke-Buoc "Dựng dữ liệu" @("$dir\chuan_bi.py", "--goi", $Goi, "--ra", $duLieu, "--toi-da", "$ToiDa", "--cat-dau", "$CatDau") + $(if ($Them.Count) { @("--them") + $Them } else { @() })
if (-not $BoQuaHuanLuyen) {
    Invoke-Buoc "Huấn luyện" @("$dir\huan_luyen.py", "--du-lieu", "$duLieu\train.jsonl", "--ra", $chay,
        "--buoc", "$Buoc", "--epoch", "$Epoch")
}
# E2B gốc chỉ phụ thuộc tập test nên dùng chung giữa các lần chạy của cùng gói.
$goc = Join-Path $Goc "$tenGoi\goc_$SoLuot.jsonl"
Invoke-Buoc "Trả lời test: E2B gốc" @("$dir\danh_gia.py", "--test", "$duLieu\test.jsonl", "--ra", $goc, "--so-luot", "$SoLuot")
Invoke-Buoc "Trả lời test: học trò" @("$dir\danh_gia.py", "--test", "$duLieu\test.jsonl", "--adapter", "$chay\lora",
    "--ra", "$chay\hoc_tro_$SoLuot.jsonl", "--so-luot", "$SoLuot")
Invoke-Buoc "Báo cáo" @("$dir\bao_cao.py", "--tep", "e2b_goc=$goc", "e2b_hoc_tro=$chay\hoc_tro_$SoLuot.jsonl",
    "--ra", "$chay\bao_cao.md", "--tieu-de", "Chưng cất E4B -> E2B: $tenGoi / $Ten")
if ($NangLuc) {
    $nlGoc = Join-Path $Goc "nang_luc_e2b_goc.jsonl"   # không phụ thuộc gói
    Invoke-Buoc "5 năng lực: E2B gốc" @("$dir\do_nang_luc.py", "chay", "--ra", $nlGoc)
    Invoke-Buoc "5 năng lực: học trò" @("$dir\do_nang_luc.py", "chay", "--adapter", "$chay\lora", "--ra", "$chay\nang_luc.jsonl")
    $tep = @("e2b_goc=$nlGoc", "e2b_hoc_tro=$chay\nang_luc.jsonl")
    $e4b = "E:\dataset_khiem_thi\danh_gia\nang_luc\ban_ghi\e4b_hpc.jsonl"
    if (Test-Path $e4b) { $tep += "e4b_app=$e4b" }
    Invoke-Buoc "5 năng lực: chấm" (@("$dir\do_nang_luc.py", "cham", "--ra", "$chay\nang_luc.md", "--tep") + $tep)
}
Write-Host "== XONG $(Get-Date -Format 'HH:mm:ss')  báo cáo: $chay\bao_cao.md"
