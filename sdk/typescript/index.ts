export type MessageKind = "transactional" | "critical_transactional" | "notification" | "subscription" | "marketing";
export type Transport = (url: string, init: RequestInit) => Promise<{status: number; text(): Promise<string>}>;

export interface MessageInput {
  from: string;
  to: string;
  kind: MessageKind;
  subject: string;
  text?: string;
  consentRef?: string;
}

export class KujoEmailError extends Error {
  constructor(public readonly code: string, public readonly status = 0, public readonly response?: unknown) {
    super(code);
  }
}

export class KujoEmailClient {
  private readonly baseUrl: string;
  constructor(baseUrl: string, private readonly credential: string, private readonly transport: Transport = fetch) {
    this.baseUrl = baseUrl.replace(/\/$/, "");
    if (!(this.baseUrl.startsWith("https://") || this.baseUrl.startsWith("http://127.0.0.1:") || this.baseUrl.startsWith("http://localhost:")) || !credential) {
      throw new KujoEmailError("EMAIL_SDK_CLIENT_INVALID");
    }
  }

  private async call(path: string, init: RequestInit): Promise<Record<string, unknown>> {
    const response = await this.transport(this.baseUrl + path, init);
    const text = await response.text();
    if (new TextEncoder().encode(text).length > 8 * 1024 * 1024) throw new KujoEmailError("EMAIL_SDK_RESPONSE_TOO_LARGE", response.status);
    let payload: any;
    try { payload = JSON.parse(text); } catch { throw new KujoEmailError("EMAIL_SDK_RESPONSE_INVALID", response.status); }
    if (payload?.schema !== "dev.kujolang.email.api.v1") throw new KujoEmailError("EMAIL_SDK_RESPONSE_SCHEMA_INVALID", response.status, payload);
    if (response.status < 200 || response.status >= 300 || !payload.ok) {
      throw new KujoEmailError(payload?.data?.result?.code ?? "EMAIL_SDK_REQUEST_FAILED", response.status, payload);
    }
    return payload;
  }

  async send(message: MessageInput, idempotencyKey: string): Promise<Record<string, unknown>> {
    if (!idempotencyKey || idempotencyKey.length > 200 || /[\r\n]/.test(idempotencyKey)) throw new KujoEmailError("EMAIL_SDK_IDEMPOTENCY_KEY_INVALID");
    if (!message.from.includes("@") || !message.to.includes("@") || !message.subject || /[\r\n]/.test(message.subject)) throw new KujoEmailError("EMAIL_SDK_MESSAGE_INVALID");
    if ((message.kind === "marketing" || message.kind === "subscription") && !message.consentRef) throw new KujoEmailError("EMAIL_POLICY_CONSENT_REQUIRED");
    const body: Record<string, unknown> = {kind: message.kind, from: message.from.trim().toLowerCase(), to: [message.to.trim().toLowerCase()], subject: message.subject, text: message.text ?? ""};
    if (message.consentRef) body.consent_ref = message.consentRef;
    return this.call("/v1/messages", {method: "POST", headers: {Authorization: `Bearer ${this.credential}`, "Content-Type": "application/json", "Idempotency-Key": idempotencyKey}, body: JSON.stringify(body)});
  }

  async trace(messageId: string): Promise<Record<string, unknown>> {
    if (!messageId.startsWith("em_msg_")) throw new KujoEmailError("EMAIL_SDK_MESSAGE_ID_INVALID");
    return this.call(`/v1/messages/${messageId}/trace`, {method: "GET", headers: {Authorization: `Bearer ${this.credential}`}});
  }
}
