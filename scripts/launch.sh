#!/usr/bin/env bash
# launch.sh - 通用 SGLang 部署脚本
# 用法: bash launch.sh <模型名称> [选项]
# 示例:
#   bash launch.sh Qwen3.6-35B-A3B
#   bash launch.sh Qwen3.6-27B --tp 4 --port 8000 --context-length 65536
#   bash launch.sh Qwen3.6-35B-A3B --gpu 4,5,6,7
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# ========== 默认参数 ==========
MODEL_BASE="/apdcephfs_gy6/share_303407316/kevintutu/models"
TP_SIZE=8
DP_SIZE=1
PORT=8001
CONTEXT_LENGTH=32768
GPU_IDS="0,1,2,3,4,5,6,7"
EXTRA_ARGS=""

# ========== 解析参数 ==========
usage() {
    echo "用法: bash $0 <模型名称> [选项]"
    echo ""
    echo "参数:"
    echo "  模型名称              模型目录名，如 Qwen3.6-35B-A3B, Qwen3.6-27B"
    echo ""
    echo "选项:"
    echo "  --tp <N>              tensor parallel 大小 (默认: 8)"
    echo "  --dp <N>              data parallel 大小 (默认: 1)"
    echo "  --port <N>            服务端口 (默认: 8001)"
    echo "  --context-length <N>  上下文长度 (默认: 32768)"
    echo "  --gpu <IDS>           GPU 编号，逗号分隔 (默认: 0,1,2,3,4,5,6,7)"
    echo "  --model-base <PATH>   模型根目录 (默认: $MODEL_BASE)"
    echo "  --extra <ARGS>        额外传递给 sglang 的参数"
    echo ""
    echo "示例:"
    echo "  bash $0 Qwen3.6-27B"
    echo "  bash $0 Qwen3.6-35B-A3B --tp 4 --gpu 4,5,6,7 --port 8000"
    exit 1
}

if [ $# -lt 1 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
    usage
fi

MODEL_NAME="$1"
shift

while [ $# -gt 0 ]; do
    case "$1" in
        --tp)        TP_SIZE="$2"; shift 2 ;;
        --dp)        DP_SIZE="$2"; shift 2 ;;
        --port)      PORT="$2"; shift 2 ;;
        --context-length) CONTEXT_LENGTH="$2"; shift 2 ;;
        --gpu)       GPU_IDS="$2"; shift 2 ;;
        --model-base) MODEL_BASE="$2"; shift 2 ;;
        --extra)     EXTRA_ARGS="$2"; shift 2 ;;
        -h|--help)   usage ;;
        *)           echo "未知参数: $1"; usage ;;
    esac
done

MODEL_PATH="$MODEL_BASE/$MODEL_NAME"

# ========== 校验 ==========
if [ ! -d "$MODEL_PATH" ]; then
    echo "ERROR: 模型目录不存在: $MODEL_PATH"
    echo "可用模型:"
    ls "$MODEL_BASE" | grep -v "^logs$\|^download"
    exit 1
fi

# ========== 日志 ==========
LOG_DIR="$PROJECT_DIR/logs"
mkdir -p "$LOG_DIR"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="$LOG_DIR/${MODEL_NAME}-server-${TIMESTAMP}.log"

# ========== 部署信息 ==========
echo "========================================="
echo "  SGLang 部署: $MODEL_NAME"
echo "========================================="
echo "模型路径: $MODEL_PATH"
echo "端口:     $PORT"
echo "TP:       $TP_SIZE"
echo "DP:       $DP_SIZE"
echo "GPU:      $GPU_IDS"
echo "上下文:   $CONTEXT_LENGTH"
echo "日志:     $LOG_FILE"
echo "========================================="

# ========== 启动 ==========
echo "启动 SGLang server..."

PID_FILE="$LOG_DIR/${MODEL_NAME}-server-${TIMESTAMP}.pid"

CUDA_VISIBLE_DEVICES=$GPU_IDS NO_PROXY="*" no_proxy="*" PATH="$PROJECT_DIR/.venv/bin:$PATH" "$PROJECT_DIR/.venv/bin/python" -m sglang.launch_server \
    --model-path "$MODEL_PATH" \
    --served-model-name "$MODEL_NAME" \
    --host 0.0.0.0 \
    --port "$PORT" \
    --tp-size "$TP_SIZE" \
    --dp-size "$DP_SIZE" \
    --context-length "$CONTEXT_LENGTH" \
    --reasoning-parser qwen3 \
    $EXTRA_ARGS \
    2>&1 | tee "$LOG_FILE" &

SERVER_PID=$!
echo "$SERVER_PID" > "$PID_FILE"

echo "PID: $SERVER_PID"
echo "日志: $LOG_FILE"
echo "停止: kill \$(cat $PID_FILE)"

wait "$SERVER_PID"
