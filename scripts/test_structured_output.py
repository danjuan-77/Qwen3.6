#!/usr/bin/env python3
"""测试 Qwen3.6-35B-A3B 的 structured output (JSON schema) 能力"""

import json
import sys
import os
from pathlib import Path
from typing import Literal

from dotenv import load_dotenv
from openai import OpenAI
from pydantic import BaseModel, Field
from rich.console import Console
from rich.panel import Panel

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


# ===== Schema 定义 =====

class Person(BaseModel):
    """人物信息"""
    name: str = Field(description="姓名")
    age: int = Field(description="年龄")
    occupation: str = Field(description="职业")
    skills: list[str] = Field(description="技能列表")


class SentimentAnalysis(BaseModel):
    """情感分析结果"""
    text: str = Field(description="原文")
    sentiment: Literal["positive", "negative", "neutral"] = Field(description="情感倾向")
    confidence: float = Field(ge=0.0, le=1.0, description="置信度 0-1")
    keywords: list[str] = Field(description="关键词")


class CodeIssue(BaseModel):
    """代码问题"""
    line: int = Field(description="行号")
    severity: Literal["error", "warning", "info"] = Field(description="严重程度")
    message: str = Field(description="问题描述")
    suggestion: str = Field(description="修复建议")


class CodeReview(BaseModel):
    """代码审查结果"""
    summary: str = Field(description="总体评价")
    score: int = Field(ge=1, le=10, description="评分 1-10")
    issues: list[CodeIssue] = Field(description="发现的问题")
    approved: bool = Field(description="是否通过审查")


def run_test(name: str, messages: list, schema_model: type[BaseModel], extra_body: dict | None = None) -> dict:
    """运行单个 structured output 测试"""
    console.rule(f"[bold blue]{name}")

    json_schema = {
        "name": schema_model.__name__,
        "schema": schema_model.model_json_schema(),
    }

    try:
        kwargs = {
            "model": MODEL,
            "messages": messages,
            "max_tokens": 4096,
            "temperature": 0.7,
            "response_format": {
                "type": "json_schema",
                "json_schema": json_schema,
            },
        }
        if extra_body:
            kwargs["extra_body"] = extra_body

        response = client.chat.completions.create(**kwargs)
        content = response.choices[0].message.content or ""

        # 尝试解析 JSON
        parsed = json.loads(content)
        console.print(Panel(
            json.dumps(parsed, ensure_ascii=False, indent=2)[:1000],
            title="[green]Parsed JSON",
            border_style="green",
        ))

        # Pydantic 校验
        validated = schema_model.model_validate(parsed)
        console.print(f"[green]✓ Pydantic 校验通过: {schema_model.__name__}[/green]")

        result = {
            "name": name,
            "success": True,
            "json_valid": True,
            "pydantic_valid": True,
        }

    except json.JSONDecodeError as e:
        console.print(f"[red]✗ JSON 解析失败: {e}[/red]")
        console.print(f"[dim]原始输出: {content[:500]}[/dim]")
        result = {"name": name, "success": False, "error": f"JSON parse error: {e}"}

    except Exception as e:
        console.print(f"[red]✗ 错误: {e}[/red]")
        result = {"name": name, "success": False, "error": str(e)}

    results.append(result)
    return result


# ===== 测试 1: 基础 Person Schema =====
run_test(
    "基础 Schema - Person",
    [{"role": "user", "content": "请生成一个虚构的AI研究员的信息，包含姓名、年龄、职业和技能列表。"}],
    Person,
)

# ===== 测试 2: 情感分析 Schema (带 enum) =====
run_test(
    "Enum 约束 - SentimentAnalysis",
    [{"role": "user", "content": "分析这段文本的情感：'这个产品的设计非常精美，功能也很强大，但价格有点偏高，客服响应速度也需要改进。'"}],
    SentimentAnalysis,
)

# ===== 测试 3: 嵌套复杂 Schema =====
run_test(
    "嵌套 Schema - CodeReview",
    [{"role": "user", "content": """请审查以下 Python 代码并给出结构化的审查结果：

```python
def calculate_average(numbers):
    total = 0
    for i in range(len(numbers)):
        total = total + numbers[i]
    average = total / len(numbers)
    return average

result = calculate_average([])
print(f"Average: {result}")
```
"""}],
    CodeReview,
)

# ===== 测试 4: Reasoning + JSON Schema 组合 =====
console.rule("[bold blue]Reasoning + JSON Schema 组合")
try:
    run_test(
        "Reasoning + Structured Output 组合",
        [{"role": "user", "content": "请深入分析这段文本的情感：'虽然今天下雨了，但我收到了期盼已久的录取通知书，心情非常好！'"}],
        SentimentAnalysis,
        extra_body={
            "chat_template_kwargs": {"enable_thinking": True},
            "separate_reasoning": True,
        },
    )
except Exception as e:
    console.print(f"[yellow]⚠ Reasoning + JSON Schema 组合不支持或出错: {e}[/yellow]")
    results.append({
        "name": "Reasoning + Structured Output 组合",
        "success": False,
        "error": f"Not supported: {e}",
    })

# ===== 汇总 =====
console.print("\n")
console.rule("[bold green]Structured Output 测试汇总")
all_pass = True
for r in results:
    status = "[green]PASS" if r["success"] else "[red]FAIL"
    extra = ""
    if not r["success"]:
        all_pass = False
        extra = f" | {r.get('error', '')}"
    console.print(f"  {status}[/] {r['name']}{extra}")

if all_pass:
    console.print("\n[bold green]✓ 所有 structured output 测试通过！[/bold green]")
else:
    console.print("\n[bold yellow]⚠ 部分测试有问题，请查看上方详情[/bold yellow]")

sys.exit(0 if all_pass else 1)
