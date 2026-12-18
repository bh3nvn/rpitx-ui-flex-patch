#!/bin/bash
# flex_scan_frame.sh - 按帧号快速扫码（每帧批量发多个 capcode）
#
# 用法:
#   ./flex_scan_frame.sh <帧号 0-127> [起始组m] [最大capcode]
#   ./flex_scan_frame.sh <帧号> --from-cap <capcode>
#
# 帧内 capcode 布局: cap = 16*frame + 2048*m + r  (m=组 0.., r=0..15)
# 每帧批量放 BATCH(默认21) 个 capcode，呼机收到后在屏幕显示自己的 capcode。

set -u

FRAME="${1:-}"
if [[ -z "$FRAME" || ! "$FRAME" =~ ^[0-9]+$ || FRAME -gt 127 ]]; then
    echo "用法: $0 <帧号 0-127> [起始组m] [最大capcode]" >&2
    echo "      $0 <帧号> --from-cap <capcode>" >&2
    exit 1
fi
shift

FREQ="152.7750"       # 发射频率 MHz（或直接写 Hz），按需改
BATCH=21              # 每帧 capcode 数（上限 21）
LOG="flex_scan_frame${FRAME}.log"

BASE=$(( 16 * FRAME ))
STEP=2048
GROUP=16
START_M=0
MAX_CAP=2097151        # 21 位地址上限
FROM_CAP=""
START_M_SET=0
MAX_CAP_SET=0
ERS=0

# ---------- 参数解析 ----------
while (( $# > 0 )); do
    case "$1" in
        --from-cap)
            [[ -n "${2:-}" && "$2" =~ ^[0-9]+$ ]] || { echo "错误: --from-cap 需要整数" >&2; exit 1; }
            FROM_CAP="$2"; shift 2 ;;
        --ers)
            ERS=1; shift ;;
        --*)
            echo "错误: 未知选项 $1" >&2; exit 1 ;;
        *)
            [[ "$1" =~ ^[0-9]+$ ]] || { echo "错误: 参数必须是整数" >&2; exit 1; }
            if (( ! START_M_SET )); then START_M="$1"; START_M_SET=1
            elif (( ! MAX_CAP_SET )); then MAX_CAP="$1"; MAX_CAP_SET=1
            else echo "错误: 多余参数 $1" >&2; exit 1; fi
            shift ;;
    esac
done

# --from-cap 定位到最近组
if [[ -n "$FROM_CAP" ]]; then
    if (( FROM_CAP <= BASE )); then START_M=0
    else START_M=$(( (FROM_CAP - BASE) / STEP )); fi
fi

echo "帧=$FRAME BASE=$BASE STEP=$STEP 批量=$BATCH 上限=$MAX_CAP 起始组=$START_M" | tee "$LOG"

# MHz -> Hz 转换（和 flex-ui.sh 一致：<100000 视为 MHz，否则视为 Hz）
if [[ "$FREQ" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    FREQ_HZ=$(awk -v f="$FREQ" 'BEGIN { if (f < 100000) printf "%.0f", f * 1000000; else printf "%.0f", f }')
else
    FREQ_HZ="$FREQ"
fi

send_batch() {
    (( ${#batch[@]} == 0 )) && return
    local args=(--freq "$FREQ_HZ" --scan-frame "$FRAME" --invert)
    (( ERS )) && args+=(--ers)
    for cap in "${batch[@]}"; do args+=(--scan-cap "$cap"); done
    echo "$(date '+%H:%M:%S') 发 ${#batch[@]} 个: ${batch[0]} ~ ${batch[-1]}" | tee -a "$LOG"
    sudo piflex "${args[@]}" 2>&1 | tee -a "$LOG"
    batch=()
}

batch=()
total=0
for (( m=START_M; ; m++ )); do
    gstart=$(( BASE + STEP * m ))
    (( gstart > MAX_CAP )) && break
    for (( r=0; r<GROUP; r++ )); do
        addr=$(( gstart + r ))
        (( addr > MAX_CAP )) && break
        batch+=("$addr")
        total=$((total+1))
        (( ${#batch[@]} >= BATCH )) && send_batch
    done
done
send_batch

echo "完成: 帧 $FRAME 共发送 $total 个 capcode，日志 $LOG" | tee -a "$LOG"
