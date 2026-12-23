# Kujo capability-gap report

## Public preview runtime

The local preview targets Kujo 1.11.0. The Kujo normalization tests run in
both engines. The message submission wire-schema test uses a Draft 2020-12
validator because the native validator rejects keywords used in the public
schema, including `maxProperties` and `propertyNames`. The public schema and
runtime message enforcement retain their existing constraints. The dated
entries below describe the historical source-pinned campaigns.

## CAS directory publication runtime requirement, 2026-09-26

Atomic tenant-directory publication additionally uses `create_temp_dir`,
`publish_directory_noreplace` and `os_rmdir`, present in the immutable Kujo
`3efa60cf2e7dc89607a9988509b16cc125375140` source snapshot. Restricted creation
requires filesystem-read/write/delete; object access in an existing tenant
does not grant extra capabilities. `tests/blob_directory_publication.sh` checks
both engines. The retained host binary passes, but the older Linux Workcell
binary fails with `Undefined variable: create_temp_dir`; its earlier receipts
cannot certify this change. Source-pinned Linux replacement verification is
tracked in `evidence/source-pinned-certification/README.md`. No sibling source
change is needed, and a version string alone is not a sufficient prerequisite.

The selected runtime's `scripts/fuzz_smoke.sh` still invokes mutable
`cargo +nightly` (lines 108, 143 and 148). Email records the actual compiler in
its fuzz receipt. Pinning/reconciling that runner with the previously recorded
dated-toolchain fix is a Kujo follow-up, not an Email implementation change.

`evidence/capability-gaps/temp-directory-mode.kujo` reproduces a second runtime
contract mismatch on the pinned source build: with shell `umask 022` and
`EMAIL_DIRECTORY_PROBE` set to a disposable existing directory, both engines
emit `{"mode":493}` (0755), although `docs/STANDARD_LIBRARY.md` calls
`create_temp_dir` private. `web_data.rs` uses `tempfile::Builder::tempdir_in`
without specifying restrictive permissions; the same implementation remains
at inspected Kujo `6a78e37`. Email mitigates this by staging beneath its existing
0700 root and applying 0700 before publication. Kujo should create directories
with restrictive permissions from the outset and add mode/parity tests, or
correct its documented guarantee and audit consumers. Other consumers were
not assessed; no cross-project exploit is claimed. This follow-up does not
require changing Email's stored format or broadening its capabilities.

## Resolved type-metadata mismatch, 2026-09-12

With the retained `114a5a9` runtime, `type(contains("abc","z"))` is `"int"`
and its value is `0`; array membership returns Boolean. The corresponding
`contains` function signature in `src/type_checker.rs` advertises a Boolean
return for string arguments. Consequently, a correct `contains(value,"@") == 0`
comparison receives a Bool/Int warning, while `== false` silently fails to
detect absence at runtime. Email's [hardening audit](audits/repository-hardening.md)
records reproduced routing and validation defects from this mismatch.

Kujo commit `1b694de` corrects argument-sensitive global `contains` metadata
with static and VM/interpreter regressions, preserving integer string predicates,
Boolean array/dictionary membership and user-function shadowing. Commit
`d054d87` also balances inference depth across early returns; 28 type-checker
tests pass, including 2002 sequential shallow builtin calls. Both are pushed to
`codex/kennel-tool-import-isolation`; this does not claim a main-branch merge.
The retained Email acceptance runtime predates these static-diagnostic fixes.
Email keeps explicit integer comparisons and the distinction in `AGENTS.md`.
The unsupported string method syntax is not a replacement for global `contains`.

## Previously resolved capability work

Verified against the current local `kujolang/kujo` source, tests and standard-library inventory through 2026-09-06.

