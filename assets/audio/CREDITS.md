# Sound credits

Every sound in this folder was generated for Little Industries with
[ElevenLabs Sound Effects](https://elevenlabs.io/sound-effects) using the
`eleven_text_to_sound_v2` model, or `eleven_text_to_sound_v3` where
`tools/generate_sfx.py` names it. The prompt, length and looping for each cue are recorded
in that script, which regenerates any missing file:

```sh
tools/generate_sfx.py --list
tools/generate_sfx.py --all
```

The files are used as generated. `scripts/game/audio_director.gd` balances their
loudness in the game. Rights to use and redistribute them follow the terms of the
ElevenLabs account that generated them.
