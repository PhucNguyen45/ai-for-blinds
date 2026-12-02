#!/bin/sh
# Bản Linux (HPC) của chay.ps1: dựng dữ liệu -> huấn luyện E2B -> trả lời test (gốc + học trò) -> báo cáo [-> 5 năng lực].
# Venv, không docker. Mỗi đợt dữ liệu mới: chép gói xuat_distill_vN lên rồi chạy lại với GOI mới.
#
#   GPU=1 GOI=~/sgbe/distill/data/viblind_vqa/xuat_distill_v3 TEN=kd1 sh ai/distill/chay.sh
#
# CAT_DAU=0.5: thêm bản hội thoại bắt đầu từ câu hỏi sau (chống lối tắt câu đầu = từ chối)
# THEM="<gói bổ sung> ..." (vd xuat_tong_hop của them_tong_hop.py, chỉ thêm vào train)
# HAU_TO=them4: hậu tố thư mục kết quả khi đổi gói THEM, để không ghi đè du_lieu của đợt trước
# KHOA=1: chấm thêm bộ đo khóa kín ($SGBE_DATA/danh_gia/khoa_v1), chỉ đọc điểm tổng
# Biến (mặc định): GPU=1  TEN=thu  BUOC=0 (0 = theo EPOCH)  EPOCH=1  SO_LUOT=200  TOI_DA=0  NANG_LUC=0
#   PY=~/sgbe/distill/.venv/bin/python  GOC=~/sgbe/distill/ket_qua  SGBE_DATA=~/sgbe/distill/data
set -e
: "${GOI:?đặt GOI=<thư mục gói xuat_distill_vN>}"
GPU=${GPU:-1}; TEN=${TEN:-thu}; BUOC=${BUOC:-0}; EPOCH=${EPOCH:-1}; SO_LUOT=${SO_LUOT:-200}; TOI_DA=${TOI_DA:-0}
NANG_LUC=${NANG_LUC:-0}
PY=${PY:-$HOME/sgbe/distill/.venv/bin/python}; GOC=${GOC:-$HOME/sgbe/distill/ket_qua}
export SGBE_DATA=${SGBE_DATA:-$HOME/sgbe/distill/data}
DIR=$(cd "$(dirname "$0")" && pwd)
TEN_GOI=$(basename "$GOI")${THEM:+_${HAU_TO:-them}}; DU_LIEU=$GOC/$TEN_GOI/du_lieu; CHAY=$GOC/$TEN_GOI/$TEN

# GPU dùng chung: không chạy nếu GPU đã có tiến trình chiếm > 1 GB (người khác đang dùng).
DUNG=$(nvidia-smi -i "$GPU" --query-gpu=memory.used --format=csv,noheader,nounits)
if [ "$DUNG" -gt 1024 ] && [ "${BO_KIEM_GPU:-0}" != 1 ]; then
  echo "GPU$GPU đang dùng ${DUNG} MiB, có thể của người khác. Chọn GPU khác hoặc BO_KIEM_GPU=1." >&2; exit 1
fi
export CUDA_VISIBLE_DEVICES=$GPU PYTHONIOENCODING=utf-8

buoc() { echo "== $1  $(date +%H:%M:%S)"; shift; "$PY" -X utf8 "$@"; }

# shellcheck disable=SC2086
buoc "Dựng dữ liệu" "$DIR/chuan_bi.py" --goi "$GOI" --ra "$DU_LIEU" --toi-da "$TOI_DA" --cat-dau "${CAT_DAU:-0}" ${THEM:+--them $THEM}
[ "${BO_QUA_HUAN_LUYEN:-0}" = 1 ] || \
  buoc "Huấn luyện" "$DIR/huan_luyen.py" --du-lieu "$DU_LIEU/train.jsonl" --ra "$CHAY" --buoc "$BUOC" --epoch "$EPOCH"
GOC_TL=$GOC/$TEN_GOI/goc_$SO_LUOT.jsonl
buoc "Trả lời test: E2B gốc" "$DIR/danh_gia.py" --test "$DU_LIEU/test.jsonl" --ra "$GOC_TL" --so-luot "$SO_LUOT"
buoc "Trả lời test: học trò" "$DIR/danh_gia.py" --test "$DU_LIEU/test.jsonl" --adapter "$CHAY/lora" \
  --ra "$CHAY/hoc_tro_$SO_LUOT.jsonl" --so-luot "$SO_LUOT"
buoc "Báo cáo" "$DIR/bao_cao.py" --tep "e2b_goc=$GOC_TL" "e2b_hoc_tro=$CHAY/hoc_tro_$SO_LUOT.jsonl" \
  --ra "$CHAY/bao_cao.md" --tieu-de "Chưng cất E4B -> E2B: $TEN_GOI / $TEN"
if [ "$NANG_LUC" = 1 ]; then
  buoc "5 năng lực: E2B gốc" "$DIR/do_nang_luc.py" chay --ra "$GOC/nang_luc_e2b_goc.jsonl"
  buoc "5 năng lực: học trò" "$DIR/do_nang_luc.py" chay --adapter "$CHAY/lora" --ra "$CHAY/nang_luc.jsonl"
  E4B=$SGBE_DATA/danh_gia/nang_luc/ban_ghi/e4b_hpc.jsonl
  set -- "e2b_goc=$GOC/nang_luc_e2b_goc.jsonl" "e2b_hoc_tro=$CHAY/nang_luc.jsonl"
  [ -f "$E4B" ] && set -- "$@" "e4b_app=$E4B"
  buoc "5 năng lực: chấm" "$DIR/do_nang_luc.py" cham --ra "$CHAY/nang_luc.md" --tep "$@"
fi
if [ "${KHOA:-0}" = 1 ]; then
  BK=danh_gia/khoa_v1/bo_do.jsonl
  buoc "Khóa kín: E2B gốc" "$DIR/do_nang_luc.py" chay --bo "$BK" --ra "$GOC/khoa_v1_e2b_goc.jsonl"
  buoc "Khóa kín: học trò" "$DIR/do_nang_luc.py" chay --bo "$BK" --adapter "$CHAY/lora" --ra "$CHAY/khoa_v1.jsonl"
  buoc "Khóa kín: chấm" "$DIR/do_nang_luc.py" cham --bo "$BK" --ra "$CHAY/khoa_v1.md"     --tep "e2b_goc=$GOC/khoa_v1_e2b_goc.jsonl" "e2b_hoc_tro=$CHAY/khoa_v1.jsonl"
fi
echo "== XONG $(date +%H:%M:%S)  báo cáo: $CHAY/bao_cao.md"
