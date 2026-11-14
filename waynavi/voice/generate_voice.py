# /// script
# requires-python = ">=3.10"
# dependencies = ["elevenlabs"]
# ///
"""Make the WayNavi voice clips listed in voice_lines.txt with ElevenLabs.

Run from the project root (the key is read from .env.local, never from this file):
  uv run --env-file .env.local waynavi/voice/generate_voice.py      all missing clips
  uv run --env-file .env.local waynavi/voice/generate_voice.py 5    first 5 missing clips

Clips that already exist are skipped, so a rerun only pays for new or deleted lines.
"""
import sys
from pathlib import Path

from elevenlabs import ElevenLabs, VoiceSettings

VOICE_ID = "EXAVITQu4vr4xnSDxMaL"  # Sarah, built-in; free plans can't use Voice Library voices via the API
MODEL_ID = "eleven_v4"
DIR = Path(__file__).parent
EXTS = ("mp3", "ogg", "wav")  # same list as CLIP_EXTS in waynavi/scripts/voice_guide.gd


def voice_lines():
    for raw in (DIR / "voice_lines.txt").read_text(encoding="utf-8").splitlines():
        if raw.strip() and not raw.startswith("#"):
            _group, name, text = raw.split("\t", 2)
            yield name, text


def main():
    todo = [(n, t) for n, t in voice_lines() if not any((DIR / f"{n}.{e}").exists() for e in EXTS)]
    if len(sys.argv) > 1:
        todo = todo[: int(sys.argv[1])]
    print(f"{len(todo)} clips to make, about {sum(len(t) for _, t in todo)} characters")

    client = ElevenLabs()
    for i, (name, text) in enumerate(todo, 1):
        audio = client.text_to_speech.convert(
            text=text,
            voice_id=VOICE_ID,
            model_id=MODEL_ID,
            language_code="en",
            # Clips are played back to back, so keep the delivery steady from one to the next.
            voice_settings=VoiceSettings(stability=0.7, similarity_boost=0.75),
        )
        data = b"".join(audio)  # the request runs here, so an API error writes no file
        (DIR / f"{name}.mp3").write_bytes(data)
        print(f"[{i}/{len(todo)}] {name}.mp3  {text}")


if __name__ == "__main__":
    main()
