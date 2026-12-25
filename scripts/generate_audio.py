"""
Word Quest 3D — Offline English Pronunciation Generator
Generates crisp, natural MP3 pronunciation files for all words across all JSON packs
using Microsoft Edge Neural TTS (free, high-quality, no API key needed).

Usage:
    pip install -r requirements.txt
    python generate_audio.py
"""

import asyncio
import json
import os
from pathlib import Path
import edge_tts

# Clear, friendly, kid-suitable English voices:
# Options:
#   en-GB-MaisieNeural  (British child/friendly voice — great for Iraqi curriculum!)
#   en-GB-SoniaNeural   (Clear British female adult — standard & crisp)
#   en-US-AnaNeural     (American child/friendly voice)
#   en-US-JennyNeural   (Clear American female)
VOICE = "en-GB-SoniaNeural"
RATE = "-8%"  # Slightly slower for clear learning pronunciation

DATA_DIR = Path(__file__).resolve().parent.parent / "assets" / "data"
AUDIO_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"
MAX_CONCURRENT = 6


def collect_unique_words():
    """Reads all JSON packs in assets/data and collects unique (tts_text, audio_path) pairs."""
    unique = {}
    for json_file in sorted(DATA_DIR.glob("*.json")):
        with open(json_file, "r", encoding="utf-8") as f:
            pack = json.load(f)
        for unit in pack.get("units", []):
            for word in unit.get("words", []):
                tts_text = word.get("tts_text") or word["en"].split("/")[0].strip()
                audio_rel = word.get("audio", "")
                if not audio_rel:
                    continue
                filename = Path(audio_rel).name
                if filename not in unique:
                    unique[filename] = tts_text
    return unique


async def generate_one(semaphore, filename, text):
    out_path = AUDIO_DIR / filename
    if out_path.exists() and out_path.stat().st_size > 500:
        return "skipped", filename

    async with semaphore:
        for attempt in range(3):
            try:
                communicate = edge_tts.Communicate(text=text, voice=VOICE, rate=RATE)
                await communicate.save(str(out_path))
                return "generated", filename
            except Exception as exc:
                if attempt == 2:
                    return "failed", f"{filename} ({text}): {exc}"
                await asyncio.sleep(1.5 * (attempt + 1))


async def main():
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)
    words = collect_unique_words()
    print(f"Found {len(words)} unique audio files to verify/generate...")

    semaphore = asyncio.Semaphore(MAX_CONCURRENT)
    tasks = [generate_one(semaphore, fname, txt) for fname, txt in words.items()]

    generated = skipped = failed = 0
    for coro in asyncio.as_completed(tasks):
        status, info = await coro
        if status == "generated":
            generated += 1
            if generated % 25 == 0:
                print(f"  Generated {generated} files...")
        elif status == "skipped":
            skipped += 1
        else:
            failed += 1
            print(f"  [ERROR] {info}")

    print(f"\nDone! Generated: {generated} | Skipped (already exists): {skipped} | Failed: {failed}")
    print(f"Audio output directory: {AUDIO_DIR}")


if __name__ == "__main__":
    asyncio.run(main())
