# Pre-certification hardening — 2026-09-06

This is a repository-local hardening record, not production certification or
an exhaustive security clearance. The requested deep-security-scan workflow
could not start under the unrestricted host permission profile; the user
explicitly authorized skipping that skill. Manual source review and executable
regressions continued. No public listener, Internet mail, DNS mutation,
infrastructure purchase or production credentials were used.

Email started clean on `main` at `acb3d4f746c0415a0e971f60c7dedbc4f9cd9164`.
The related Kujo source remained unchanged at
`de6928914c3dbf96ce34b2b367f6c60f39989679`. Tests use its existing release binary;
this sweep does not establish a fresh reproducible build of that binary.

## Findings ledger

All listed defects were reproduced or directly traced to the affected sink.
Severity describes the failure under the stated preconditions, not a CVSS score.

| ID | Severity / confidence | Contract and failure path | Disposition and regression evidence |
|---|---|---|---|
| PH-01 | High / confirmed | An unauthenticated HTTPS client sends a mutation head and stalls its body. The old handler acquires the service mutation lease before body intake, blocking other mutations. | Fixed: bounded intake precedes lease acquisition; upload authorization still precedes spooling and adoption rechecks authorization. `tests/https_mutation_admission.py` independently holds one body open while another POST returns 422, with no lease or message left behind. |
| PH-02 | High / confirmed | `has_key` returns integer 0/1, but missing-field guards compared it to boolean false. `{}` submission reaches a missing `kind` map index and terminates the worker. The same pattern affects SMTP, routing, feedback, cluster, MIME and MCP validators. | Fixed all such source comparisons. Real HTTPS missing-Host and empty-object negatives plus 12 VM/interpreter field/probe assertions retain coverage. |
| PH-03 | High / confirmed | The Python default urllib transport follows a redirect and forwards the bearer header to a different loopback origin. An API endpoint or intermediary able to redirect can disclose the credential. | Fixed with a redirect-refusing opener. Independent servers cover 301/302/303/307/308 and require zero destination requests. The old source fails the same test. |
| PH-04 | Medium / confirmed | TypeScript calls `response.text()` before checking size; an unending oversized response can consume unbounded memory and time. | Fixed default transport counts bytes during intake, cancels over 8 MiB and applies a 30-second abort deadline. A 9 MiB stream without EOF must fail before EOF. Custom transports remain trusted caller code. |
| PH-05 | Medium / confirmed | Prefix-only SDK URL policy accepts `http://localhost:80@outside.invalid`, whose actual destination is outside loopback. | Python/TypeScript parse the URL and check exact hosts; all SDKs reject userinfo and ambiguous components. Seven URL negatives per Python/TypeScript suite, plus Kujo request tests. |
| PH-06 | Medium / confirmed | Retry classification treats 3xx as remote acceptance; an operator or malformed result can mark a 354 intermediate response delivered. | CLI rejects it before mutation; the pure queue decision quarantines invalid classes and negative attempts. Core tests plus CLI assertions verify state/attempt preservation. |
| PH-07 | Medium / confirmed | Probe challenge fields enter SMTP commands. Missing fields crash validation; a challenge domain containing CRLF can inject commands before the probe's claimed no-DATA boundary. Requires a supplied challenge file. | Added shape, type, time/port and control-character validation before any socket. Offline negative contains an injected DATA command and must be rejected. |
| PH-08 | Medium / confirmed | A VM-defined callback passed into an imported Kujo function falls through an unhandled interpreter callable variant and returns integer 0. Existing SDK fixture tests use the interpreter and conceal this discrepancy. | **Open runtime defect.** Minimal reproduction: `../capability-gaps/imported-callback.kujo`; root cause and required bridge semantics in `../../docs/KUJO_CAPABILITY_GAPS.md`. Default network SDK VM tests are separate; callback parity is not claimed. |
| PH-09 | Low / confirmed | Fence's old directory zones map zero actual flat-layout files, so a passing scan is vacuous. Workcell's shell length/path checks do not exercise product rejection. | Fence now maps all 47 production modules and a temporary forbidden import must fail. Workcell runs actual core, missing-field, relay, MIME and parser tests with `--untrusted`. |
| PH-10 | Low / confirmed | Scanner fixture reads the clamd command with `recv(32)` and consumes a coalesced first frame; the broad suite fails nondeterministically. | Reads the exact command length. Independent test sends command and frames in one write; real malware integration is retained. |
| PH-11 | Low / confirmed | Muzzle verify/Eval force a missing debug binary; performance validation reads the historical output even when the campaign writes another path; smoke uses the unsupported Doctor alias. | Release fallback honors explicit runtime selection, validation follows the selected report, and smoke invokes the canonical Doctor profile integration. |
| PH-12 | Low / confirmed | The broad suite exhausts the SMTP fixture's 300 startup retries before receiving its first connection; the assertion is the startup check, not a protocol or per-IP rejection. | Startup retries now allow a bounded 60-second nominal window. Five-second socket timeouts, the session ceiling and all concurrency/protocol assertions remain unchanged. The resumed test passes all 27 checks. |

