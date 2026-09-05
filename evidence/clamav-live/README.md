# Current-signature ClamAV interoperability evidence

The live certification runs the Kujo-native `zINSTREAM` adapter against an
independently installed ClamAV 1.5.4 daemon. The daemon uses official CVD
databases whose embedded signatures are verified by ClamAV before startup and
whose daily database is at most 48 hours old. Its loopback-only configuration
bounds stream, file, aggregate scan, recursion, file-count, time, queue and
worker resources. Kujo VM and interpreter executions must return identical,
body-free and path-free results for a clean message and the standard EICAR
anti-malware test file.

`certification.json` is the content-free machine receipt from the observed run.
It records database SHA-256 identities and freshness, not database contents,
temporary paths or the test message. The downloaded databases and daemon logs
remain outside the repository.

This closes local current-signature engine interoperability. It does not prove
Linux service supervision, automatic signature-refresh recovery, or a public
production deployment; those retain separate readiness gates.
