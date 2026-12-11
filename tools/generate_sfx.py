#!/usr/bin/env python3
"""Generate Little Industries' sound library with ElevenLabs. Requires Python 3.9+.

The key comes from ELEVENLABS_API_KEY or ~/.config/home-twenty/elevenlabs.key (mode 600)
and is never written anywhere else. Existing files are kept, so a rerun only fills gaps.
  tools/generate_sfx.py --list
  tools/generate_sfx.py --all
  tools/generate_sfx.py axe_chop tree_fall
"""

import argparse
from dataclasses import dataclass
import fcntl
import http.client
import json
import os
from pathlib import Path
import stat
import sys
import tempfile
import urllib.error
import urllib.request


PROJECT = Path(__file__).resolve().parents[1]
DESTINATION = PROJECT / "assets" / "audio"
KEY_FILE = Path.home() / ".config" / "home-twenty" / "elevenlabs.key"
ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"
V2 = "eleven_text_to_sound_v2"
V3 = "eleven_text_to_sound_v3"


@dataclass(frozen=True)
class Cue:
    seconds: float
    loop: bool
    prompt: str
    model_id: str = V2
    # A shorter prompt for v3 if v2 rejects the long one.
    fallback: str = ""


CUES = {
    # Ambience.
    "amb_valley": Cue(22, True, "A calm spruce forest valley on a mild summer afternoon. Soft steady breeze through conifer needles, a few distant songbirds and the occasional far-off woodpecker. Natural stereo field recording with an even level at both ends for a seamless loop. No voices, no music, no vehicles, no water."),
    "amb_river": Cue(15, True, "A gentle shallow river flowing over smooth stones in a forest valley. Continuous soft babbling and burbling with a light airy wash. Even level from start to finish for a seamless loop. No birds, voices, music or wind gusts."),
    # Work in the valley.
    "axe_chop": Cue(0.6, False, "One single axe blow biting into the trunk of a standing spruce tree outdoors. A crisp woody thock with a short ring of the handle. Close natural foley, immediate onset, no second strike, no voices or music."),
    "tree_fall": Cue(3.0, False, "A tall spruce tree cracks at the cut, creaks, and falls through the air with a rushing swish of branches before landing on the soft forest floor with a heavy muffled thud. Outdoor field recording, no chainsaw, voices or music."),
    "hammer": Cue(0.6, False, "A single carpenter's hammer strike driving an iron nail into a pine board on a building site outdoors. Bright woody knock with a little metallic ping. Immediate onset, no voices or music."),
    "saw_hand": Cue(1.6, False, "Two long strokes of a hand-powered pit saw cutting lengthwise through a spruce log outdoors. Rhythmic rasping of steel teeth through wood with soft sawdust hiss. No voices, engines or music."),
    "saw_steam": Cue(2.5, False, "A steam-driven circular saw biting into a log in an old open-sided sawmill. The spinning blade's whine rises as it bites, a short rough rip through the timber, then eases off. No voices, music or alarms."),
    "workshop": Cue(1.4, False, "Close-up recording of a carpenter at a workbench: one loud, clear rasping stroke of a hand plane along a pine board with curling shavings, then two crisp mallet taps on a chisel. Clear and present, immediate onset. No voices or music."),
    "pick": Cue(0.8, False, "A steel pickaxe striking a rock face in a small quarry, a sharp crack with small stone chips scattering. Outdoor recording, single strike, no voices, explosions or music."),
    "chisel": Cue(1.2, False, "Close-up recording of a stonemason striking a steel chisel with a heavy wooden mallet on a limestone block. Two loud, sharp, bright metallic chinks with stone grit crumbling. Clear and present, immediate onset. No voices or music.", V3),
    "mallet": Cue(1.2, False, "Close-up recording of a heavy wooden mallet hammering an oak peg into a timber beam. Two loud, solid, deep wooden knocks. Clear and present, immediate onset. No voices or music.", V3),
    "steam_puff": Cue(1.0, False, "A small stationary steam engine releasing one short puff of exhaust steam with a soft mechanical chuff. Outdoor, single puff, no whistle, voices or music."),
    "drop_wood": Cue(0.5, False, "An armful of sawn pine boards set down onto a timber stack outdoors, a short hollow wooden clatter that settles quickly. Close foley, no voices or music."),
    "drop_stone": Cue(0.5, False, "A dressed stone block set down on a stack of other blocks, one heavy dull knock with a little grit. Close outdoor foley, no voices or music."),
    # The Iron Hills, the market town, electrification and the locomotive works.
    "hot_iron": Cue(1.7, False, "Close field recording in a small open smithy. Two spaced hammer strikes on a hot iron bar laid across an anvil. A low weighty knock with a bright, quickly damped metallic ring. No voices or music.", V3),
    "furnace": Cue(2.8, False, "The short breath of a hand bellows feeding a small roaring charcoal furnace. Soft air rushing, a few glowing embers crackle, then it settles. Close natural foley with no voices or music.", V3),
    "rollers": Cue(2.6, False, "A pair of heavy iron mill rollers taking one length of hot bar. A deep geared whir and a low metallic shudder, ending in a little clack. Historical mill ambience, no alarm, voices or music.", V3),
    "grain_mill": Cue(2.4, False, "Grain cascading into a small wooden hopper and two heavy millstones grinding it into flour. Dry granular scrape, wood creak, soft rhythmic turning, no voices or music.", V3),
    "fruit_press": Cue(2.2, False, "The wooden ratchet of an apple press takes two slow turns, the apples compress and a little stream of juice trickles into a pail. Close natural foley with no voices or music.", V3),
    "loom": Cue(2.0, False, "A wooden weaving loom working in a country shed. Shuttle taps left and right, treadle knocks and the reed beats back twice. Gentle precise wooden rhythm, no voices or music.", V3),
    "machine_lathe": Cue(2.5, False, "A belt-driven machinist's lathe cutting an iron axle in an old railway workshop. Soft leather belt tick and the steady fine rasp of the cutter on spinning iron. No voices or music.", V3),
    "dynamo": Cue(2.8, False, "A small early electric dynamo spinning up under load, a quiet rising armature hum with a soft rhythmic brush vibration. Close recording with a gentle natural finish. No sparks, voices or music.", V3),
    "drop_iron": Cue(0.65, False, "Two short iron castings set down together in a timber wagon, heavy muted clunks and a brief metallic tick, immediately settling. Close foley, no voices or music.", V3),
    # The railway.
    "works_whistle": Cue(3.4, False, "A newly built valley steam locomotive sounds its own distinctive brass three-chime whistle: a short call followed by a longer warm chord, releasing to a little breath of steam. A quiet outdoor echo, close enough to hear the valves. Only the whistle, no music or voices.", V3),
    "train_whistle": Cue(2.2, False, "A small steam locomotive's brass whistle sounding one long friendly blast from a little way off across a quiet valley, with a soft natural echo. No train movement, voices or music."),
    "train_arrive": Cue(6.0, False, "A small steam tank engine with two wooden freight wagons rolling slowly into a country station. Chuffing that slows, wheels clicking over rail joints, a gentle squeal of brakes and a final hiss of steam as it stops. No voices, bells or music."),
    "train_depart": Cue(7.0, False, "A small steam locomotive pulling away from a country station with loaded freight wagons. A couple of slow heavy chuffs, couplings clanking taut, then the chuffing gradually quickens and fades into the distance. No whistle, voices or music."),
    "load_wagon": Cue(0.6, False, "A crate of goods lifted onto a wooden railway flat wagon, one solid hollow wooden thump with a faint creak of the wagon. Close outdoor foley, no voices or music."),
    # Interface and moments.
    "ui_tap": Cue(0.5, False, "One soft short click of a small wooden toggle on a tabletop model control panel. Clean, warm and quiet, immediate onset and very short tail. No voices or music.", V2, "Soft wooden click, very short."),
    "ui_open": Cue(0.5, False, "A sheet of heavy paper slid quickly out across a wooden desk, a short soft swish. Close foley, immediate onset. No voices or music.", V2, "Quick soft paper swish."),
    "ui_close": Cue(0.5, False, "A sheet of heavy paper slid back and tucked away on a wooden desk, a short soft swish that ends with a tiny tap. No voices or music.", V2, "Short paper swish ending in a tap."),
    "ui_place": Cue(0.8, False, "A wooden survey stake pushed firmly into soft ground with one satisfying muffled thunk. Close outdoor foley, single hit, no voices or music."),
    "ui_error": Cue(0.5, False, "A dull low muted knock on a hollow wooden box, short and soft, like a gentle no. No buzzer, voices or music.", V2, "Dull low wooden knock."),
    "ui_turn": Cue(0.6, False, "A heavy wooden tabletop model turntable rotating a quarter turn, a short low smooth rumble ending in a soft click into place. No voices or music."),
    "stamp": Cue(0.6, False, "A rubber stamp pressed firmly onto a paper order form on a wooden counter, one crisp thump with a faint paper crinkle. Close foley, no voices or music."),
    "coins": Cue(1.2, False, "A small handful of old brass and copper coins poured into a wooden cash tray, a bright jingle that settles. Close foley, no voices or music."),
    "paper": Cue(0.7, False, "A new paper order slip pinned to a cork board, a light paper flutter and one soft pin tap. Close foley, no voices or music."),
    "bell": Cue(1.6, False, "A small brass handbell rung twice, bright and warm, like a station master announcing good news. Natural room tone and short ringing decay. No voices or music."),
    "build_done": Cue(1.8, False, "The last two hammer blows on a new timber building followed by the soft creak of the frame settling and one small brass bell ding. Outdoor foley, no voices or music."),
    "demolish": Cue(1.6, False, "A small wooden shed being pulled down, planks creaking and clattering into a heap with a puff of dust. Outdoor foley, no voices, explosions or music."),
    "hire": Cue(1.0, False, "Boots stepping off a train onto a wooden station platform, three firm footsteps and the thump of a canvas bag set down. Close outdoor foley, no voices or music."),
    "celebration": Cue(5.0, False, "A small village church bell ringing several joyful peals across a valley, answered by a long steam locomotive whistle in the distance. Outdoor, natural echo. No voices, cheering or music."),
}


