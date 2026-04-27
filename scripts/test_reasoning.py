#!/usr/bin/env python3
"""测试 Qwen3.6-35B-A3B 的 reasoning/thinking 能力"""

import json
import sys
import os
from pathlib import Path

from dotenv import load_dotenv
from openai import OpenAI
from rich.console import Console
from rich.panel import Panel
from rich.markdown import Markdown

# 加载配置
load_dotenv(Path(__file__).parent.parent / ".env")
PORT = os.getenv("PORT", "30000")

console = Console()
client = OpenAI(base_url=f"http://127.0.0.1:{PORT}/v1", api_key="none")

# 获取模型名称
models = client.models.list()
MODEL = models.data[0].id if models.data else "default"
console.print(f"[bold]模型: {MODEL}[/bold]\n")

results = []


def run_test(name: str, messages: list, enable_thinking: bool) -> dict:
    """运行单个测试"""
    console.rule(f"[bold blue]{name}")
    console.print(f"Thinking: {'ON' if enable_thinking else 'OFF'}")

    extra_body = {}
    if enable_thinking:
        extra_body = {
            "chat_template_kwargs": {"enable_thinking": True},
            "separate_reasoning": True,
        }
    else:
        extra_body = {
            "chat_template_kwargs": {"enable_thinking": False},
        }

    try:
        response = client.chat.completions.create(
            model=MODEL,
            messages=messages,
            max_tokens=4096,
            temperature=0.7,
            extra_body=extra_body,
        )

        choice = response.choices[0]
        content = choice.message.content or ""
        reasoning = getattr(choice.message, "reasoning_content", None)

        # 检查 <think> 标签
        has_think_tags = "<think>" in content
        has_reasoning = reasoning is not None and len(str(reasoning)) > 0

        result = {
            "name": name,
            "thinking_enabled": enable_thinking,
            "has_reasoning_content": has_reasoning,
            "has_think_tags": has_think_tags,
            "content_length": len(content),
            "reasoning_length": len(str(reasoning)) if reasoning else 0,
            "success": True,
        }

        if has_reasoning:
            console.print(Panel(
                str(reasoning)[:500] + ("..." if len(str(reasoning)) > 500 else ""),
                title="[yellow]Reasoning Content",
                border_style="yellow",
            ))

        if has_think_tags:
            # 提取 <think> 内容
            import re
            think_match = re.search(r"<think>(.*?)</think>", content, re.DOTALL)
            if think_match:
                think_text = think_match.group(1).strip()
                console.print(Panel(
                    think_text[:500] + ("..." if len(think_text) > 500 else ""),
                    title="[yellow]Think Tags Content",
                    border_style="yellow",
                ))

        console.print(Panel(
            content[:800] + ("..." if len(content) > 800 else ""),
            title="[green]Response Content",
            border_style="green",
        ))

        console.print(f"[dim]Tokens: prompt={response.usage.prompt_tokens}, completion={response.usage.completion_tokens}[/dim]")

    except Exception as e:
        result = {
            "name": name,
            "thinking_enabled": enable_thinking,
            "success": False,
            "error": str(e),
        }
        console.print(f"[red]ERROR: {e}[/red]")

    results.append(result)
    return result


# ===== 测试 1: 数学推理 (Thinking ON) =====
run_test(
    "数学推理 (Thinking ON)",
    [{"role": "user", "content": "请解决这个问题：一个农场有鸡和兔子，总共有35个头和94只脚。鸡和兔子各有多少只？请一步步推理。"}],
    enable_thinking=True,
)

# ===== 测试 2: 代码推理 (Thinking ON) =====
run_test(
    "代码推理 (Thinking ON)",
    [{"role": "user", "content": "用 Python 实现一个函数，判断一个数是否是回文素数（既是回文数又是素数）。请先分析思路再写代码。"}],
    enable_thinking=True,
)

# ===== 测试 3: 同一问题 (Thinking OFF) 对比 =====
run_test(
    "数学推理 (Thinking OFF - 对比)",
    [{"role": "user", "content": "请解决这个问题：一个农场有鸡和兔子，总共有35个头和94只脚。鸡和兔子各有多少只？请一步步推理。"}],
    enable_thinking=False,
)

# ===== 汇总 =====
console.print("\n")
console.rule("[bold green]Reasoning 测试汇总")
all_pass = True
for r in results:
    status = "[green]PASS" if r["success"] else "[red]FAIL"
    thinking_info = ""
    if r["success"]:
        if r["thinking_enabled"]:
            if r["has_reasoning_content"]:
                thinking_info = f" | reasoning_content: {r['reasoning_length']} chars"
            elif r["has_think_tags"]:
                thinking_info = " | <think> tags detected"
            else:
                thinking_info = " | [yellow]WARNING: thinking enabled but no reasoning output"
                all_pass = False
    else:
        all_pass = False
        thinking_info = f" | Error: {r.get('error', 'unknown')}"

    console.print(f"  {status}[/] {r['name']}{thinking_info}")

if all_pass:
    console.print("\n[bold green]✓ 所有 reasoning 测试通过！[/bold green]")
else:
    console.print("\n[bold yellow]⚠ 部分测试有问题，请查看上方详情[/bold yellow]")

sys.exit(0 if all_pass else 1)
