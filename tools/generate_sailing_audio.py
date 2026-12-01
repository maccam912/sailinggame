"""Generate missing offline Slack Water effects using ElevenLabs Sound Effects v2."""

import argparse
import concurrent.futures
import json
import os
from pathlib import Path
import stat
import tempfile
import urllib.error
import urllib.request


OUTPUT = Path(__file__).resolve().parents[1] / "assets" / "audio"
ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"

# Seconds, seamless loop, field-recording description.
EFFECTS = {
    "hull": (12, True, "Field recording made seated in the cockpit of a small offshore sailboat gliding across open water at four knots. Gently rolling blue-water swell washes and gurgles along the side of the hull, intermittent close hollow little slaps, airy upper harmonics, quiet shoosh past the hull. Constant, naturally irregular, no beach breakers, people, birds, engines, wind or music."),
    "rigging": (11, True, "Open ocean breeze hissing through the stainless standing rigging of a small sloop. Thin singing shrouds at a gentle variable pitch above the broadband soft windy hush. Natural constant-strength air, moderate and calm, avoid howling or melodious notes. Isolate the wind, no water, music, voices or boats."),
    "creak": (8, True, "Listening from a teak cabin of a small 1969 sailing yacht rocking gently on a swell. A few quiet, spaced wood-joint and block creaks, one low groan then silvery tiny restrained squeaks as the fittings settle. Intimate irregular organic close field recording with spacious gaps. Only wood and fittings, no human sounds or waves."),
    "luff": (5, True, "Sailboat cockpit field recording, a lightly loaded Dacron sail flaps and slats irregularly in short little snaps as it loses the wind. Soft canvas flicks alternating with the dull little knock of the boom fitting. Light open air, no wind bed, thrash, speech or music."),
    "diesel": (7, True, "Steady working idle of an old 1970s two-cylinder auxiliary marine diesel under the cabin floor of a small sailboat. Muted low pulsing engine through timber engine box, tiny harmonic diesel clatter. Constant RPM throughout for looping, no starter, waves, speech or music."),
    "rain": (9, True, "From inside a small wooden sailing yacht at sea, a passing shower patters on the fiberglass and teak coachroof overhead in a dense gently changing bed of raindrops. Real field recording, no thunder, no other ambience, no distant voices or music."),
    "winch": (1.7, False, "A single sailing sheet winch being turned one brisk rotation by hand aboard a small cutter. Dry close rhythmic bronze ratchet pawl tick-tick-tick then one firmer stopped click under rope load. No power motor, speech, music or other sounds. Isolated foley."),
    "radio": (0.9, False, "One 1990s marine HF receiver squelch opening then closing on a busy band. Dry soft key click, a short airy burst of band noise, then short squelch tail. Isolated cabin sound, no beeps, Morse, intelligible speech, voices or music."),
    "timer": (2.4, False, "An old mechanical twenty minute kitchen timer. Close crisp ratcheting wind-up twist, three dry clock ticks, a small soft steel bell ding with a short quiet ringout. One sequence in a still wooden room, no voices or music."),
    "pencil": (1.6, False, "Graphite pencil drawing a small cross and one short straight line over thick textured paper on a wooden chart table. Close dry scratch with three different short strokes, soft pencil-lift tap, silence. No dialogue or other noise."),
    "repair": (2.1, False, "Hands drawing a waxed sailmaker's thread through stiff canvas aboard a sailboat, twice. Brief dry pull, a subtle creak of the weave, two muted thimble taps on a wood worktop. Restrained close-up foley, no background music or human voice."),
    "harbor": (6, False, "Quiet distant English harbor at first light as heard from a moored sailing boat. One far church-bell strike and two gentle gull calls, slight lapping off a stone quay in the distance. Unhurried, natural field recording, no human voices, melody or soundtrack."),
    "pulse": (3.5, False, "Close to a 1990s marine HF radio with the squelch open. A pair of very slow soft bass pulses from receiver interference rides beneath the delicate medium-low hiss of the radio, then fades. Restrained, ordinary electrical interference, no voices, no melody, horror stinger or jump in volume."),
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def read_key():
    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if key:
        return key
    for project in ("sailinggame", "24hrtowing", "home-twenty"):
        path = Path.home() / ".config" / project / "elevenlabs.key"
        if path.is_file():
            details = path.stat()
            if not stat.S_ISREG(details.st_mode) or details.st_uid != os.getuid() or details.st_mode & 0o077:
                raise RuntimeError("The ElevenLabs credential file must be private to its owner.")
            return path.read_text().strip()
    raise RuntimeError("Configure ELEVENLABS_API_KEY or a private ~/.config/sailinggame/elevenlabs.key.")


def generate(name):
    destination = OUTPUT / (name + ".mp3")
    if destination.exists():
        return
    seconds, loop, prompt = EFFECTS[name]
    body = {"text": prompt, "duration_seconds": seconds, "loop": loop, "model_id": "eleven_text_to_sound_v2"}
    headers = {"xi-api-key": read_key(), "Content-Type": "application/json", "Accept": "audio/mpeg"}
    request = urllib.request.Request(ENDPOINT, data=json.dumps(body).encode(), headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=120) as response:
            result = response.read()
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"{name}: ElevenLabs returned HTTP {error.code}") from None
    if len(result) < 512 or not (result.startswith(b"ID3") or result.startswith(b"\xff")):
        raise ValueError(f"{name}: ElevenLabs returned invalid audio")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUTPUT) as working:
        staged = Path(working) / destination.name
        staged.write_bytes(result)
        staged.replace(destination)
    print("Generated", name, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("effects", nargs="*", help="Names to generate; defaults to all missing effects")
    names = parser.parse_args().effects or list(EFFECTS)
    if unknown := set(names) - EFFECTS.keys():
        parser.error("Unknown effects: " + ", ".join(sorted(unknown)))
    # A small bounded batch also respects the service's concurrency limit.
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(generate, dict.fromkeys(names)))
