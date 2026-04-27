#!/usr/bin/env bash
# run_all.sh - 一键部署 + 测试 + 清理
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

PYTHON="$PROJECT_DIR/.venv/bin/python"
PASS=0
FAIL=0

echo "╔═════════════════════════════════════════╗"
echo "║  Qwen3.6-35B-A3B 全流程测试             ║"
echo "╚═════════════════════════════════════════╝"
echo ""

# Step 1: 部署
echo ">>> Step 1: 部署 SGLang server"
bash "$SCRIPT_DIR/deploy.sh"
echo ""

# Step 2: Reasoning 测试
echo ">>> Step 2: Reasoning 测试"
if $PYTHON "$SCRIPT_DIR/test_reasoning.py"; then
    echo "[PASS] Reasoning 测试通过"
    PASS=$((PASS + 1))
else
    echo "[FAIL] Reasoning 测试失败"
    FAIL=$((FAIL + 1))
fi
echo ""

# Step 3: Structured Output 测试
echo ">>> Step 3: Structured Output 测试"
if $PYTHON "$SCRIPT_DIR/test_structured_output.py"; then
    echo "[PASS] Structured Output 测试通过"
    PASS=$((PASS + 1))
else
    echo "[FAIL] Structured Output 测试失败"
    FAIL=$((FAIL + 1))
fi
echo ""

# Step 4: 清理
echo ">>> Step 4: 清理"
bash "$SCRIPT_DIR/cleanup.sh"
echo ""

# 汇总
echo "╔═════════════════════════════════════════╗"
echo "║  测试汇总                               ║"
echo "╠═════════════════════════════════════════╣"
echo "║  通过: $PASS / $((PASS + FAIL))                              ║"
echo "║  失败: $FAIL / $((PASS + FAIL))                              ║"
echo "╚═════════════════════════════════════════╝"

if [ $FAIL -gt 0 ]; then
    exit 1
fi
