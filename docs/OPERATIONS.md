# Operations guide

Use local mode only:

```bash
export KUJO_EMAIL_STATE_DIR=.email
export KUJO_EMAIL_NOW=2026-08-31T00:00:00Z
./bin/kujo-email init example.com
./bin/kujo-email dns plan --domain example.com
./bin/kujo-email doctor --domain example.com --deep
```

Doctor remains DNS_PENDING/SECURITY_FAILED/AUTH_INCOMPLETE until explicit verified observations exist. The current CLI has no command that promotes those gates and no transport that sends Internet mail.

Back up the SQLite database with a SQLite-consistent snapshot, not a raw copy during writes. Body/blob storage, restore drills, migrations, retention and node draining remain incomplete.