def api_key():
    value = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not value:
        try:
            with KEY_FILE.open(encoding="utf-8") as handle:
                info = os.fstat(handle.fileno())
                if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
                    raise ValueError(f"Use a key file owned by you with mode 600: {KEY_FILE}")
                value = handle.read(2048).strip()
        except FileNotFoundError:
            pass
    if not value:
        raise ValueError(f"Set ELEVENLABS_API_KEY or put the raw key in {KEY_FILE} (mode 600).")
    if not value.isascii() or not value.isprintable() or any(c.isspace() for c in value):
        raise ValueError("The API key must contain one token.")
    return value


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def looks_like_mp3(header):
    return header[:3] == b"ID3" or (len(header) >= 2 and header[0] == 0xFF and header[1] & 0xE0 == 0xE0)


def request_sound(name, key, prompt, model_id):
    cue = CUES[name]
    body = json.dumps({
        "text": prompt,
        "duration_seconds": cue.seconds,
        "loop": cue.loop,
        "model_id": model_id,
    }).encode()
    request = urllib.request.Request(ENDPOINT, data=body, headers={
        "Content-Type": "application/json", "Accept": "audio/mpeg", "xi-api-key": key,
    })
    opener = urllib.request.build_opener(NoRedirect())
    with opener.open(request, timeout=120) as response:
        sound = response.read()
        expected = response.headers.get("Content-Length")
        if (expected and int(expected) != len(sound)) or len(sound) < 512 or not looks_like_mp3(sound):
            raise ValueError(f"{name}: ElevenLabs returned incomplete or unexpected audio.")
    return sound


