# Vendored voice_assistant — FutureProofHomes

This directory is a **byte-identical copy of upstream ESPHome's `voice_assistant` component**,
pinned to the exact version in `requirements.txt` (currently **2026.12.0b1**), **except for two
additions**, every changed line marked with `# FPH:` / `// FPH:`.

## The one diff

- `voice_assistant.h`: a public getter, `get_continue_conversation()`, over the existing
  protected `continue_conversation_` member (plus its `// FPH:` comment block).

That flag is Home Assistant's authoritative "a listen window follows this answer" verdict: the
component sets it from the `continue_conversation` argument of `VOICE_ASSISTANT_INTENT_END`
(`voice_assistant.cpp`, `on_event`) and from `msg.start_conversation` on an announce
(`on_announce`), both strictly before `on_end` fires, and consumes it only afterwards (the
`STREAMING_RESPONSE` exit) — so it is valid when an `on_end` automation reads it. The remote sync
guard in `config/common/tts_routing.yaml` gates its silence padding on it, so a routed one-shot
answer no longer pays 0.5–2 s of closed mic and held ducking for a listen window that was never
going to open. Nothing else is changed, deliberately: the vendor exists for this one getter
(matching the `micro_wake_word` vendor's keep-maintenance-minimal rule).

A trailing-"?" text heuristic was considered and rejected in planning: LLM agents continue
conversations without a trailing question mark, a question mark does not guarantee continuation,
and the component truncates TTS text over 500 characters before any trigger sees it — the
false-negative direction resurrects the exact self-transcription bug the guard exists to close.
The flag matches Home Assistant's actual decision by construction.

## The second diff: local command caching (2026-12-16)

`wake_word_audio:` gains `local: true` and `command_lead:` (`__init__.py`, codegen calls
`set_wake_word_audio_local()`). Upstream's wake word audio exists for Home Assistant to verify
the wake; Satellite1s verify it on the device (`wake_verify`, a speech-to-text check) and only
wanted the other half - the cached microphone audio, so the command can follow the wake word
with no chime. In local mode:

- the ring buffers fill whenever an API client is connected (`wants_wake_word_audio_()`), not
  only when Home Assistant subscribes with the wake word audio flag;
- `FEATURE_WAKE_WORD_AUDIO` is not advertised and `is_wake_word_audio_active()` stays false, so
  Home Assistant never verifies, and the yaml's HA-verification paths stay dormant;
- microWakeWord's VAD is left as configured;
- `request_start()` accepts a detection up to `buffer_duration` old (wake_verify answers
  after the detection, up to its 3 s timeout);
- START_PIPELINE trims both channels to the audio from `command_lead` before the detection on,
  sends no wake word fields, and streams at once (`streaming_before_response_`), with no
  verdict timeout;
- a failed allocation sets `wake_word_audio_local_failed_`, and `is_wake_word_audio_buffering()`
  (new public getter; `start_wake` in `config/common/voice_assistant.yaml` reads it) goes false,
  so wakes fall back to the chime.

Re-apply all `FPH:` lines in `__init__.py`, `voice_assistant.h` and `voice_assistant.cpp` on a
re-sync.

## Re-syncing on an ESPHome bump

1. Bump `requirements.txt`, rebuild `.venv` (`scripts/setup_build_env.sh`).
2. Re-copy the component:
   `cp -R .venv/lib/python*/site-packages/esphome/components/voice_assistant/ esphome/components/voice_assistant/`
   (then delete `__pycache__`; keep this file).
3. Re-apply the `FPH:` lines (both diffs above) — `git diff` against the pre-copy state
   shows exactly what to restore.
4. Re-verify the flag's lifetime in the new upstream: set at `INTENT_END` and `on_announce`,
   reset only in `request_stop()` and per-turn reassignment, consumed after `on_end` — the
   contract `tts_routing.yaml`'s guard depends on.

## Exit plan

PR the getter upstream to esphome/esphome. Once released, delete this directory and the
`voice_assistant` entries in both `external_components` lists (`config/satellite1.yaml` and
`config/common/components.external.yaml`), and the guard keeps working against upstream unchanged.
