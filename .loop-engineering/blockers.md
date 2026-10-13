# External Blockers

# Current deduplicated state; historical attempts remain in Git.
# No external execution is authorized by this file.
blockers:
  - id: external-s3
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Certify the selected external S3-compatible service and bucket."
  - id: production-postgresql
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Run a selected-service PostgreSQL backup/restore drill."
  - id: public-host-tls
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Deploy an authorized public host with stable IP and production TLS."
  - id: public-dns-ptr
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Apply authorized public DNS and provider-controlled PTR records."
  - id: external-open-relay
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Obtain a signed independent probe of the actual public listener."
  - id: live-authentication-transport
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Prove live SPF, DKIM, DMARC, MTA-STS and TLS-RPT after public authority is available."
  - id: external-delivery
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Exercise authorized direct-to-MX and configured relay delivery."
  - id: public-inbound-endpoints
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Verify public SMTP, unsubscribe and signed webhook endpoints."
  - id: provider-enrollment
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Enroll and ingest real Google, Yahoo and Microsoft feedback."
  - id: production-capacity
    command: "external certification (not executed)"
    evidence: "docs/PRODUCTION_READINESS.md; agent/PRODUCTION_CERTIFICATION_HANDOFF.md"
    status: open
    next_action: "Define and meet production-host capacity, soak and failure thresholds."
  - id: checklist-external-blocked-line-44
    command: "checklist classification"
    evidence: "agent/TODO.md:44"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-46
    command: "checklist classification"
    evidence: "agent/TODO.md:46"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-49
    command: "checklist classification"
    evidence: "agent/TODO.md:49"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-51
    command: "checklist classification"
    evidence: "agent/TODO.md:51"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-44
    command: "checklist classification"
    evidence: "agent/TODO.md:44"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-46
    command: "checklist classification"
    evidence: "agent/TODO.md:46"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-48
    command: "checklist classification"
    evidence: "agent/TODO.md:48"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-49
    command: "checklist classification"
    evidence: "agent/TODO.md:49"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-51
    command: "checklist classification"
    evidence: "agent/TODO.md:51"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-44
    command: "checklist classification"
    evidence: "agent/TODO.md:44"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-46
    command: "checklist classification"
    evidence: "agent/TODO.md:46"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-48
    command: "checklist classification"
    evidence: "agent/TODO.md:48"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-49
    command: "checklist classification"
    evidence: "agent/TODO.md:49"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-51
    command: "checklist classification"
    evidence: "agent/TODO.md:51"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-45
    command: "checklist classification"
    evidence: "agent/TODO.md:45"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-47
    command: "checklist classification"
    evidence: "agent/TODO.md:47"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-49
    command: "checklist classification"
    evidence: "agent/TODO.md:49"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-50
    command: "checklist classification"
    evidence: "agent/TODO.md:50"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-52
    command: "checklist classification"
    evidence: "agent/TODO.md:52"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-45
    command: "checklist classification"
    evidence: "agent/TODO.md:45"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-47
    command: "checklist classification"
    evidence: "agent/TODO.md:47"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-49
    command: "checklist classification"
    evidence: "agent/TODO.md:49"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-50
    command: "checklist classification"
    evidence: "agent/TODO.md:50"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
  - id: checklist-external-blocked-line-52
    command: "checklist classification"
    evidence: "agent/TODO.md:52"
    status: external-blocked
    next_action: "Resolve the external dependency, then rerun checklist mode."
