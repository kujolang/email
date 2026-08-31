# Agent contracts

All CLI output is a `dev.kujolang.email.cli.v1` envelope. Success is determined by `ok`, never prose. Readiness uses explicit state and reason code. Trace excludes message bodies.

Scopes are independent: `email:send:transactional`, `email:send:marketing`, `email:message:read-own`, `email:domain:read`, `email:reputation:read`, `email:queue:read`, `email:suppression:check`, `email:suppression:remove`, `email:dns:read`, `email:dns:write`, `email:key:rotate`, `email:doctor:read`, `email:tenant:admin`.

DNS mutation, key rotation, suppression removal and tenant administration are blocked by default. Current MCP is a versioned manifest, not a running server; authorization middleware remains incomplete.

