# Dependencies and licenses

Production core currently depends only on the Kujo runtime and its built-in SQLite/crypto/JSON/filesystem primitives. Kujo is the canonical language implementation.

PackWrite, Loop Engineering, Spec, Eval, Muzzle, RunLedger, Fence and Workcell are development/evidence tools and do not sit in mail delivery. Python 3's standard library supplies a single-session test-only SMTP interoperability oracle, and the OpenSSL CLI generates an ephemeral test certificate; neither is linked into or required by the Email runtime. The generated MCP contract targets the Kujo MCP ecosystem. Existing MTAs are not linked or embedded.

Future external adapters may include Cloudflare/Route53 DNS, relay transports, Google Postmaster, Yahoo CFL, Microsoft SNDS/JMRP, object storage and an optional mature malware scanner. Each requires separate credentials, license/terms review, least-privilege isolation, failure policy and replacement path before inclusion.
