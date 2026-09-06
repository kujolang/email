# DNS desired state and provider adapters

Kujo Email models the sending domain, mail host, DKIM selector, authentication
records, MTA-STS identifier and PTR expectation as one deterministic desired
state. `dns plan` is read-only. It canonicalizes provider observations and
returns a stable `dev.kujolang.email.dns-plan.v1` document whose actions are
`create`, `update`, `delete`, `unchanged`, `blocked`, or `manual`.

PTR is always `manual`: reverse DNS normally belongs to the IP/infrastructure
provider, not the authoritative DNS-zone provider. A missing DKIM public key,
an unmanaged conflicting record, or an incorrectly proxied mail-host address
is `blocked`. Unknown provider records are left alone. A stale record is only
eligible for automatic deletion when it carries Kujo Email's ownership marker,
is a TXT selector directly under this domain's `_domainkey` namespace, and the
operator requests `--include-deletes`; apply additionally requires
`--allow-delete`. The legacy marker alone cannot establish tenant ownership of
other stale records. Those records block apply with
`EMAIL_DNS_DELETE_OWNERSHIP_UNPROVEN` and require separate operator review.
PTR mutation is also rejected by the request builder.

## Provider-neutral workflow

```bash
./bin/kujo-email dns plan --domain example.com --provider manual
./bin/kujo-email dns plan --domain example.com --provider manual --current-file current-records.json
```

Manual apply emits a structured bundle and records `applied: false`; it never
claims that external state changed. Current-record files are bounded, reject
symlinks, and may contain a record array or an official Cloudflare list
response's `result` array.

## Cloudflare workflow

Create an API token restricted to DNS Read and DNS Write for the exact zone,
then place it in an owner-only mode-0600 JSON file. Prefer a token over a global
API key. The token is never accepted as a command argument or returned in a
plan, error, trace, or receipt.

```json
{"api_token":"secret","zone_id":"0123456789abcdef0123456789abcdef"}
```

```bash
./bin/kujo-email dns plan --domain example.com --provider cloudflare \
  --credential-file .email/cloudflare.json

KUJO_EMAIL_ENABLE_DNS_APPLY=1 ./bin/kujo-email dns apply \
  --domain example.com --provider cloudflare \
  --credential-file .email/cloudflare.json \
  --plan-hash em_dns_plan_... --apply
```

The adapter caps responses at 2 MiB, records at 512, pagination at ten pages,
uses HTTPS with certificate/hostname verification, pins resolved addresses,
denies private destinations, and refuses redirects. It marks created records
with `managed-by=kujo-email`. Each mutation is separately acknowledged by the
provider, so apply can partially complete if the remote service fails. The
receipt records ordered request hashes and completed count without claiming
distributed DNS propagation is atomic. Re-plan and verify after apply.
If a process or transport fails after mutation begins, the durable receipt is
left `APPLYING`, `PARTIAL`, or `AMBIGUOUS`; replay fails closed instead of
blindly duplicating a potentially accepted provider request.

Approval hashes bind the tenant, domain, provider, target zone, execution
profile, desired changes and MTA-STS policy. `target_zone_id` and
`execution_profile` are additive v1 plan fields. A Cloudflare preview made
without credentials must be planned again with `--credential-file` before
apply. Changing the target zone or fixture/live profile invalidates approval;
token rotation within the same zone does not change the target identity.
For offline fixture plans, supply both `KUJO_EMAIL_ALLOW_DNS_FIXTURE=1` and
`--fixture-apply` during planning and applying. A fixture receipt cannot be
replayed as live evidence. Receipts predating target binding fail closed with
`EMAIL_DNS_RECEIPT_CONTEXT_UNVERIFIED`; inspect provider state and re-plan
instead of replaying a legacy approval hash.

The implementation follows Cloudflare's official [list](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/list/), [create](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/create/), [edit](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/edit/), and [delete](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/delete/) contracts. Cloudflare documents batch database changes as transactional while DNS propagation is not atomic in its [batch API](https://developers.cloudflare.com/api/resources/dns/subresources/records/methods/batch/). Token creation and least-privilege scoping follow its [API token guide](https://developers.cloudflare.com/fundamentals/api/get-started/create-token/).

Live provider calls and propagation evidence remain release blockers. Offline
tests use an explicit double-gated fixture apply that builds exact provider
requests but performs no network access.
