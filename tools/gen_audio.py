#!/usr/bin/env python3
"""为 30 个词生成内置离线发音（系统 TTS 不可用时的兜底）。

用法：python3 tools/gen_audio.py
输出：assets/audio/word/<word>.mp3
"""
import asyncio
import json
import os
import sys

import edge_tts

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORDS = os.path.join(ROOT, "assets", "data", "words.json")
OUT = os.path.join(ROOT, "assets", "audio", "word")
VOICE = "en-US-GuyNeural"  # 男声、标准美音；单词慢一点
RATE = "-12%"


async def gen(word, attempt=3):
    path = os.path.join(OUT, f"{word}.mp3")
    if os.path.exists(path) and os.path.getsize(path) > 1000:
        return
    for i in range(attempt):
        try:
            tts = edge_tts.Communicate(word, VOICE, rate=RATE)
            await tts.save(path)
            return
        except Exception as e:
            if i == attempt - 1:
                raise
            await asyncio.sleep(1)


async def main():
    words = json.load(open(WORDS, encoding="utf-8"))["words"]
    os.makedirs(OUT, exist_ok=True)
    for w in words:
        await gen(w["word"])
        print(w["word"], os.path.getsize(os.path.join(OUT, w["word"] + ".mp3")))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print(f"total {total/1024:.0f} KB, {len(os.listdir(OUT))} files")


if __name__ == "__main__":
    asyncio.run(main())
