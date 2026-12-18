"""Generate two short lines for a shared activity, without opening a save."""

import asyncio
import json
import os
import re
import sys
from dataclasses import replace
from pathlib import Path

from aiohttp import ClientSession, ClientTimeout

CORE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(CORE / "src"))
from spring_haven_core.config import CoreConfig
from spring_haven_core.provider import OpenAICompatibleProvider
from spring_haven_core.provider_settings import _dpapi_unprotect


ACTIVITIES = {
    "tea": "小玲刚把两杯热茶端到客厅，小奈从书房过来陪她。",
    "window": "小玲和小奈一起站在书房窗前，望着远处的屋顶。",
    "meal": "小玲和小奈一起准备好了餐桌，盘子里有刚出炉的点心。",
}
PERIODS = {"day": "白天", "gold": "傍晚", "night": "入夜了"}
PROMPT = (
    "写一段合住的朋友之间轻松、具体的中文对话。小玲活泼，先说话，小奈安静，接她的话。"
    "说眼前的细节，避免套话。只输出一个 JSON 数组，两个字符串，每人一句不超过20字。"
    "不要角色名、旁白、动作标注或解释。"
)
GO_URL = "https://opencode.ai/zen/go/v1/chat/completions"


def lines(text: str) -> list[str]:
    match = re.search(r"\[.*?\]", text, re.S)
    if not match:
        return []
    try:
        pair = json.loads(match.group())
    except ValueError:
        return []
    if not isinstance(pair, list) or len(pair) != 2:
        return []
    for line in pair:
        if not isinstance(line, str) or not 1 <= len(line.strip()) <= 30:
            return []
        if any(token in line.lower() for token in ("sk_", "sk-", "http", "\n", "<")):
            return []
    return [line.strip() for line in pair]


async def primary(context: str) -> str:
    config = CoreConfig.load(CORE / "user_data" / "core_config.json")
    provider = OpenAICompatibleProvider(replace(config, request_timeout_seconds=5))
    reply = await provider.complete(PROMPT, [{"role": "user", "content": context}])
    return reply.text


async def backup(context: str) -> str:
    path = Path(os.environ["LOCALAPPDATA"]) / "SpringHaven" / "Credentials" / "home_go.dpapi"
    key = _dpapi_unprotect(path.read_bytes()).decode("ascii")
    payload = {
        "model": "deepseek-v4-flash",
        "messages": [
            {"role": "system", "content": PROMPT},
            {"role": "user", "content": context},
        ],
        "max_tokens": 512,
        "stream": False,
    }
    async with ClientSession(timeout=ClientTimeout(total=7), trust_env=False) as client:
        async with client.post(
            GO_URL, headers={"Authorization": f"Bearer {key}"},
            json=payload, allow_redirects=False,
        ) as response:
            if response.status != 200:
                return ""
            choice = (await response.json())["choices"][0]
            return choice["message"]["content"]


async def generate(event: str, period: str) -> list[str]:
    # Only enumerated game facts may leave this process. Never forward an exception.
    if event not in ACTIVITIES or period not in PERIODS:
        return []
    context = PERIODS[period] + "。" + ACTIVITIES[event]
    try:
        reply = await asyncio.wait_for(primary(context), 7)
    except Exception:
        try:
            reply = await asyncio.wait_for(backup(context), 8)
        except Exception:
            return []
    # A working service that missed the format should not consume backup quota.
    return lines(reply) if isinstance(reply, str) else []


if __name__ == "__main__":
    if len(sys.argv) == 3:
        print(json.dumps(asyncio.run(generate(*sys.argv[1:])), ensure_ascii=True))
