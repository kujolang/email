# Kujo Email · Can your agent stop sending?

[Watch the overview](https://kujo-email-overview-98740b7.devio-digital.workers.dev/) · [Transcript](transcript.txt) · [Captured results](proof.json)

A billing agent needs to send a receipt. What happens when it retries the same order? What changes when the address bounces? The 88-second film follows one receipt through the local CLI. The player pairs each chapter with selected results from that run.

## What the film demonstrates

- **00:12** Initialize an example domain from source with Kujo 1.11.0. Internet delivery stays off.
- **00:24** Discover ten tools through the MCP self-check. To use them, [start the API and issue a scoped credential](../../docs/MCP.md). The film illustrates how to separate billing and marketing access.
- **00:32** Replay a request with the same key. Both attempts return the same ID and leave one message queued.
- **00:40** Ingest the [hard bounce fixture](../../tests/dsn_hard.fixture). A new order to the suppressed address fails. Six events trace the decision without including the message body.
- **00:52** Review [mail security controls](../../docs/SECURITY.md). The film describes SPF, DKIM and authenticated SMTP transport. The local CLI example does not test live mail servers.
- **01:00** Evaluate a simulated window of 1,000 attempts with 200 deferrals. The plan limits concurrency to five and hourly volume to 250. The grid illustrates the aggregate counts. No load test took place.
- **01:12** Inspect the failing local Doctor report. The project is an unpublished preview. Review [production readiness](../../docs/PRODUCTION_READINESS.md) before considering internet exposure.

## Verify or rebuild

Run `node check.mjs` here with Node, Kujo 1.11.0, FFmpeg and ffprobe on PATH. The [replay](replay.mjs) uses temporary state and reserved addresses. It checks message IDs within each run and compares the selected fields with proof.json. The remaining checks cover the export, embedded captions and transcript. Use `node replay.mjs --record` only to refresh the evidence intentionally.

The animation combines a procedural orbital mail network with the BluePencil matrix and GalleyPack casefile Bloodshot sequences. The dither image, K mark and Departure Mono follow the [receipt film](../email/README.md). An original Sound score ducks under 22 ElevenLabs Siren v4 cues.

Run `npm ci` and `bash render.sh preview` for stills. Restore the private takes directory for a full render. To regenerate speech with authorization, run `cp script.json voice.json` and `node narrate.mjs --allow-tts`. Finish with `bash render.sh` and `node check.mjs`.
