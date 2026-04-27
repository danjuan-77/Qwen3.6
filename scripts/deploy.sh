#!/usr/bin/env bash
# deploy.sh - 部署 Qwen3.6-35B-A3B SGLang server
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

# 加载配置
set -a; source .env; set +a

echo "========================================="
echo "  Qwen3.6-35B-A3B SGLang 部署"
echo "========================================="
echo "模型路径: $MODEL_PATH"
echo "端口: $PORT"
echo "TP: $TP_SIZE"
echo "GPU: $GPU_IDS"
echo "上下文长度: $CONTEXT_LENGTH"
echo "========================================="

# Step 1: 释放 GPU
echo "[1/3] 释放 GPU $GPU_IDS 上的占卡任务..."
bash "$GRABGPU_SCRIPT" kill "$GPU_IDS" || echo "Warning: grabgpu kill 返回非零，继续执行"
sleep 3
echo "GPU 已释放"

# Step 2: 启动 SGLang server
echo "[2/3] 启动 SGLang server..."
mkdir -p "$PROJECT_DIR/logs"

CUDA_VISIBLE_DEVICES=$GPU_IDS nohup "$PROJECT_DIR/.venv/bin/python" -m sglang.launch_server \
    --model-path "$MODEL_PATH" \
    --port "$PORT" \
    --tp-size "$TP_SIZE" \
    --context-length "$CONTEXT_LENGTH" \
    --reasoning-parser qwen3 \
    > "$PROJECT_DIR/logs/sglang.log" 2>&1 &

SERVER_PID=$!
echo "$SERVER_PID" > "$PROJECT_DIR/logs/sglang.pid"
echo "SGLang server PID: $SERVER_PID"
echo "日志: $PROJECT_DIR/logs/sglang.log"

# Step 3: 等待服务就绪
echo "[3/3] 等待服务就绪 (最长 600s)..."
MAX_WAIT=600
INTERVAL=10
ELAPSED=0

while [ $ELAPSED -lt $MAX_WAIT ]; do
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        echo "ERROR: SGLang server 进程已退出！查看日志："
        tail -50 "$PROJECT_DIR/logs/sglang.log"
        exit 1
    fi

    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "http://localhost:$PORT/health" 2>/dev/null || echo "000")
    if [ "$HTTP_CODE" = "200" ]; then
        echo "服务已就绪！(耗时 ${ELAPSED}s)"
        echo ""
        echo "API 地址: http://localhost:$PORT/v1"
        echo "健康检查: http://localhost:$PORT/health"
        exit 0
    fi

    echo "  等待中... (${ELAPSED}s/${MAX_WAIT}s, HTTP: $HTTP_CODE)"
    sleep $INTERVAL
    ELAPSED=$((ELAPSED + INTERVAL))
done

echo "ERROR: 服务启动超时 (${MAX_WAIT}s)"
echo "最后 50 行日志："
tail -50 "$PROJECT_DIR/logs/sglang.log"
exit 1
