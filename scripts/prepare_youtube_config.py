#!/usr/bin/env python3
"""Bundle an optional local YouTube client key without logging it."""
import json, os
from pathlib import Path
root = Path(__file__).resolve().parents[1]
value = os.environ.get("YOUTUBE_API_KEY", "")
if not value and (root / ".env").exists():
    for line in (root / ".env").read_text().splitlines():
        name, separator, candidate = line.partition("=")
        if separator and name.strip() == "YOUTUBE_API_KEY":
            value = candidate.strip().strip(chr(34)).strip(chr(39))
output = root / "Fiber/Resources/YouTubeConfig.json"
if value:
    output.write_text(json.dumps({"apiKey": value}) + "\n")
