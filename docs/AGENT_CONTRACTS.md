# Agent contracts

All CLI output is a `dev.kujolang.email.cli.v1` envelope. HTTP output is a `dev.kujolang.email.api.v1` envelope with a request ID. Success is determined by `ok`, never prose. Readiness uses explicit state and reason code. Trace excludes message bodies.

Scopes are independent: `email:send:transactional`, `email:send:marketing`, `email:message:read-own`, `email:domain:read`, `email:reputation:read`, `email:ip-pool:read`, `email:ip-pool:write`, `email:queue:read`, `email:suppression:check`, `email:suppression:remove`, `email:dns:read`, `email:dns:write`, `email:key:rotate`, `email:doctor:read`, `email:tenant:admin`.

DNS mutation, key rotation, suppression removal and tenant administration are blocked by default. HTTP bearer credentials enforce the same canonical scopes and tenant boundary for submission, trace and suppression checks; lifecycle commands use plan/apply and audited revocation. Current MCP is a versioned manifest, not a running server. Public HTTPS, broader endpoint coverage and full cross-tenant adversarial tests remain incomplete.
