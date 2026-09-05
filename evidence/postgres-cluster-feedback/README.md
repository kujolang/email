# PostgreSQL cluster feedback authority evidence

The focused fixture provisions two independent nodes against PostgreSQL schema v8 and a shared-filesystem CAS. It proves that concurrent DSN replay creates one canonical bounce, one hard-bounce signal and one suppression; another node rejects the recipient before queue insertion. ARF complaints and one-click unsubscribe follow the same atomic suppression and reputation path.

DMARC aggregate reports, RFC 9991 failure reports, TLS-RPT, and Google Postmaster observations bind to domains in the immutable control snapshot. Raw bounded artifacts are content-addressed in the shared-CAS store while PostgreSQL retains only exact digest, size, opaque reference and normalized facts. Each artifact receives an active PostgreSQL lifecycle reference. The lifecycle fixture proves that feedback evidence is present in content backup and restore, remains protected before expiry, and is released and collected only after its deterministic retention boundary. Normal status and trace surfaces exclude message bodies, raw reports, paths and credentials.

The fixture also proves cross-node reads, local SQLite poisoning resistance, complaint-address hashing, deterministic replay, cross-tenant denial, provider evidence sharing, and stable JSON Schema validation. The associated Muzzle run, Eval suite and RunLedger receipt preserve full execution evidence without placing raw mail or provider payloads in the evidence index.

Muzzle run `postgres-cluster-feedback-1788633382621-b8b482e9b2184fd9a68ac26d04ba3285` completed successfully in 194,744 ms. Its checked-in body-free receipt is `muzzle-result.json`; full output remains under Muzzle's ignored local log/report directories.

Focused Eval completed 7/7 gates in 240,130 ms. The generated report, summary, history, failures file and artifact manifest are retained under `eval_results/postgres-cluster-feedback/`.
