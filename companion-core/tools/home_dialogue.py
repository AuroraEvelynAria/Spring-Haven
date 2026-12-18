"""Generate two short lines for a shared activity, without opening a save."""

import asyncio
import json
import os
import sys
from dataclasses import replace
from pathlib import Path

from aiohttp import ClientSession, ClientTimeout

CORE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(CORE / "src"))
from spring_haven_core.config import CoreConfig
from spring_haven_core.provider import GO_CHAT_MODEL, GO_CHAT_URL, GO_SESSION, OpenAICompatibleProvider
from spring_haven_core.provider_settings import _dpapi_unprotect
from spring_haven_core.home_lines import ACTIVITIES, PERIODS, PROMPT, lines


async def primary(context: str) -> str:
    config = CoreConfig.load(CORE / "user_data" / "core_config.json")
    provider = OpenAICompatibleProvider(replace(config, request_timeout_seconds=5))
    reply = await provider.complete(PROMPT, [{"role": "user", "content": context}])
    return reply.text


async def backup(context: str) -> str:
    path = Path(os.environ["LOCALAPPDATA"]) / "SpringHaven" / "Credentials" / "home_go.dpapi"
    key = _dpapi_unprotect(path.read_bytes()).decode("ascii")
    payload = {
        "model": GO_CHAT_MODEL, "thinking": {"type": "disabled"},
        "messages": [
            {"role": "system", "content": PROMPT},
            {"role": "user", "content": context},
        ],
        "max_tokens": 512,
        "stream": False,
    }
    async with ClientSession(timeout=ClientTimeout(total=7), trust_env=False) as client:
        async with client.post(
            GO_CHAT_URL, headers={"Authorization": f"Bearer {key}", "x-opencode-session": GO_SESSION},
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
