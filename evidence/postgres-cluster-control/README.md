# Canonical PostgreSQL control authority evidence

The bounded gate `tests/postgres_cluster_control.sh` creates a real isolated
PostgreSQL database and a complete local Email configuration. It publishes the
canonical versioned snapshot through an exact plan/apply hash and validates the
stored document against `schemas/cluster-control-snapshot.schema.json` and its
SHA-256 identity.

The gate proves:

- immutable monotonic versions and conflict denial;
- secret-free publish/status receipts and no private DKIM material in the
  shared document;
- exact local projection verification before production cluster work;
- PostgreSQL-backed bcrypt credential, sender-domain and active-DKIM identity
  authorization;
- cryptographic matching of the node-local DKIM private key to the canonical
  public identity, including wrong-key denial;
- fail-closed local drift and production authority that cannot be disabled;
- canonical credential revocation in the next active snapshot; and
- safe status projection of the active control backend.

The actual service gates `tests/postgres_cluster_http.sh`,
`tests/postgres_cluster_smtp_submission.sh` and
`tests/postgres_cluster_scheduler.sh` all publish and enable this same authority.
They therefore exercise it through HTTP Bearer authentication, SMTP AUTH and
outbound DKIM/relay delivery rather than only through a unit boundary. The
scheduler gate also changes an owner-only relay credential after publication
and proves service startup fails with `EMAIL_CLUSTER_LOCAL_CONTROL_DRIFT` before
network work.

Run the focused gate with:

```bash
make cluster-control KUJO=../kujo/target/debug/kujo
```

The consolidated Muzzle run
`postgres-cluster-control-1788614054018-e7322fb712b845a7812137e01600366e`
passed in 250,776 ms with full raw output retained outside active agent context.

This evidence closes canonical static control authority. It does not claim
shared dynamic reputation/warmup/service-control state, global CAS retention or
sustained production HA.
