#!/bin/bash
# flex-ui - FLEX pager sender wrapper for piflex
# Usage: flex-ui -f <Hz或MHz> -a <capcode> [-t alphanumeric|numeric|tone-only] [-r] [-F <frame>] [-e] [-nid nid-mult-svc] [-T <tmf>] [-ssid country-lid-zone] [-m] [-i] [message]
#   -f  frequency: 156.125 (MHz) 或 156125000 (Hz)           required
#   -a  pager capcode (十进制, 短地址 1-1933312 / 长地址 2101249-4297068542)  required
#   -t  message type: alphanumeric | numeric | tone-only       default: alphanumeric
#   -r  roaming (FIW n 位): 24B 漫游机需加此开关                optional
#   -F  base frame 0-127 (默认按 capcode 自动推导)              optional
#   -e  send ERS preamble (默认关闭; 已同步的机建议不加)         optional
#   -nid  Network Address / NID: nid-mult-svc, 如 2028888-1-1  optional
#   -T  NID Traffic Management Flag (0-15, 默认 0xF=所有流量组)  optional
#   -ssid  SSID (Simulcast System ID): country-lid-zone, 如 460-197-00  optional
#   -m  mail-drop flag (仅 alphanumeric 生效)                  optional
#   -i  invert polarity (交换两个音调)                          optional
# Examples:
#   flex-ui -f 156.125 -a 1234567 "hello"
#   flex-ui -f 156125000 -a 1234567 -t numeric "12345"
#   flex-ui -f 156.125 -a 1234567 -t tone-only
#   flex-ui -f 156.125 -a 1234567 -r "hello"    # 24B 漫游机
#   flex-ui -f 156.125 -a 1234567 -r -nid 2028888-1-1 "hello"  # 带 NID

set -euo pipefail

FREQ=""
CAPCODE=""
TYPE="alphanumeric"
ROAM=""
FRAME=""
ERS=""
NID=""
NID_MULT=""
NID_SVC=""
NID_TMF=""
NID_ARG=""
MAIL_DROP=""
INVERT=""
SSID=""

usage() {
    echo "Usage: $0 -f <Hz或MHz> -a <capcode> [-t alphanumeric|numeric|tone-only] [-r] [-F <frame>] [-e] [-nid nid-mult-svc] [-T <tmf>] [-ssid country-lid-zone] [-m] [-i] [message]" >&2
    exit 1
}

# --- 预处理 -ssid / -nid（多字符标志，getopts 不支持，先剥出来）---
SSID_REST=()
while [ $# -gt 0 ]; do
    if [ "$1" = "-ssid" ]; then
        SSID="${2:-}"
        [ -z "$SSID" ] && { echo "Error: -ssid 需要一个值，如 460-197-00" >&2; usage; }
        shift 2
    elif [ "$1" = "-nid" ]; then
        NID_ARG="${2:-}"
        [ -z "$NID_ARG" ] && { echo "Error: -nid 需要一个值，如 2028888-1-1" >&2; usage; }
        shift 2
    else
        SSID_REST+=("$1")
        shift
    fi
done
set -- "${SSID_REST[@]}"

# --- 解析 SSID country-lid-zone ---
SSID_COUNTRY=""; SSID_LID=""; SSID_ZONE=""
if [ -n "$SSID" ]; then
    IFS='-' read -r SSID_COUNTRY SSID_LID SSID_ZONE <<< "$SSID"
    if [ -z "$SSID_COUNTRY" ] || [ -z "$SSID_LID" ] || [ -z "$SSID_ZONE" ]; then
        echo "Error: -ssid 格式应为 country-lid-zone，如 460-197-00" >&2; usage
    fi
    # 位序反转：发射机界面显示格式（LID 高9位 + Zone 低5位）→ FLEX 协议编码（LID 低9位 + Zone 高5位）
    # 例：-ssid 460-197-00 → 实际编码 lid=160, zone=12
    _combined=$(( (SSID_LID << 5) | SSID_ZONE ))
    SSID_LID=$(( _combined & 0x1FF ))
    SSID_ZONE=$(( _combined >> 9 ))
fi

# --- 解析 NID nid-mult-svc（无位序反转，mult/svc 直接编码）---
NID=""; NID_MULT=""; NID_SVC=""
if [ -n "$NID_ARG" ]; then
    IFS='-' read -r NID NID_MULT NID_SVC <<< "$NID_ARG"
    [ -z "$NID" ] && { echo "Error: -nid 格式应为 nid-mult-svc，如 2028888-1-1" >&2; usage; }
    NID_MULT="${NID_MULT:-0}"
    NID_SVC="${NID_SVC:-0}"
fi

while getopts ":f:a:t:rF:eT:mih" opt; do
    case "$opt" in
        f) FREQ="$OPTARG" ;;
        a) CAPCODE="$OPTARG" ;;
        t) TYPE="$OPTARG" ;;
        r) ROAM=1 ;;
        F) FRAME="$OPTARG" ;;
        e) ERS=1 ;;
        T) NID_TMF="$OPTARG" ;;
        m) MAIL_DROP=1 ;;
        i) INVERT=1 ;;
        h) usage ;;
        :) echo "Option -$OPTARG requires an argument" >&2; usage ;;
        \?) echo "Unknown option -$OPTARG" >&2; usage ;;
    esac