def generate(name, key, destination):
    cue = CUES[name]
    try:
        try:
            sound = request_sound(name, key, cue.prompt, cue.model_id)
        except urllib.error.HTTPError as error:
            error.close()
            if error.code != 400 or cue.model_id == V3:
                raise
            print(f"  {name}: v2 declined the prompt, trying v3", flush=True)
            sound = request_sound(name, key, cue.fallback or cue.prompt, V3)
    except urllib.error.HTTPError as error:
        error.close()
        raise ValueError(f"{name}: ElevenLabs returned HTTP {error.code}. Check key permissions, credits and rate limits.") from None
    except http.client.IncompleteRead:
        raise ValueError(f"{name}: transfer ended early. No audio file was written.") from None
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=destination.parent, prefix=f".{name}-", delete=False) as handle:
            temporary = Path(handle.name)
            handle.write(sound)
            handle.flush()
            os.fsync(handle.fileno())
        temporary.replace(destination)
    finally:
        if temporary:
            temporary.unlink(missing_ok=True)


def run():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cues", nargs="*", metavar="CUE", help="one or more cue IDs from --list")
    parser.add_argument("--list", action="store_true", help="list cues without contacting ElevenLabs")
    parser.add_argument("--all", action="store_true", help="generate all missing cues (uses API credits)")
    args = parser.parse_args()
    if args.list:
        for name, cue in CUES.items():
            print(f"{name:15s} {cue.seconds:4.1f}s  {'loop' if cue.loop else 'one-shot'}")
        return
    if bool(args.cues) == args.all:
        parser.error("specify cue IDs or --all")
    names = list(CUES) if args.all else list(dict.fromkeys(args.cues))
    unknown = [name for name in names if name not in CUES]
    if unknown:
        parser.error("unknown cue(s): " + ", ".join(unknown))
    DESTINATION.mkdir(parents=True, exist_ok=True)
    directory_fd = os.open(DESTINATION, os.O_RDONLY)
    try:
        fcntl.flock(directory_fd, fcntl.LOCK_EX)
        key = None
        for name in names:
            destination = DESTINATION / f"{name}.mp3"
            if destination.exists():
                with destination.open("rb") as handle:
                    if destination.stat().st_size < 512 or not looks_like_mp3(handle.read(4)):
                        raise ValueError(f"{destination} is not a valid MP3. Move it aside before regenerating.")
                print(f"Kept {destination.name}")
                continue
            if key is None:
                key = api_key()
            print(f"Generating {name}…", flush=True)
            generate(name, key, destination)
            print(f"Wrote {destination.name}")
    finally:
        os.close(directory_fd)


if __name__ == "__main__":
    try:
        run()
    except (ValueError, OSError) as error:
        sys.exit(str(error))
