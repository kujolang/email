# Operations guide

Use local mode only:

```bash
export KUJO_EMAIL_STATE_DIR=.email
export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
./bin/kujo-email init example.com
./bin/kujo-email dns plan --domain example.com
./bin/kujo-email dns verify --domain example.com --selector k1
./bin/kujo-email host check --domain example.com --port 465
./bin/kujo-email doctor --domain example.com --deep
```

`dns verify` performs bounded MX/SPF/DKIM/DMARC/MTA-STS/TLS-RPT lookups and only promotes the stored gates when the required records match the configured host. `host check` performs mandatory hostname/certificate verification and only promotes TLS readiness after a TLS 1.2+ handshake with a certificate fingerprint. Doctor remains DNS_PENDING/SECURITY_FAILED/AUTH_INCOMPLETE while any required observation is missing. `queue deliver-fixture` is denied unless `KUJO_EMAIL_ALLOW_FIXTURE_DELIVERY=1` and the destination is loopback; it exists only for deterministic interoperability evidence. No current transport sends Internet mail.

DKIM rotation is `key rotate` -> publish returned TXT plan -> `key verify` -> `key activate` -> grace window -> `key retire --audit-reason ...`. Never remove the old DNS selector before the grace key is explicitly retired. `--fixture-record` is rejected unless `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1`; never set that variable in production.

Back up the SQLite database with a SQLite-consistent snapshot, not a raw copy during writes. Body/blob storage, restore drills, migrations, retention and node draining remain incomplete.