Resolved runtime defect (Kujo `c3522a8`): a VM-defined callback passed into an imported function
returns integer `0` instead of the callback's dictionary. Run
`kujo run evidence/capability-gaps/imported-callback.kujo` from Email and repeat
with `--interpreter`: expected `{"status":202}`, observed VM `0` and interpreter
`{"status":202}`. Kujo `src/vm.rs::call_interpreter_callable` passes a
`BytecodeFunction` into the interpreter; the interpreter's `Expr::Call` match
does not handle that variant and falls through to `Value::Int(0)`.
The existing imported-function parity tests cover scalar arguments and imported
async functions, not this reverse callback boundary. A reusable bridge must
preserve lexical captures, globals, capability policy, errors and bounded
recursion; an Email-specific Rust workaround would not resolve the defect.
The generic bridge now preserves those boundaries, including dictionaries
returned by awaited VM callbacks. Eight Rust process contracts pass against
the corrected Linux runtime in both execution modes. Injected SDK transports
are now required in both VM and interpreter. The follow-up's final campaign is
recorded separately in `evidence/runtime-followup/README.md`.

Email now requires a Kujo source build containing `c3522a8` (or a later release
that includes it). Published v1.3.1 predates this addition; its version number
alone is not sufficient. `byte_length(value)` is the new capability-free,
allocation-free UTF-8/raw-byte size primitive. Before the change, a minimal
`print(byte_length("é"))` program failed with an undefined function; `len`
counts Unicode scalars and the existing Email fallback encoded the entire
input as Base64. Rust contracts cover empty, ASCII, multibyte and raw octet
inputs, arity/type errors and restricted VM/interpreter parity. Email adopted
it only after the generic runtime commit was pushed.

