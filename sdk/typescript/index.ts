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

// Bound the default transport during intake, including chunked responses.
const boundedFetch: Transport = async (url, init) => {
  const controller = new AbortController();
  const deadline = setTimeout(() => controller.abort(), 30000);
  try {
    const response = await fetch(url, {...init, redirect: "manual", signal: controller.signal});
    if (response.status >= 300 && response.status < 400) {
      await response.body?.cancel();
      throw new KujoEmailError("EMAIL_SDK_REDIRECT_DENIED", response.status);
    }
    const reader = response.body?.getReader();
    // A byte ceiling must also bound memory for highly fragmented responses.
    // Grow one owned buffer instead of retaining one object per network chunk.
    let bytes = new Uint8Array(0);
    let size = 0;
    if (reader) {
      while (true) {
        const {done, value} = await reader.read();
        if (done) break;
        if (!value) continue;
        size += value.byteLength;
        if (size > 8 * 1024 * 1024) {
          await reader.cancel();
          throw new KujoEmailError("EMAIL_SDK_RESPONSE_TOO_LARGE", response.status);
        }
        if (size > bytes.byteLength) {
          const grown = new Uint8Array(Math.min(8 * 1024 * 1024, Math.max(size, bytes.byteLength * 2, 4096)));
          grown.set(bytes);
          bytes = grown;
        }
        bytes.set(value, size - value.byteLength);
      }
    }
    let text: string;
    try { text = new TextDecoder("utf-8", {fatal: true}).decode(bytes.subarray(0, size)); }
    catch { throw new KujoEmailError("EMAIL_SDK_RESPONSE_INVALID", response.status); }
    return {status: response.status, async text() { return text; }};
  } catch (error) {
    if (error instanceof KujoEmailError) throw error;
    throw new KujoEmailError("EMAIL_SDK_TRANSPORT_ERROR");
  } finally {
    clearTimeout(deadline);
  }
};

export class KujoEmailClient {
  private readonly baseUrl: string;
  constructor(baseUrl: string, private readonly credential: string, private readonly transport: Transport = boundedFetch) {
    if (typeof baseUrl !== "string" || typeof credential !== "string" || !credential || /[^\x21-\x7e]/.test(credential)) {
      throw new KujoEmailError("EMAIL_SDK_CLIENT_INVALID");
    }
    this.baseUrl = baseUrl.replace(/\/$/, "");
    let parsed: URL;
    try { parsed = new URL(this.baseUrl); } catch { throw new KujoEmailError("EMAIL_SDK_CLIENT_INVALID"); }
    const safe = parsed.protocol === "https:" || (parsed.protocol === "http:" && ["127.0.0.1", "localhost", "[::1]"].includes(parsed.hostname));
    if (!safe || parsed.username || parsed.password || parsed.search || parsed.hash || /[\x00-\x20\x7f\\]/.test(this.baseUrl) || !credential) {
      throw new KujoEmailError("EMAIL_SDK_CLIENT_INVALID");
    }
  }

  private async call(path: string, init: RequestInit): Promise<Record<string, unknown>> {
    const response = await this.transport(this.baseUrl + path, {...init, redirect: "manual"});
    if (response.status >= 300 && response.status < 400) throw new KujoEmailError("EMAIL_SDK_REDIRECT_DENIED", response.status);
    const text = await response.text();
    // The default transport already counts raw bytes and strictly decodes UTF-8.
    // Only trusted custom transports need a second byte check after text intake.
    if (this.transport !== boundedFetch && new TextEncoder().encode(text).length > 8 * 1024 * 1024) throw new KujoEmailError("EMAIL_SDK_RESPONSE_TOO_LARGE", response.status);
    let payload: any;
    try { payload = JSON.parse(text); } catch { throw new KujoEmailError("EMAIL_SDK_RESPONSE_INVALID", response.status); }
    if (payload?.schema !== "dev.kujolang.email.api.v1" || typeof payload.ok !== "boolean") throw new KujoEmailError("EMAIL_SDK_RESPONSE_SCHEMA_INVALID", response.status, payload);
    if (response.status < 200 || response.status >= 300 || !payload.ok) {
      const code = payload?.data?.result?.code;
      const safeCode = typeof code === "string" && code.length <= 128 && /^[A-Z]/.test(code) && !/[^A-Z0-9_]/.test(code);
      throw new KujoEmailError(safeCode ? code : "EMAIL_SDK_REQUEST_FAILED", response.status, payload);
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
    if (typeof messageId !== "string" || messageId.length < 8 || messageId.length > 128 || !messageId.startsWith("em_msg_") || /[^A-Za-z0-9_-]/.test(messageId)) throw new KujoEmailError("EMAIL_SDK_MESSAGE_ID_INVALID");
    return this.call(`/v1/messages/${messageId}/trace`, {method: "GET", headers: {Authorization: `Bearer ${this.credential}`}});
  }
}
