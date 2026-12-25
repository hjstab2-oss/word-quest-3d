"""
Word Quest 3D — Multi-Voice Speaking Stage Audio Generator
Generates distinct neural British English MP3 files for:
  - Conversation lines (different voice per character: Ali vs Ahmad, Sara vs Noor)
  - Useful expression examples
  - Speaking topic sample monologues
  - Robot Interview questions

Usage:
    python scripts/generate_speaking_audio.py
    (Also run `python scripts/generate_audio.py` to generate any new single-word MP3s in speaking_book_g4.json)
"""

import asyncio
import json
from pathlib import Path
import edge_tts

DEFAULT_VOICE = "en-GB-SoniaNeural"
INTERVIEWER_VOICE = "en-GB-RyanNeural"
RATE = "-6%"

ROOT_DIR = Path(__file__).resolve().parent.parent
LESSONS_FILE = ROOT_DIR / "assets" / "data" / "speaking_lessons.json"
MAX_CONCURRENT = 5


def collect_speaking_tracks():
    with open(LESSONS_FILE, "r", encoding="utf-8") as f:
        data = json.load(f)

    tracks = []  # list of (output_path, text, voice)
    for chapter in data.get("chapters", []):
        for lesson in chapter.get("lessons", []):
            char_voices = {
                c["id"]: c.get("voice", DEFAULT_VOICE)
                for c in lesson.get("characters", [])
            }
            # 1. Conversation lines
            for line in lesson.get("conversation", []):
                voice = char_voices.get(line["speaker"], DEFAULT_VOICE)
                tracks.append((ROOT_DIR / line["audio"], line["en"], voice))
            # 2. Useful expressions
            for expr in lesson.get("useful_expressions", []):
                tracks.append((ROOT_DIR / expr["audio"], expr["example_en"], DEFAULT_VOICE))
            # 3. Speaking topic sample
            topic = lesson.get("speaking_topic", {})
            if topic.get("sample_audio"):
                sample_text = topic["template_en"]
                for fld in topic.get("fields", []):
                    sample_text = sample_text.replace("{" + fld["key"] + "}", fld["default"])
                tracks.append((ROOT_DIR / topic["sample_audio"], sample_text, DEFAULT_VOICE))
            # 4. Interview questions
            for q in lesson.get("interview_questions", []):
                tracks.append((ROOT_DIR / q["audio"], q["q_en"], INTERVIEWER_VOICE))
    return tracks


async def generate_one(sem, out_path: Path, text: str, voice: str):
    if out_path.exists() and out_path.stat().st_size > 500:
        return "skipped", out_path.name
    out_path.parent.mkdir(parents=True, exist_ok=True)
    async with sem:
        for attempt in range(3):
            try:
                comm = edge_tts.Communicate(text=text, voice=voice, rate=RATE)
                await comm.save(str(out_path))
                return "generated", out_path.name
            except Exception as exc:
                if attempt == 2:
                    return "failed", f"{out_path.name}: {exc}"
                await asyncio.sleep(1.5 * (attempt + 1))


async def main():
    tracks = collect_speaking_tracks()
    print(f"Found {len(tracks)} speaking audio tracks to verify/generate...")
    sem = asyncio.Semaphore(MAX_CONCURRENT)
    tasks = [generate_one(sem, p, t, v) for p, t, v in tracks]

    gen = skip = fail = 0
    for coro in asyncio.as_completed(tasks):
        status, info = await coro
        if status == "generated":
            gen += 1
        elif status == "skipped":
            skip += 1
        else:
            fail += 1
            print(f"  [ERROR] {info}")

    print(f"Done! Generated: {gen} | Skipped: {skip} | Failed: {fail}")


if __name__ == "__main__":
    asyncio.run(main())