done
shift $((OPTIND - 1))
MESSAGE="$*"

[ -z "$FREQ" ]    && { echo "Error: -f <freq> is required" >&2;    usage; }
[ -z "$CAPCODE" ] && { echo "Error: -a <capcode> is required" >&2; usage; }

# --- 修复频率输入：自动将常见的 MHz 输入（如 156.125）转换为 Hz (156125000) ---
# 如果输入是纯数字（可以有小数点），且小于 100000，则认为是 MHz
if [[ "$FREQ" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
    FREQ_HZ=$(awk -v f="$FREQ" 'BEGIN { if (f < 100000) printf "%.0f", f * 1000000; else printf "%.0f", f }')
else
    # 包含科学计数法（如 156e6）或其他格式，直接透传
    FREQ_HZ="$FREQ"
fi

if [ "$FREQ_HZ" != "$FREQ" ]; then
    echo "Note: 自动将 $FREQ MHz 转换为 $FREQ_HZ Hz"
fi

# --- -t 只允许三种类型 ---
case "$TYPE" in
    alphanumeric|numeric|tone-only) ;;
    *) echo "Invalid -t value: $TYPE (alphanumeric|numeric|tone-only)" >&2; usage ;;
esac

# --- 有消息才传 --message；无消息且类型为 alphanumeric 时退化为 tone-only ---
MESSAGE_FLAG=()
if [ -n "$MESSAGE" ]; then
    MESSAGE_FLAG=(--message "$MESSAGE")
else
    [ "$TYPE" = "alphanumeric" ] && TYPE="tone-only"
fi

# --- roam / frame / ers / nid / mail-drop / invert 可选标志 ---
ROAM_FLAG=()
[ -n "$ROAM" ] && ROAM_FLAG=(--roam)

FRAME_FLAG=()
[ -n "$FRAME" ] && FRAME_FLAG=(--frame "$FRAME")

ERS_FLAG=()
[ -n "$ERS" ] && ERS_FLAG=(--ers)

NID_FLAG=()
if [ -n "$NID" ]; then
    NID_FLAG=(--nid "$NID" --nid-mult "$NID_MULT" --nid-svc "$NID_SVC")
fi

NID_TMF_FLAG=()
[ -n "$NID_TMF" ] && NID_TMF_FLAG=(--nid-tmf "$NID_TMF")

MAIL_DROP_FLAG=()
[ -n "$MAIL_DROP" ] && MAIL_DROP_FLAG=(--mail-drop)

INVERT_FLAG=()
[ -n "$INVERT" ] && INVERT_FLAG=(--invert)

SSID_FLAG=()
if [ -n "$SSID" ]; then
    SSID_FLAG=(--ssid --ssid-country "$SSID_COUNTRY" --ssid-lid "$SSID_LID" --ssid-zone "$SSID_ZONE")
fi

# 将转换后的 FREQ_HZ 传给 piflex
sudo piflex \
    --freq "$FREQ_HZ" \
    --capcode "$CAPCODE" \
    --type "$TYPE" \
    "${MESSAGE_FLAG[@]}" \
    "${ROAM_FLAG[@]}" \
    "${FRAME_FLAG[@]}" \
    "${ERS_FLAG[@]}" \
    "${NID_FLAG[@]}" \
    "${NID_TMF_FLAG[@]}" \
    "${SSID_FLAG[@]}" \
    "${MAIL_DROP_FLAG[@]}" \
    "${INVERT_FLAG[@]}"
