# Kujo Email · Two attempts, one queued receipt

[Watch the film](https://kujo-email-6b15efa.devio-digital.workers.dev/) · [Recorded CLI data](proof.json) · [Transcript](transcript.txt)

The agent submits an order receipt in the local preview. The film imagines a lost confirmation. The replay submits the identical request a second time with the same idempotency key, order-123. The CLI reports idempotent_replay and returns the first message ID. The local queue contains one message. No Internet mail is sent.

This demonstration covers repeat submissions to the same local state. It makes no claim about delivery to a recipient. The key must identify the intended operation. Both envelopes in the opening animation represent attempts for one order.

## Replay

With Kujo 1.11.0, Node, FFmpeg and ffprobe available, run `node check.mjs` here. It creates a temporary local state, verifies local mode before either request, submits the fixture twice and compares the queue and message data with proof.json. It checks message ID equality within each run before normalizing generated identifiers. It also checks the export and English captions.

The film abbreviates message arguments. The [replay](replay.mjs) and player include the full arguments, with reserved example addresses. The player displays recorded data only. To refresh the evidence intentionally run `node replay.mjs --record`.

## Production

The opening animation folds two envelopes into one. The command and key appear at eight seconds. A Bloodshot routing sequence illustrates the lost-confirmation scenario. The retry enters at sixteen seconds, followed by the replay flag, ID comparison, queue count and Kujo bumper.

The SiteKit Bloodshot routing layer and dither image come from the [ContentGraph production](https://github.com/kujolang/contentgraph/tree/main/media/contentgraph). The Kujo website SVG and Departure Mono follow the Commerce production. An original Sound score ducks under nine ElevenLabs Siren v4 cues.

Run `npm ci` here, then `bash render.sh preview` for stills. For a full render, restore the private takes directory or explicitly authorize regeneration with `node narrate.mjs --allow-tts`. Run `bash render.sh` and then `node check.mjs`.
