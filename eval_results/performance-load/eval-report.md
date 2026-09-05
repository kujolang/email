# Eval Report: kujo-email-v1-foundation

## Summary

| Metric | Value |
|--------|-------|
| Suite | kujo-email-v1-foundation |
| Version | 0.0.0 |
| Total Tests | 128 |
| Passed | 1 |
| Failed | 0 |
| Skipped | 127 |
| Duration | 86604ms |
| Parallel Requested | false |
| Parallel Used | false |
| Parallel Mode | serial |
| Parallel Workers | 1 |
| Cache Candidates | 1 |
| Cache Unique Files | 0 |
| Cache Hits | 0 |
| Cache Misses | 1 |
| Cache Bytes Reused | 0 |
| Pass Rate | 0% |

### Result: ✅ ALL PASSED

## Test Results

| # | Status | Test | Check | Message |
|---|--------|------|-------|---------|
| 1 | ✅ | Kujo core checks | command_succeeds | Skipped |
| 2 | ✅ | Kujo unit tests | command_succeeds | Skipped |
| 3 | ✅ | OpenAPI contract exists | file_exists | Skipped |
| 4 | ✅ | CLI schema exists | file_exists | Skipped |
| 5 | ✅ | API envelope schema exists | file_exists | Skipped |
| 6 | ✅ | Artifact collection schema exists | file_exists | Skipped |
| 7 | ✅ | Blob upload schema exists | file_exists | Skipped |
| 8 | ✅ | Message submit schema exists | file_exists | Skipped |
| 9 | ✅ | SMTP session schema exists | file_exists | Skipped |
| 10 | ✅ | Internet Message Format schema exists | file_exists | Skipped |
| 11 | ✅ | MIME message schema exists | file_exists | Skipped |
| 12 | ✅ | MIME inspection schema exists | file_exists | Skipped |
| 13 | ✅ | SDK package receipt schema exists | file_exists | Skipped |
| 14 | ✅ | MCP tool result schema exists | file_exists | Skipped |
| 15 | ✅ | Bounce schema exists | file_exists | Skipped |
| 16 | ✅ | Complaint schema exists | file_exists | Skipped |
| 17 | ✅ | TLS report schema exists | file_exists | Skipped |
| 18 | ✅ | MTA-STS schema exists | file_exists | Skipped |
| 19 | ✅ | Audit record schema exists | file_exists | Skipped |
| 20 | ✅ | Webhook schemas exist | command_succeeds | Skipped |
| 21 | ✅ | Webhook service schemas exist | command_succeeds | Skipped |
| 22 | ✅ | Delivery route schema exists | file_exists | Skipped |
| 23 | ✅ | Relay schema exists | file_exists | Skipped |
| 24 | ✅ | Open-relay challenge and receipt schemas exist | command_succeeds | Skipped |
| 25 | ✅ | SMTP service schema exists | file_exists | Skipped |
| 26 | ✅ | SMTP spool recovery schema exists | file_exists | Skipped |
| 27 | ✅ | Delivery execution schema exists | file_exists | Skipped |
| 28 | ✅ | SPF analysis schema exists | file_exists | Skipped |
| 29 | ✅ | SPF evaluation schema exists | file_exists | Skipped |
| 30 | ✅ | DMARC analysis schema exists | file_exists | Skipped |
| 31 | ✅ | DMARC aggregate schema exists | file_exists | Skipped |
| 32 | ✅ | DMARC failure schema exists | file_exists | Skipped |
| 33 | ✅ | Compressed report schema exists | file_exists | Skipped |
| 34 | ✅ | Feedback ingest schema exists | file_exists | Skipped |
| 35 | ✅ | Unsubscribe schema exists | file_exists | Skipped |
| 36 | ✅ | Managed signing-key schema exists | file_exists | Skipped |
| 37 | ✅ | Inbound message schema exists | file_exists | Skipped |
| 38 | ✅ | Inbound authentication schema exists | file_exists | Skipped |
| 39 | ✅ | DKIM evaluation schema exists | file_exists | Skipped |
| 40 | ✅ | DMARC evaluation schema exists | file_exists | Skipped |
| 41 | ✅ | Reputation schema exists | file_exists | Skipped |
| 42 | ✅ | Reputation signal schema exists | file_exists | Skipped |
| 43 | ✅ | Provider integration schemas exist | command_succeeds | Skipped |
| 44 | ✅ | Warmup schema exists | file_exists | Skipped |
| 45 | ✅ | IP pool schema exists | file_exists | Skipped |
| 46 | ✅ | IP pool verification schema exists | file_exists | Skipped |
| 47 | ✅ | Canonical Doctor profile schema exists | file_exists | Skipped |
| 48 | ✅ | Threat model exists | file_contains | Skipped |
| 49 | ✅ | Gap report exists | file_exists | Skipped |
| 50 | ✅ | Traceability exists | file_exists | Skipped |
| 51 | ✅ | No competing doctor command | output_does_not_contain | Skipped |
| 52 | ✅ | Core integration | command_succeeds | Skipped |
| 53 | ✅ | DKIM signing and independent verification | command_succeeds | Skipped |
| 54 | ✅ | Authenticated API integration | command_succeeds | Skipped |
| 55 | ✅ | Bounded HTTP blob upload interruption recovery | command_succeeds | Skipped |
| 56 | ✅ | Canonical complete message and idempotency contract | command_succeeds | Skipped |
| 57 | ✅ | Bounded outbound MIME and SMTP artifact streaming | command_succeeds | Skipped |
| 58 | ✅ | Authenticated feedback API integration | command_succeeds | Skipped |
| 59 | ✅ | Authenticated inbound DSN ARF and DMARC failure MIME ingestion | command_succeeds | Skipped |
| 60 | ✅ | Feedback origin schema exists | file_exists | Skipped |
| 61 | ✅ | Open relay negative matrix | command_succeeds | Skipped |
| 62 | ✅ | Signed external open-relay readiness | command_succeeds | Skipped |
| 63 | ✅ | Bounded concurrent SMTP services | command_succeeds | Skipped |
| 64 | ✅ | Bounded MIME parser and RFC 2231 parameters | command_succeeds | Skipped |
| 65 | ✅ | RFC 5322 and RFC 2047 IMF correctness | command_succeeds | Skipped |
| 66 | ✅ | Strict registered-charset capability gap closed | command_succeeds | Skipped |
| 67 | ✅ | Bounded streaming legacy-charset MIME text conversion | command_succeeds | Skipped |
| 68 | ✅ | MIME interoperability oracle | command_succeeds | Skipped |
| 69 | ✅ | DSN and ARF normalization | command_succeeds | Skipped |
| 70 | ✅ | TLS-RPT normalization and persistence | command_succeeds | Skipped |
| 71 | ✅ | Kujo, Python and TypeScript SDK contracts | command_succeeds | Skipped |
| 72 | ✅ | Reproducible installable Python and TypeScript SDK packages | command_succeeds | Skipped |
| 73 | ✅ | Runnable scoped MCP control plane | command_succeeds | Skipped |
| 74 | ✅ | Deterministic cross-runtime protocol fuzz campaign | command_succeeds | Skipped |
| 75 | ✅ | Cross-tenant API authorization campaign | command_succeeds | Skipped |
| 76 | ✅ | Runnable offline product examples | command_succeeds | Skipped |
| 77 | ✅ | MTA-STS policy service | command_succeeds | Skipped |
| 78 | ✅ | SPF and DMARC policy analysis | command_succeeds | Skipped |
| 79 | ✅ | Recursive live-capable SPF evaluation | command_succeeds | Skipped |
| 80 | ✅ | DMARC aggregate normalization and persistence | command_succeeds | Skipped |
| 81 | ✅ | RFC 9991 failure-report normalization and persistence | command_succeeds | Skipped |
| 82 | ✅ | Bounded compressed DMARC extraction | command_succeeds | Skipped |
| 83 | ✅ | One-click unsubscribe contract | command_succeeds | Skipped |
| 84 | ✅ | Managed unsubscribe signing-key lifecycle | command_succeeds | Skipped |
| 85 | ✅ | Inbound SMTP interoperability | command_succeeds | Skipped |
| 86 | ✅ | Explicit fail-closed SMTPUTF8 boundary | command_succeeds | Skipped |
| 87 | ✅ | Peer-bound pre-accept SPF enforcement | command_succeeds | Skipped |
| 88 | ✅ | Inbound DKIM verification and persistence | command_succeeds | Skipped |
| 89 | ✅ | RFC 9989 inbound DMARC enforcement | command_succeeds | Skipped |
| 90 | ✅ | Fail-closed SMTP certificate reload | command_succeeds | Skipped |
| 91 | ✅ | Plan/apply SMTP service drain and resume | command_succeeds | Skipped |
| 92 | ✅ | Authenticated SMTP submission interoperability | command_succeeds | Skipped |
| 93 | ✅ | RFC 8314 implicit-TLS SMTP submission | command_succeeds | Skipped |
| 94 | ✅ | Reputation Guard, warmup and IP pools | command_succeeds | Skipped |
| 95 | ✅ | Destination-aware observed reputation signals | command_succeeds | Skipped |
| 96 | ✅ | Google Postmaster and Microsoft SNDS Reputation Guard inputs | command_succeeds | Skipped |
| 97 | ✅ | Yahoo CFL and Microsoft JMRP authenticated reporter origins | command_succeeds | Skipped |
| 98 | ✅ | Signed bounded webhook routing | command_succeeds | Skipped |
| 99 | ✅ | Managed webhook signing-key lifecycle | command_succeeds | Skipped |
| 100 | ✅ | Deterministic direct and relay routing | command_succeeds | Skipped |
| 101 | ✅ | Tenant-bound relay configuration | command_succeeds | Skipped |
| 102 | ✅ | Durable direct and relay execution plus process-kill recovery | command_succeeds | Skipped |
| 103 | ✅ | Bounded streaming SMTP DATA | command_succeeds | Skipped |
| 104 | ✅ | Streaming MIME file ranges | command_succeeds | Skipped |
| 105 | ✅ | Bounded MIME transfer decoding and inspection | command_succeeds | Skipped |
| 106 | ✅ | Fail-closed ClamAV malware scanning | command_succeeds | Skipped |
| 107 | ✅ | Hardened external service supervision | command_succeeds | Skipped |
| 108 | ✅ | Plan/apply SMTP spool crash recovery | command_succeeds | Skipped |
| 109 | ✅ | Retained message artifact lifecycle and crash reconciliation | command_succeeds | Skipped |
| 110 | ✅ | Inbound and provider evidence retention | command_succeeds | Skipped |
| 111 | ✅ | HTTPS service schema exists | file_exists | Skipped |
| 112 | ✅ | HTTPS service control schema exists | file_exists | Skipped |
| 113 | ✅ | Bounded concurrent public HTTPS API | command_succeeds | Skipped |
| 114 | ✅ | HTTPS parser, TLS, admission, drain and crash security | command_succeeds | Skipped |
| 115 | ✅ | Canonical read-only Kujo Doctor Email profile | command_succeeds | Skipped |
| 116 | ✅ | Destination-scoped scheduler guard | command_succeeds | Skipped |
| 117 | ✅ | Supervised outbound scheduler service | command_succeeds | Skipped |
| 118 | ✅ | Supervised concurrent webhook dispatcher | command_succeeds | Skipped |
| 119 | ✅ | Migration status schema exists | file_exists | Skipped |
| 120 | ✅ | Ordered restartable migration runner | command_succeeds | Skipped |
| 121 | ✅ | DNS plan and apply schemas exist | command_succeeds | Skipped |
| 122 | ✅ | Deterministic provider-neutral and Cloudflare DNS plan/apply | command_succeeds | Skipped |
| 123 | ✅ | Atomic credential tenant domain and destination send limits | command_succeeds | Skipped |
| 124 | ✅ | Send-limit plan receipt and decision schemas exist | command_succeeds | Skipped |
| 125 | ✅ | Native binary attachment decompression fuzz targets | command_succeeds | Skipped |
| 126 | ✅ | Real inbound SMTP process-kill recovery campaign | command_succeeds | Skipped |
| 127 | ✅ | Post-DATA direct and relay ambiguity process-kill campaign | command_succeeds | Skipped |
| 128 | ✅ | Bounded single-node SMTP API queue DKIM DNS and storage performance | command_succeeds | Command succeeded (exit 0) |

## Failed Test Details

No failures! 🎉

---
*Report generated by Eval*
