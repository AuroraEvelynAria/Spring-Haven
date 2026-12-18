"""Shared Home dialogue uses two scene labels and no player history."""

import json
import re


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
