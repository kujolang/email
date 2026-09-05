# Dependencies and licenses

Production core currently depends only on the Kujo runtime and its built-in SQLite/crypto/JSON/filesystem primitives. Kujo is the canonical language implementation.

The bounded upload path adds no Email runtime dependency. It uses Kujo's existing HTTP, SHA-256, private-file and capability contracts; the reusable core implementation relies on already-vendored `cap-std`, `sha2`, `uuid` and `tiny_http` components under their existing repository license review.

The reusable Kujo XML primitive uses `quick-xml` 0.42 under its MIT license. Email consumes only the bounded `parse_xml_bounded` language contract; it does not link an Email-specific Rust parser.

The reusable Kujo charset primitive uses `encoding_rs` 0.8.35 under
`(Apache-2.0 OR MIT) AND BSD-3-Clause`. Email links no charset library itself;
it consumes only Kujo core's strict, bounded, no-replacement `decode_charset`
contract. Kujo special-cases ISO-8859-1 so MIME octets retain their registered
meaning rather than the browser-oriented Windows-1252 alias. Replacement path:
the Kujo standard-library contract is stable while the internal conforming
decoder remains replaceable.

PackWrite, Loop Engineering, Spec, Eval, Muzzle, RunLedger, Fence and Workcell are development/evidence tools and do not sit in mail delivery. Python 3's standard library supplies test-only SMTP and MIME interoperability oracles, and the OpenSSL CLI generates an ephemeral test certificate; neither is linked into or required by the Email runtime. The generated MCP contract targets the Kujo MCP ecosystem. Existing MTAs are not linked or embedded.

Native binary fuzzing uses Rust nightly, `cargo-fuzz`/`libfuzzer-sys` and LLVM
only as development tools. The harness prefers an explicitly configured `CXX`,
then a keg-only Homebrew LLVM on macOS when Apple's Command Line Tools lack the
libc++ headers required by libFuzzer. These tools are not linked into Email and
are unnecessary at runtime. Kujo's repository owns the versioned targets and
valid-path seeds; Muzzle retains the noisy compiler and sanitizer evidence.

The Python and TypeScript SDKs are MIT-licensed with the repository and have no
runtime package dependencies. Release packaging uses test/build-only Python
`build`/`setuptools` and the TypeScript compiler/npm. Artifacts are assembled in
temporary staging directories, normalized to a fixed source epoch, installed
into isolated consumers and compared byte-for-byte; no registry publication is
performed by the repository build command.

The shared message-body adapter uses only Kujo filesystem and cryptographic
primitives and adds no linked dependency. It requires operator-provided shared
filesystem semantics; NFS/product selection and licensing remain deployment
choices, not bundled dependencies.

The S3-compatible message-body adapter is also Kujo-native and adds no linked
Email dependency. It implements AWS Signature Version 4 with Kujo HMAC/SHA-256
and uses Kujo's streaming file HTTP primitives. The reusable runtime hardening
uses the already-present `reqwest` client and existing network-policy code; no
new Rust crate was added. Operators supply an S3-compatible service and remain
responsible for its license, service terms, encryption, versioning, retention
and durability. Replacement path: preserve the opaque `blob:sha256:` and
versioned blob-store contracts while substituting another bounded backend.

Verified PostgreSQL transport is exposed by Kujo core through
`postgres-openssl` 0.5.3, licensed under MIT OR Apache-2.0, on top of Kujo's
existing `postgres` and vendored OpenSSL runtime dependencies. Email links no
database TLS implementation itself; it supplies a bounded public CA bundle to
the reusable Kujo contract. The adapter is transport-only and does not make a
specific PostgreSQL hosting product a dependency. Replacement path: preserve
the `db_connect_postgres_tls` fail-closed contract while replacing its internal
TLS connector in Kujo core.

The Google Postmaster Tools adapter uses Google's official HTTPS API as an optional external evidence source. It stores an operator-provided OAuth access token only through a mode-0600 credential reference, bounds requests/responses/pagination, and keeps the API outside core SMTP availability. Microsoft SNDS/JMRP and Yahoo CFL introduce provider enrollment and service-terms obligations but no linked source dependency: SNDS stores only an owner-protected generated access URL and normalized evidence; JMRP/Yahoo consume authenticated email reports. The Cloudflare DNS adapter similarly calls only the official HTTPS API, uses an exact-zone API token from a mode-0600 file, and links no Cloudflare code. Provider failure cannot alter core SMTP availability; re-planning is the replacement/recovery path. Route53 DNS and provider-managed object storage remain future adapters. Live provider enrollment and current SNDS wire-format evidence remain required before production claims.

PostgreSQL disaster recovery invokes the PostgreSQL-distributed `pg_dump`,
`pg_restore` and `psql` executables as narrow replaceable operating-system
adapters under the PostgreSQL License. They receive a private libpq service-file
reference through a cleared child environment; credentials never enter argv.
Kujo verifies the external connection identity, and backup additionally binds
the dump to an exported snapshot from the authoritative connection. Operators
must use client tools compatible with the server/archive version and remain
responsible for installation, patching and production restore drills.
Replacement preserves the versioned manifest, plan/apply, encrypted-archive and
reconciliation contracts behind another PostgreSQL-aware adapter.

The provider-managed-object-storage sentence in the preceding historical
summary is superseded: S3-compatible storage is implemented without a provider
SDK. Live service certification remains required. Route53 DNS remains future
work.

ClamAV `clamd` is an optional external malware engine under GPL-2.0. Kujo Email
does not include, link, or copy ClamAV code; `src/malware.kujo` implements its
documented socket protocol as a replaceable process adapter. Official ClamAV
documentation states that `clamd` is a multithreaded scanner requiring a fresh
signature database, that TCP traffic is unauthenticated and must not be exposed
to the Internet, and that `INSTREAM` uses 4-byte network-order lengths plus a
zero-length terminator. Email therefore permits loopback TCP only, streams the
already-private raw spool instead of exposing a filesystem path, applies strict
local size/time/reply ceilings and quarantines on every unavailable or invalid
result. Operators remain responsible for installing, updating and supervising
ClamAV and honoring its license. Replacement path: implement the same versioned
malware result contract behind another bounded local adapter; SMTP, MIME and
storage contracts do not depend on ClamAV-specific types. Sources reviewed
2026-09-03: ClamAV `Scanning.md`, `ClamdProtocol.md`, and `COPYING.txt` in the
official Cisco-Talos repositories.

Observed evidence under `evidence/clamav-live/` uses a separately installed
ClamAV 1.5.4 process and official CVD files outside the repository. ClamAV
verified each database's embedded signature before a bounded loopback daemon
produced clean/EICAR results. No ClamAV executable, library, signature database
or test payload is distributed by Kujo Email.