## Performance and context evidence

`performance-before.json` and `performance-after.json` preserve the paired
eight-message, concurrency-four runs on Darwin 25.6.0, x86-64, 12 logical CPUs.
Other verification was active, so these are contended development observations,
not statistically established speedups. Their `measured_at` is the harness's
fixed fixture clock; actual campaign times are in the Muzzle receipts.

| Surface | Before | After | Interpretation |
|---|---:|---:|---|
| HTTPS accepted messages/s | 0.362 | 0.393 | Eight completions, zero errors per run; too small for capacity inference |
| HTTPS p95 ms | 14,016.225 | 18,006.349 | Worse after; no latency improvement claimed |
| SMTP messages/s | 1.183 | 1.501 | No SMTP performance change; variation demonstrates measurement noise |
| Queue transition pairs/s | 0.349 | 0.379 | Includes two fresh CLI processes per pair |

The historical 64-message result (0.130 HTTPS/s, 68,616.592 ms p95) used Darwin
25.3.0 and a different workload size. It remains intact in
`../sustained-hardening/`; it is not the control for this comparison.
The defensible availability improvement is PH-01's stalled-body regression,
which timed out the second request before the fix and completes after it.
No bcrypt weakening, durability tradeoff or speculative runtime optimization
was introduced.

The additive CLI `--compact` flag preserves the complete parsed JSON and stable
ordering. Repeated output is byte-identical under a fixed clock. Queue status
shrinks 301 → 245 bytes (18.6%); DNS plan shrinks 2,926 → 2,032 bytes (30.6%).
These are byte reductions, not tokenizer measurements. Default pretty output
and existing schemas remain compatible. Full legacy traces are still detailed;
agents should use bounded event pagination when they need an event stream.
Raw test logs stay under Muzzle instead of being embedded in normal context.

## Verification and scope

Focused Eval executes the new regressions rather than checking a static pass
flag. Parser fuzzing repeats five VM and five interpreter campaigns (20,500
assertions), with identical corpus digest. Native gzip and single-entry ZIP
targets each run for 15 seconds with no crash/timeout/OOM artifact; this fresh
smoke does not replace the historical 120-second campaigns.

The first broad verify run stopped at PH-10 after passing earlier unit,
independent SMTP/MIME/DKIM, tenant-isolation, authorization, open-relay,
webhook, routing and crash-recovery suites. Because editing overlapped that
long run, it is not presented as an immutable before baseline. A fresh full
run and the affected focused integration workflow are required after the fixes.
Final run statuses and evidence references are recorded in `receipt.json`.

The fresh broad run then stopped at PH-12 after its earlier suites passed.
`precert-tail` resumes at that failed SMTP test and executes every remaining
Makefile test in order. This prefix/tail evidence is disclosed rather than
mislabeling the failed monolithic `verify` invocation as successful. Product
Eval runs independently. The first Loop attempt also rejected the new Spec's
mistyped `in_progress` status; correcting it to `in-progress` passes strict
validation without relaxing the schema.

Scent's VM preview completed and a 4,000-token-budget context pack selected
only this report, estimating 2,602 tokens with no redactions. It remains local
at `.muzzle/reports/precert-scent/`; its snapshot predates this final follow-up.
The attempted interpreter fallback failed on Scent's `add_argument` method and
is not used as successful evidence. No Watchdog telemetry or cost was invented
when the local read-only API request was denied.

Manual source review concentrated on the reproduced source-to-sink paths,
transport bounds, field guards, leases, result classification, credential
handling and verification integrity. Existing operational suites cover broader
storage, PostgreSQL, suppression, scheduler and protocol boundaries. Passing
those suites is bounded evidence; it does not prove every state machine or
public provider requirement has been exhaustively audited.

