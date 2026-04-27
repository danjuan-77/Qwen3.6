#!/usr/bin/env bash
# cleanup.sh - 停止 SGLang server 并重新占卡
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 加载配置
set -a; source .env; set +a

echo "========================================="
echo "  清理 SGLang 部署"
echo "========================================="

# Step 1: 停止 SGLang server
PID_FILE="$PROJECT_DIR/logs/sglang.pid"
if [ -f "$PID_FILE" ]; then
    PID=$(cat "$PID_FILE")
    echo "[1/2] 停止 SGLang server (PID: $PID)..."

    if kill -0 "$PID" 2>/dev/null; then
        kill "$PID"
        echo "  已发送 SIGTERM，等待进程退出..."

        WAIT=0
        while kill -0 "$PID" 2>/dev/null && [ $WAIT -lt 30 ]; do
            sleep 1
            WAIT=$((WAIT + 1))
        done

        if kill -0 "$PID" 2>/dev/null; then
            echo "  进程未退出，发送 SIGKILL..."
            kill -9 "$PID" 2>/dev/null || true
            sleep 2
        fi

        echo "  SGLang server 已停止"
    else
        echo "  进程 $PID 已不存在"
    fi
    rm -f "$PID_FILE"
else
    echo "[1/2] 未找到 PID 文件，尝试按端口查找..."
    PIDS=$(lsof -ti :"$PORT" 2>/dev/null || true)
    if [ -n "$PIDS" ]; then
        echo "  发现端口 $PORT 上的进程: $PIDS"
        echo "$PIDS" | xargs kill 2>/dev/null || true
        sleep 3
        echo "  已清理"
    else
        echo "  端口 $PORT 上无进程"
    fi
fi

# Step 2: 重新占卡
echo "[2/2] 重新占用 GPU $GPU_IDS..."
bash "$GRABGPU_SCRIPT" grab "$GPU_IDS"
echo "GPU 已重新占用"

echo "========================================="
echo "  清理完成！"
echo "========================================="