| Capability | Evidence | Classification | Disposition |
|---|---|---|---|
| Raw TCP listen/accept/connect/send/receive plus peer metadata/timeouts | `src/interpreter/native_functions/network.rs`; Kujo commits `bd1fdd0`, `eaff4f3` | available generic primitive | `tcp_info` now exposes socket-derived peer/local address, IP and port fields; Email uses these with 1–600000 ms timeouts and address-scoped concurrent-service admission without parsing ambiguous combined addresses |
| Programmable HTTP server/routes | `http_server`, `http_listen`, bounded ordinary routes and `HttpServer.route_upload`; Kujo commits `7e3cd9d` and `8910418` | available generic primitive | ordinary bodies cap at 8 MiB; upload routes authorize metadata before descriptor-relative fixed-memory streaming to owner-only spools up to 64 MiB with VM/interpreter parity |
| Atomic no-replace retained-file adoption | `publish_file_noreplace`, capability and collision tests; Kujo commit `8910418` | available generic primitive | same-filesystem publication returns explicit unlink, directory-sync, inode-identity and verification facts and requires both filesystem-write and filesystem-delete |
| Static HTTPS server | `src/serve_http.rs` accepts cert/key | available CLI mechanism | not a TLS socket API |
| TLS client/server socket and STARTTLS upgrade | `tls_connect`, `tls_acceptor`, `tls_upgrade_client`, `tls_upgrade_server`, `tls_send`, `tls_receive`; Kujo commits `32df023`, `f5bbdf5` | available generic primitive | integrated into outbound delivery, host readiness, concurrent inbound/submission services and the native HTTPS service; VM fixed-dictionary option literals now preserve the interpreter allowlist, bounds and TLS-version contract |
| Bounded concurrent native-TLS HTTP service | `src/https_service.kujo`, `parallel_map`, TLS/socket/database primitives | resolved Email-specific service boundary | strict one-request HTTP/1.1 framing, TLS 1.2+, fixed worker/per-IP/rate/session ceilings, preflight streaming uploads, per-connection certificate reload, durable drain/resume and expired process-kill lease recovery pass independent integration tests; live public deployment evidence remains operational work |
| Certificate inspection/SNI/hostname verification | `tls_info` and mandatory verification in `src/interpreter/native_functions/tls.rs`; round-trip test | available generic primitive | SHA-256 fingerprints and negotiated protocol/cipher exposed without key material |
| DNS A/AAAA/MX/TXT/PTR/TLSA lookup and negative response identity | `dns_lookup_*`; Kujo commits `5d9fdc2`, `7733dbb`, `293c65f` | available generic primitive | integrated into Email DNS verification, recursive SPF and RFC 9989 DMARC with bounded deterministic envelopes, stable `response_code`/`name_exists` fields and network-client capability gates; NXDOMAIN is distinguishable from NOERROR/NODATA without parsing error prose |
| IPv4/IPv6 CIDR membership | `ip_cidr_contains`; Kujo commit `7733dbb` | resolved generic standard-library gap | capability-free, family-aware, bounded-prefix matching with VM/interpreter parity; Email uses it for deterministic SPF `ip4`, `ip6`, `a` and `mx` evaluation |
| Fully expanded canonical IP literal | `ip_classify.expanded_address`; Kujo commit `fe67c72` | resolved generic standard-library gap | capability-free deterministic IPv4 dotted form and eight-group lowercase IPv6 form with Rust/security-boundary tests; Email uses the reusable field to produce RFC 7208 IPv6 nibble macros without reimplementing IP parsing |
| Bounded async interpreter worker runtime | fixed 8 MiB Tokio worker-stack budget plus one shared scheduler thread in Kujo CLI/runtime; Kujo commits `2a5612c`, `ccc114f` | resolved generic runtime gap | the smallest concurrent inbound-SPF fixture reproduced a deterministic stack overflow on the prior 2 MiB default; the HTTPS fixture then exposed host-CPU-derived thread growth near process limits. Fixed non-configurable stack and thread budgets preserve bounded resources while nonblocking tasks interleave and explicitly bounded blocking/Rayon lanes retain parallelism |
| Explicit externally supervised service lifetime | default `kujo run` terminated healthy long-lived services after 120 seconds; Kujo commit `2c9c9d8` adds `--scheduler-no-timeout`, mutually exclusive with `--scheduler-timeout-ms` | resolved generic runtime gap | the safe default remains a finite 120-second scheduler deadline. Email selects no-deadline mode only for five recognized daemon commands that retain bounded workers, sockets and leases under systemd. CLI/unit/security-contract tests pass, a 64-message run exceeds 120 seconds without termination, and all five units pass a 130-second Ubuntu systemd soak plus forced restart and VM reboot recovery |
| Imported async Kujo function invocation | minimal module import/call/await fixture plus VM/interpreter parity test; Kujo commit `ccc114f` | resolved generic runtime gap | imported async functions now retain arity, captured environment, capability policy and promise behavior through both VM interpreter-call bridges instead of producing a non-callable fallback value |
| Nearest lexical capture for duplicate block-local names | captured-dictionary and imported-return callback fixtures with repeated block-local bindings; Kujo commit `a94c63d` | resolved generic VM gap | VM closure capture now selects the nearest active lexical slot rather than the first same-named slot in a large function, preserving interpreter parity for MTA-STS and bounded service callbacks |
| DNSSEC validation awareness | per-record proof plus envelope status in `kujo.dns.lookup.v1` | available generic primitive | DANE callers must fail closed unless status is `SECURE` |
| SQLite/WAL and transactions | unified `db_*` builtins and examples | available generic primitive | used by local queue foundation |
| SQLite immediate write transactions | `evidence/capability-gaps/sqlite-immediate-transaction-gap.kujo` originally failed because `db_begin_immediate` was undefined and raw `BEGIN IMMEDIATE` was invisible to Kujo transaction tracking; Kujo commit `a3be841` | resolved generic standard-library gap | capability-gated `db_begin_immediate` acquires SQLite's reserved write lock before reads, honors the connection busy timeout, participates in ordinary `db_commit`/`db_rollback`, rejects nesting and non-SQLite databases, and has Rust plus VM/interpreter evidence; Email uses it for atomic concurrent send-limit check-and-reserve |
| Typed PostgreSQL parameters | `evidence/capability-gaps/postgres-typed-parameters-gap.kujo` initially failed because all values were stringified; Kujo commit `67c0cbe` | resolved generic database gap | `db_execute` and `db_query` preserve text, integer, float, boolean and SQL null values, range-check integer server types and return deterministic incompatible-type errors; Email uses the primitive for versioned cluster state and leases |
| Synchronous PostgreSQL under the async CLI | the typed-parameter probe panicked with a nested-runtime error when run through `kujo run --interpreter`; Kujo commit `06f0900` | resolved generic runtime gap | tree-walking execution now uses the same dedicated OS-thread boundary as VM execution, preserving capability policy while keeping the synchronous PostgreSQL driver's internal runtime outside the CLI Tokio context; database unit tests, a live probe and the cluster integration pass |
| PostgreSQL calls inside parallel workers | the schema-v7 scheduler integration reproduced `Cannot start a runtime from within a runtime` first on connect and then on query/client destruction inside `parallel_map`; Kujo commit `fe68318` | resolved generic runtime/database gap | synchronous PostgreSQL connect, query, execute, transaction and destruction now run on a scoped runtime-safe blocking thread; 840 library tests and the real supervised PostgreSQL scheduler pass without an Email-specific process shim |
| Verified PostgreSQL TLS connection | `db_connect_postgres_tls`, Rust boundary tests, `kujo/tests/postgres_tls.sh`, `email/tests/postgres_cluster_tls.sh`; Kujo commit `985454b` | resolved generic database/security gap | the database-capability-gated Kujo primitive accepts an explicit bounded public CA PEM bundle and TCP host, forces PostgreSQL TLS even if input requests `sslmode=disable`, requires TLS 1.2+, trusts only the supplied bundle, verifies the peer hostname, rejects malformed/untrusted/mismatched/plaintext peers, and returns deterministic failures without reflecting credentials or trust material; Email uses it by default and retains plaintext only for a double-gated loopback fixture |
| Immutable read-only SQLite inspection | `db_connect_readonly`; Kujo commit `12b07f2` | resolved generic standard-library gap | database-capability-gated inspection opens only existing checkpointed SQLite files in immutable/read-only mode, creates no WAL/SHM sidecars, rejects writes and fails closed on a non-empty WAL; canonical Email Doctor uses it instead of opening or migrating state through the ordinary writable connector |
| External Doctor profile argument and structured-report preservation | workflow-pack process runner, registry, composed report and renderers; Kujo commit `12b07f2` | resolved generic Doctor framework gap | profile arguments such as `--deep` are forwarded, profile JSON receives a 1 MiB/10,000-line ceiling with explicit truncation failure, and optional readiness, production-send and bounded profile data survive canonical JSON/human/Markdown composition |
| RSA/HMAC/SHA and private-file write | standard library and crypto tests | available generic primitives | DKIM relaxed canonicalization and RSA-SHA256 signing implemented in Email; lifecycle/DNS/wire integration remains |
| Owner-only streaming authenticated-encryption outputs | `evidence/capability-gaps/private-stream-encryption-mode-gap.kujo`; Kujo crypto unit test; Kujo commit `9b80b11` | resolved generic standard-library/security gap | `aes_encrypt_file_stream` and `aes_decrypt_file_stream` previously used ordinary file creation and could expose backup plaintext or ciphertext under a permissive umask. Kujo now creates both temporary and final outputs as mode 0600 on Unix before writing bytes, preserves atomic publication and rejects tampering. Email uses the reusable primitive for encrypted PostgreSQL disaster-recovery archives and never exposes backup keys in receipts. |
| Precise per-socket timeout configuration | `tcp_set_timeouts` and `tcp_info`; Kujo commit `bd1fdd0` | available generic primitive | bounded per-connection read/write policy survives STARTTLS; destination scheduler policy remains Email work |
| Strict base64-to-UTF-8 decode without filesystem or lossy conversion | `decode_base64_utf8`; Kujo commit `d7c7db2` | available generic primitive | used by SMTP AUTH PLAIN/LOGIN credential exchange; malformed base64 and invalid UTF-8 fail deterministically |
| Strict bounded registered-charset decoding | `evidence/capability-gaps/charset-decode-gap.kujo` initially failed because `decode_charset` was undefined; Kujo commit `9c59c84` | resolved generic standard-library gap | capability-free `decode_charset(bytes, charset, max_output_bytes)` rejects malformed input rather than replacing it, preserves MIME ISO-8859-1 semantics, supports registered legacy encodings, caps input/output at 64 MiB and has VM/interpreter parity; Email uses it for RFC 2047 encoded words and RFC 2231 parameters |
| Bounded streaming transfer plus charset conversion | `evidence/capability-gaps/charset-file-range-gap.kujo` initially failed because `decode_text_file_range_info` was undefined; Kujo commit `52aac34` | resolved generic standard-library gap | filesystem-read-gated `decode_text_file_range_info` composes strict identity/Base64/quoted-printable decoding with strict registered-charset conversion, independently hashes raw and normalized UTF-8 identities, caps decoded and UTF-8 output at 64 MiB, retains only a caller-capped prefix, preserves multibyte sequences across chunks and has VM/interpreter parity; Email requests a zero-byte prefix for persisted MIME inspection |
| Per-request HTTP SSRF controls and response ceiling | `http_request` destination policy, DNS pinning, redirect denial and `max_response_bytes`; Kujo commits `64b3342` and `768e09d` | available generic primitive | Email production webhooks force private/link-local denial that cannot be relaxed globally, pin validated DNS answers, refuse redirects and cap responses at 64 KiB; loopback is an explicit fixture-only profile |
| Streaming file HTTP policy controls and private download publication | Kujo `0d692c1`, `evidence/capability-gaps/http-file-policy-options-gap.kujo`, `http_upload_file`, `http_download_file`, Rust unit tests and VM/interpreter security-boundary tests | resolved generic standard-library/security gap | the existing file streaming primitives had fixed timeout/client behavior and could not request strict private-destination denial, DNS pinning or redirect refusal. Kujo now accepts bounded `timeout_ms`, `destination_policy`, `pin_dns` and `redirects` options, constructs the same policy client as buffered HTTP and publishes downloads through an atomic mode-0600 temporary file. Email resumed S3-compatible implementation only after the reusable file HTTP policy contract passed. |
| Source-bound TCP client connections | `tcp_connect_bound`; Kujo commit `d8882b2` | available generic primitive | validates a unicast source-IP literal, binds before connect and preserves capability/destination policy; Email's signed SMTP fixture now proves the selected tenant IP-pool address is the actual socket source |
| Fail-closed IP literal scope classification | `ip_classify`; Kujo commit `f0b7c6a` | available generic primitive | capability-free deterministic classification distinguishes public, private, loopback, documentation and other non-routable scopes; Email records a local bind proof separately and will require both for live direct delivery |
| Structured local TCP bind probing | `tcp_bind_probe`; Kujo commit `389b554` | available generic primitive | `network-server` gated ephemeral bind diagnostic returns a deterministic availability envelope for readiness checks instead of aborting on an expected unassigned-address failure |
| Bounded in-memory gzip and single-file ZIP extraction | `gzip_decompress`, `zip_single_file_read`; Kujo commit `ea4f173` | available generic primitive | capability-free byte-safe readers enforce caller output ceilings; ZIP rejects multiple, directory, symlink and traversal entries; Email uses them for bounded DMARC aggregate ingestion |
| Bounded namespace-aware XML parsing | `parse_xml_bounded`; Kujo commit `1e20cf9` | resolved generic standard-library gap | capability-free XML 1.0 parsing denies DTD and non-predefined entities, validates namespace bindings and duplicate expanded attributes, and caps input, depth, elements, attributes, decoded text and copied tree strings; Email resumed RFC 9990 only after VM/interpreter parity and fuzz-target contracts passed |
| Retained-handle bounded private spool with atomic no-overwrite publication | `io_private_spool_open/write/finish/abort`; Kujo commit `6f5b487` | available generic primitive | filesystem-write gated, creates restrictive files before content, rejects unsafe parent directories, hashes incrementally, reports explicit publication/durability facts and cleans unfinished handles on normal shutdown; Email streams SMTP DATA through it and quarantines stale crash artifacts through plan/apply recovery |
| Byte indexing parity in the VM | `/tmp/kujo-email-bytes-probe.kujo`; interpreter returned integer octets while the VM failed with `Invalid index operation`; Kujo commit `fbc06b5` | resolved generic runtime primitive gap | bounded positive/negative `Value::Bytes` indexing now has VM/interpreter parity, a Rust VM regression test and the same executable probe in both modes; Email resumed raw-octet framing only after those gates passed |
| Efficient raw-byte concatenation and subsequence search | the same executable probe plus Rust native-dispatch tests; Kujo commit `48f3c3a` | resolved generic standard-library gap | `concat(bytes, bytes)` and `index_of(bytes, bytes)` preserve arbitrary octets with bounded native operations and VM/interpreter parity; Email uses them for partial-read-safe SMTP framing without per-octet VM loops |
| Bounded file-range hashing and native 7-bit byte classification | minimal file-range and byte probes plus Rust crypto/dispatch/standard-library contract tests; Kujo commit `30f39c9` | resolved generic standard-library gap | `sha256_file` now streams, `sha256_file_range` hashes exact ranges with fixed memory and `bytes_is_ascii` validates chunks without per-octet VM dispatch; Email uses them for body-free streaming MIME metadata and fail-closed 7-bit enforcement |
| Bounded streaming transfer decoding and inspection metadata | strict identity/Base64/quoted-printable vectors, malformed/padding/line/output-bound failures, capability denial and exact VM/interpreter evidence; Kujo commit `dc251ac` | resolved generic standard-library gap | `decode_file_range_info` reads an exact file range through fixed 64 KiB input memory, caps output at 64 MiB and prefix at 4096 bytes, hashes decoded octets and returns ASCII/NUL/UTF-8/line facts without returning the decoded body; Email requests only a 32-byte ephemeral prefix and persists hashes/reason codes, never that prefix |
| Streaming canonical CRLF text-range hashing | minimal relaxed/simple body vectors, strict bare-CR/LF failures and Rust native tests; Kujo commit `aa73492` | resolved generic standard-library gap | `sha256_canonical_text_file_range` hashes exact file ranges with fixed 64 KiB input memory, a 1 MiB line ceiling, deterministic relaxed/simple CRLF rules and `filesystem-read` gating; Email uses it to verify a 26.22 MB DKIM body without loading it into Kujo memory |
| Streaming transformed file ranges into private spools | raw, CRLF, 76-column Base64 and SMTP dot-stuff vectors, symlink denial, dual-capability denial and Rust native tests; Kujo commit `d62dd01` | resolved generic standard-library gap | `io_private_spool_write_file_range` reads exact non-symlink regular-file ranges through fixed 64 KiB input memory and appends bounded transforms directly to retained private spools; Email uses it for deterministic multipart construction and exact retryable SMTP DATA artifacts without whole-message language strings |
| Content-addressed blob backends | `io_private_spool_*`, strict file HTTP controls, `src/blob_store.kujo`, `src/s3_store.kujo`, `tests/shared_blob_store.sh`, `tests/s3_store_integration.sh` | generic primitives composed in Email | Email atomically publishes bounded tenant-partitioned objects and validates exact opaque references through shared-filesystem and S3-compatible backends. The S3 path adds deterministic SigV4, strict HTTPS/SSRF policy, bounded pagination, remote orphan collection and cross-backend backup/restore without Email-specific Rust. |
| RSA public-key DER inspection | PEM/DER equivalence and 2048-bit normalization tests; Kujo commit `aa73492` | resolved generic cryptographic primitive gap | `rsa_public_key_info` accepts generic PEM or DER public keys, rejects non-RSA/malformed material, and returns normalized PEM, key strength and a SubjectPublicKeyInfo fingerprint; Email decodes DKIM DNS `p=` values and enforces the RFC 8301 verifier floor without protocol-specific Rust |

