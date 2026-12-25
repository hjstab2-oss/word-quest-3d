import asyncio
import json
import os
import edge_tts

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DATA_PATH = os.path.join(ROOT, "assets", "data", "iraqi_cars.json")
OUT_DIR = os.path.join(ROOT, "assets", "audio", "cars")
VOICE = "en-GB-RyanNeural"

async def generate_one(text, out_path):
    if os.path.exists(out_path) and os.path.getsize(out_path) > 500:
        return "skipped"
    communicate = edge_tts.Communicate(text, VOICE, rate="-5%")
    await communicate.save(out_path)
    return "generated"

async def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    with open(DATA_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)

    tasks = []
    for cmd in data.get("driving_commands", []):
        out = os.path.join(ROOT, cmd["audio"])
        tasks.append((cmd["en"], out))

    for car in data.get("cars", []):
        # Car English name
        tasks.append((car["name_en"], os.path.join(OUT_DIR, f"{car['id']}.mp3")))
        for v in car.get("educational_vocab", []):
            out = os.path.join(ROOT, v["audio"])
            tasks.append((v["en"], out))

    gen, skip, fail = 0, 0, 0
    print(f"Generating/verifying {len(tasks)} Iraqi Cars & Driving Radar MP3 tracks...")
    for text, out_path in tasks:
        try:
            res = await generate_one(text, out_path)
            if res == "generated":
                gen += 1
            else:
                skip += 1
        except Exception as e:
            print(f"  FAILED {text}: {e}")
            fail += 1
    print(f"Done! Generated: {gen} | Skipped: {skip} | Failed: {fail}")

if __name__ == "__main__":
    asyncio.run(main())