## Retained raw run references

Raw logs and Muzzle JSON/Markdown reports remain local under `.muzzle/`.

- Initial missing-runtime failure: `verify-1788703805642-6e6057845e1f4f83a28a4ccd735ef700`.
- Broad run exposing scanner fixture: `verify-1788703837666-1cc86c09c15b421a9a86ac0dc591e608`.
- Stalled-body before: `precert-admission-1788703984831-0807eeb2458a41bf8379da20a3fb4406`.
- Empty-object worker crash: `precert-admission-1788704337453-fb02bb9693de4ff184bfb661d4009b20`.
- Stalled-body after: `precert-admission-1788704512145-04cbdd42487c41b48cc5f4339a7963b9`.
- Paired load: `performance-load-1788704000088-53c1e11cd9b948419bb0bf1fe6d40c8e`, `performance-load-1788704236318-be3a67c3e9e34283b60ba0191eafe6fc`.
- SDK transport: `precert-sdk-1788705705563-2c3094f36e504c3b980e86601758a9a3`.
- Parser soak: `protocol-fuzz-soak-1788705430307-f1ea166afddd485aa82a8ddf5f4c346c`.
- Native fuzz: `native-binary-fuzz-1788705428981-3672d8739ec74c01aea2100f8b214209`.
- First focused Eval: `precert-eval-1788705831879-e53d24b8756e403cb34a82e62024adfe`.

RunLedger `2026-09-06-codex-email-precertification-hardening-001` includes a
provenance correction: its initial relative `--repo .` resolved to the
RunLedger repository. The explicit Email baseline above is authoritative.

## Standards and remaining gates

Final verification on 2026-09-06: product Eval passed 136/136 with zero skips
(`eval-1788706644272-25f4011741ad444b84b7bf5d4ce4478c`); focused Eval passed
2/2. The resumed repository tail passed every remaining Makefile test
(`precert-tail-1788708108754-4e1d0e9539aa410088fd7fad9f274f66`), including
the corrected concurrent SMTP fixture and PostgreSQL service, CAS and recovery
suites. This completes test-list coverage together with the successful prefix;
the monolithic verify invocation itself failed. Configured Loop gates passed
12/12 with a partial verdict. See `receipt.json` and `product-eval-summary.json`.

Workcell did **not** pass. A locally built, non-root Linux Kujo image was
available without a registry pull, but macOS temporary-directory bind sharing
caused the first launched workload to miss its test files. That failed receipt
(`wc-c1b9a2ce228549dea67ada18d14f7e65`) passed integrity verification only.
After switching TMPDIR to an owner-controlled shared directory, the existing
Colima daemon became unavailable; `colima status` reported it stopped. No VM
was provisioned or restarted. The retained image uses an existing Linux debug
binary, not a verified rebuild of the host runtime. Once the daemon is restored,
rerun against a clean checkout using the existing local image:

```sh
DOCKER_HOST=unix:///Users/robertdevore/.colima/default/docker.sock \
TMPDIR="$PWD/.muzzle/reports/workcell-tmp" \
KUJO="$PWD/../kujo/target/release/kujo" \
../workcell/bin/workcell run --file workcell.json --repo "$PWD" --no-pull --summary
```

The temporary directory must exist with mode 0700. This is a remaining local
verification blocker, separate from the ten external certification gates.

Checked primary documentation on 2026-09-06:
[RFC 5321 reply classes](https://www.rfc-editor.org/rfc/rfc5321.html#section-4.2.1),
[Python redirect handlers](https://docs.python.org/3/library/urllib.request.html#urllib.request.HTTPRedirectHandler),
and [Fetch redirect processing](https://fetch.spec.whatwg.org/#http-redirect-fetch).
The 3xx SMTP class is intermediate; HTTP redirect policy is an explicit SDK
credential boundary. No claim is made that all dated provider requirements
were refreshed during this slice.

PH-08 remains unresolved. Public DNS/PTR, listener, provider enrollment,
external relay, production object-store/database, delivery and capacity
certification remain incomplete under `agent/PRODUCTION_CERTIFICATION_HANDOFF.md`,
`agent/TODO.md` and `docs/PRODUCTION_READINESS.md`. The broader requested sweep
cannot be called complete while the runtime defect and exhaustive-review scope
remain open.