No generic gap has been hidden behind a large Rust Email implementation. Reusable DNS including A/AAAA and negative-response identity, IPv4/IPv6 CIDR membership, TLS, socket-derived TCP endpoint metadata/timeouts/source binding, strict base64/UTF-8 and registered-charset decoding, bounded compression, bounded private spooling, raw-byte framing, streaming raw/canonical/decoded file-range hashing and inspection, RSA DER inspection, bounded inbound HTTP handling, preflight-authorized upload routing, atomic no-replace file adoption and SSRF-safe callback controls were added to Kujo core before Email integration. Recursive SPF evaluation resumed only after commit `7733dbb` supplied the generic missing primitives; RFC 9989 DMARC enforcement resumed only after commit `293c65f` exposed deterministic NXDOMAIN versus NODATA identity; MIME transfer inspection resumed only after commit `dc251ac` supplied fixed-memory body-free decoding metadata; legacy header and parameter decoding resumed only after commit `9c59c84` supplied strict bounded charset conversion. Integrating the DMARC evaluator into concurrent Kujo workers exposed the generic 2 MiB async-worker stack limit with a minimal two-session fixture; Kujo core now uses a fixed bounded 8 MiB budget. The bounded HTTPS slice additionally reproduced VM fixed-dictionary TLS-option drift, imported-async invocation drift, host-CPU-derived scheduler growth and nearest-lexical-capture drift for repeated block-local names; commits `f5bbdf5`, `ccc114f` and `a94c63d` resolve those generic gaps with full Rust, parity, VM-fixture and generated-inventory gates. Bounded concurrent inbound/submission, HTTPS, supervised destination-aware outbound workers and supervised webhook dispatch, per-IP admission, receive-time SMTP DATA streaming, post-receive file-range MIME transfer inspection, inbound/outbound `8BITMIME`, per-connection certificate/key reload, peer-bound pre-accept SPF including complete macro expansion, bounded inbound DKIM verification, RFC 9989 DMARC enforcement, fail-closed ClamAV streaming and durable graceful drain/pause/resume are now Kujo-native. PostgreSQL typed values, verified TLS and the shared CAS are composed by canonical two-node HTTP acceptance. Email schema v5 supplies global filesystem-CAS reference accounting, grace-bounded orphan recovery, collection and verified content backup/restore. Email schema v6 closes dynamic reputation/warmup authority. Schema v7 closes shared service control, health and cross-node admission after Kujo commit `fe68318` resolved the parallel-worker PostgreSQL gap. Schema v8 closes authoritative feedback mutation. Current-signature ClamAV interoperability, bounded sustained load and local Linux systemd activation now have machine evidence. Production remains incomplete because live external-service certification, production-scale capacity and public deployment evidence require selected infrastructure and credentials, not because protocol work was replaced by an external MTA.

Schema v8 supersedes the feedback limitation above: normalized feedback,
suppression, unsubscribe and provider-evidence mutation are now PostgreSQL-
authoritative and required no new generic Kujo runtime primitive. The
S3-compatible object-store implementation now supersedes the production
object-storage code gap. Live external-service certification, provider-side
encryption/versioning policy, production-scale multi-node load and public
deployment evidence remain. The older final sentence above is also superseded
for current-signature ClamAV interoperability, bounded sustained load and local
Ubuntu systemd activation; each now has retained evidence.

The real-current-signature scanner limitation in the historical baseline is
also superseded at the local interoperability level. ClamAV 1.5.4, official
embedded-signature verification, a 48-hour freshness gate and clean/EICAR
VM/interpreter parity pass without a new generic Kujo runtime primitive. All
five Email units pass local Ubuntu activation/restart/reboot evidence; ClamAV
automatic refresh recovery and selected production-host soak remain external
evidence gates.
