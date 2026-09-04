export type MessageKind = "transactional" | "critical_transactional" | "notification" | "subscription" | "marketing";
export const VERSION = "0.1.0";
export type Transport = (url: string, init: RequestInit) => Promise<{status: number; text(): Promise<string>}>;

export type InlineAttachment = {
  filename: string;
  contentType: string;
  contentBase64: string;
  disposition?: "attachment" | "inline";
  contentId?: string;
  uploadId?: never;
};

export type UploadedAttachment = {
  uploadId: string;
  disposition?: "attachment" | "inline";
  contentId?: string;
  filename?: never;
  contentType?: never;
  contentBase64?: never;
};

export interface MessageInput {
  from: string;
  to: string | string[];
  cc?: string[];
  bcc?: string[];
  replyTo?: string;
  kind: MessageKind;
  subject: string;
  text?: string;
  html?: string;
  headers?: Array<{name: string; value: string}>;
  attachments?: Array<InlineAttachment | UploadedAttachment>;
  tags?: Record<string, string>;
  metadata?: Record<string, string>;
  consentRef?: string;
  scheduledEpoch?: number;
  route?: string;
  ipPool?: string;
}

export class KujoEmailError extends Error {
  constructor(public readonly code: string, public readonly status = 0, public readonly response?: unknown) {
    super(code);
  }
}

const canonicalAddress = (value: string): string => {
  const cleaned = value.trim();
  const at = cleaned.lastIndexOf("@");
  return at > 0 && at < cleaned.length - 1 ? cleaned.slice(0, at) + "@" + cleaned.slice(at + 1).toLowerCase() : cleaned;
};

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
    const recipients = Array.isArray(message.to) ? message.to : [message.to];
    if (!message.from.includes("@") || recipients.length === 0 || recipients.some(address => !address.includes("@")) || !message.subject || /[\r\n]/.test(message.subject)) throw new KujoEmailError("EMAIL_SDK_MESSAGE_INVALID");
    if ((message.kind === "marketing" || message.kind === "subscription") && !message.consentRef) throw new KujoEmailError("EMAIL_POLICY_CONSENT_REQUIRED");
    if (!message.text && !message.html) throw new KujoEmailError("EMAIL_SDK_MESSAGE_INVALID");
    const body: Record<string, unknown> = {kind: message.kind, from: canonicalAddress(message.from), to: recipients.map(canonicalAddress), subject: message.subject};
    if (message.text) body.text = message.text;
    if (message.html) body.html = message.html;
    if (message.cc?.length) body.cc = message.cc.map(canonicalAddress);
    if (message.bcc?.length) body.bcc = message.bcc.map(canonicalAddress);
    if (message.replyTo) body.reply_to = canonicalAddress(message.replyTo);
    if (message.headers?.length) body.headers = message.headers;
    if (message.attachments?.length) body.attachments = message.attachments.map(attachment => (
      "uploadId" in attachment
        ? {upload_id: attachment.uploadId, ...(attachment.disposition ? {disposition: attachment.disposition} : {}), ...(attachment.contentId ? {content_id: attachment.contentId} : {})}
        : {filename: attachment.filename, content_type: attachment.contentType, content_base64: attachment.contentBase64, ...(attachment.disposition ? {disposition: attachment.disposition} : {}), ...(attachment.contentId ? {content_id: attachment.contentId} : {})}
    ));
    if (message.tags) body.tags = message.tags;
    if (message.metadata) body.metadata = message.metadata;
    if (message.consentRef) body.consent_ref = message.consentRef;
    if (message.scheduledEpoch) body.scheduled_epoch = message.scheduledEpoch;
    if (message.route) body.route = message.route;
    if (message.ipPool) body.ip_pool = message.ipPool;
    return this.call("/v1/messages", {method: "POST", headers: {Authorization: `Bearer ${this.credential}`, "Content-Type": "application/json", "Idempotency-Key": idempotencyKey}, body: JSON.stringify(body)});
  }

  async uploadBlob(blob: Blob, filename: string, contentType: string, idempotencyKey: string): Promise<Record<string, unknown>> {
    if (blob == null || typeof blob.size !== "number" || typeof blob.stream !== "function" || !Number.isSafeInteger(blob.size) || blob.size < 1 || blob.size > 20 * 1024 * 1024) throw new KujoEmailError("EMAIL_SDK_BLOB_SIZE_INVALID");
    if (!filename || filename.length > 255 || /[\\/\r\n]/.test(filename)) throw new KujoEmailError("EMAIL_SDK_BLOB_FILENAME_INVALID");
    if (!contentType || !contentType.includes("/") || /[\r\n]/.test(contentType)) throw new KujoEmailError("EMAIL_SDK_BLOB_CONTENT_TYPE_INVALID");
    if (!idempotencyKey || idempotencyKey.length > 200 || /[\r\n]/.test(idempotencyKey)) throw new KujoEmailError("EMAIL_SDK_IDEMPOTENCY_KEY_INVALID");
    return this.call("/v1/blobs", {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${this.credential}`,
        "Content-Type": contentType,
        "X-Kujo-Filename": filename,
        "Idempotency-Key": idempotencyKey,
      },
      body: blob,
    });
  }

  async trace(messageId: string): Promise<Record<string, unknown>> {
    if (!messageId.startsWith("em_msg_")) throw new KujoEmailError("EMAIL_SDK_MESSAGE_ID_INVALID");
    return this.call(`/v1/messages/${messageId}/trace`, {method: "GET", headers: {Authorization: `Bearer ${this.credential}`}});
  }
}
