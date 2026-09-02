# Dependencies and licenses

Production core currently depends only on the Kujo runtime and its built-in SQLite/crypto/JSON/filesystem primitives. Kujo is the canonical language implementation.

The bounded upload path adds no Email runtime dependency. It uses Kujo's existing HTTP, SHA-256, private-file and capability contracts; the reusable core implementation relies on already-vendored `cap-std`, `sha2`, `uuid` and `tiny_http` components under their existing repository license review.

The reusable Kujo XML primitive uses `quick-xml` 0.42 under its MIT license. Email consumes only the bounded `parse_xml_bounded` language contract; it does not link an Email-specific Rust parser.

PackWrite, Loop Engineering, Spec, Eval, Muzzle, RunLedger, Fence and Workcell are development/evidence tools and do not sit in mail delivery. Python 3's standard library supplies test-only SMTP and MIME interoperability oracles, and the OpenSSL CLI generates an ephemeral test certificate; neither is linked into or required by the Email runtime. The generated MCP contract targets the Kujo MCP ecosystem. Existing MTAs are not linked or embedded.

The Google Postmaster Tools adapter uses Google's official HTTPS API as an optional external evidence source. It stores an operator-provided OAuth access token only through a mode-0600 credential reference, bounds requests/responses/pagination, and keeps the API outside core SMTP availability. It introduces service-terms and credential-management obligations but no linked source dependency. Future external adapters may include Cloudflare/Route53 DNS, Yahoo CFL, Microsoft SNDS/JMRP, object storage and an optional mature malware scanner. Each requires separate credentials, license/terms review, least-privilege isolation, failure policy and replacement path before inclusion.
