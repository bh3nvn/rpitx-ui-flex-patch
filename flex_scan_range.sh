#!/bin/bash
# flex_scan_range.sh - 在 capcode 范围内扫码（自动按帧分组）
#
# 用法:
#   ./flex_scan_range.sh <起始capcode> <结束capcode> [--ers]
#
# 说明:
#   寻呼机的帧号 = (capcode >> 4) & 0x7F。连续 capcode 每 16 个换一帧。
#   本脚本遍历 [起始, 结束] 范围内的每个 capcode，自动按帧分组，
#   每帧发一个扫码帧（含该帧内的 capcode），呼机收到后显示自己的 capcode。

set -u

START="${1:-}"
END="${2:-}"
if [[ -z "$START" || -z "$END" || ! "$START" =~ ^[0-9]+$ || ! "$END" =~ ^[0-9]+$ ]]; then
    echo "用法: $0 <起始capcode> <结束capcode> [--ers]" >&2
    exit 1
fi
if (( START > END )); then
    echo "错误: 起始 capcode $START 大于结束 $END" >&2
    exit 1
fi
shift 2

FREQ="152.7750"       # 发射频率 MHz（或直接写 Hz），按需改
BATCH=21              # 每帧最多 capcode 数（范围扫描内单帧天然 ≤16）
LOG="flex_scan_range_${START}_${END}.log"
ERS=0

# ---------- 选项 ----------
while (( $# > 0 )); do
    case "$1" in
        --ers) ERS=1; shift ;;
        *) echo "错误: 未知选项 $1" >&2; exit 1 ;;
    esac
done

# MHz -> Hz（和 flex-ui.sh 一致）
if [[ "$FREQ" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    FREQ_HZ=$(awk -v f="$FREQ" 'BEGIN { if (f < 100000) printf "%.0f", f * 1000000; else printf "%.0f", f }')
else
    FREQ_HZ="$FREQ"
fi

echo "范围=$START..$END 频率=$FREQ_HZ Hz" | tee "$LOG"

send_batch() {
    local frame="$1"; shift
    (( $# == 0 )) && return
    local args=(--freq "$FREQ_HZ" --scan-frame "$frame" --invert)
    (( ERS )) && args+=(--ers)
    for cap in "$@"; do args+=(--scan-cap "$cap"); done
    echo "$(date '+%H:%M:%S') 帧=$frame 发 $# 个: $1 ~ ${@: -1}" | tee -a "$LOG"
    sudo piflex "${args[@]}" 2>&1 | tee -a "$LOG"
}

cur_frame=-1
batch=()
total=0

flush() {
    (( ${#batch[@]} == 0 )) && return
    send_batch "$cur_frame" "${batch[@]}"
    batch=()
}

for (( cap=START; cap<=END; cap++ )); do
    frame=$(( (cap >> 4) & 0x7F ))
    if (( cur_frame != -1 && frame != cur_frame )); then
        flush
    fi
    cur_frame=$frame
    batch+=("$cap")
    total=$((total+1))
    (( ${#batch[@]} >= BATCH )) && flush
done
flush

echo "完成: $START..$END 共 $total 个 capcode，日志 $LOG" | tee -a "$LOG"
