const PRODUCT_CODES = new Set(["STR01", "STR02", "E0_TEST", "E3_OBSERVER"]);
const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Cache-Control": "no-store, max-age=0",
  "Pragma": "no-cache",
  "Vary": "Origin",
};

type AllowlistRow = {
  account_login: number | string;
  broker_company: string;
  broker_server: string;
  account_mode: string;
  allowed_products: string[];
  status: string;
  valid_from: string;
  valid_until: string | null;
};

function jsonSecret(): string {
  const raw = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (raw) {
    try {
      const parsed = JSON.parse(raw) as Record<string, string>;
      if (typeof parsed.default === "string" && parsed.default.length > 0) {
        return parsed.default;
      }
      const first = Object.values(parsed).find((value) =>
        typeof value === "string" && value.length > 0
      );
      if (first) return first;
    } catch {
      // Fall through to the legacy service-role variable.
    }
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
}

function responseBody(
  status: number,
  decision: "ALLOW" | "DENY",
  requestId: string,
  login: string,
  product: string,
  expiresEpoch: number,
): Response {
  const body = [
    "STR1AUTH1",
    decision,
    requestId,
    login,
    product,
    String(expiresEpoch),
    "1",
  ].join("\n");
  return new Response(body, {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "text/plain; charset=utf-8" },
  });
}

function validText(value: string, max: number): boolean {
  return value.length > 0 && value.length <= max && !/[\r\n\0]/.test(value);
}

async function writeAudit(
  baseUrl: string,
  key: string,
  record: Record<string, unknown>,
): Promise<boolean> {
  const response = await fetch(
    `${baseUrl}/rest/v1/tickscalper_mt5_authorization_audit`,
    {
      method: "POST",
      headers: {
        apikey: key,
        Authorization: `Bearer ${key}`,
        "Content-Type": "application/json",
        Prefer: "return=minimal",
      },
      body: JSON.stringify(record),
    },
  );
  return response.status === 201 || response.status === 204;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return new Response("METHOD_NOT_ALLOWED", {
      status: 405,
      headers: CORS_HEADERS,
    });
  }

  try {
    const contentType = req.headers.get("content-type") ?? "";
    if (!contentType.toLowerCase().startsWith("application/x-www-form-urlencoded")) {
      return new Response("UNSUPPORTED_CONTENT_TYPE", {
        status: 415,
        headers: CORS_HEADERS,
      });
    }

    const rawBody = await req.text();
    if (rawBody.length === 0 || rawBody.length > 2048) {
      return new Response("INVALID_REQUEST_SIZE", {
        status: 400,
        headers: CORS_HEADERS,
      });
    }

    const form = new URLSearchParams(rawBody);
    const version = form.get("version") ?? "";
    const requestId = form.get("request_id") ?? "";
    const login = form.get("account_login") ?? "";
    const company = form.get("company") ?? "";
    const server = form.get("server") ?? "";
    const accountMode = form.get("account_mode") ?? "";
    const product = form.get("product") ?? "";

    if (
      version !== "1" ||
      !/^[A-Za-z0-9_-]{12,80}$/.test(requestId) ||
      !/^\d{1,19}$/.test(login) ||
      BigInt(login) <= 0n ||
      !validText(company, 120) ||
      !validText(server, 120) ||
      accountMode !== "DEMO" ||
      !PRODUCT_CODES.has(product)
    ) {
      return new Response("INVALID_AUTH_REQUEST", {
        status: 400,
        headers: CORS_HEADERS,
      });
    }

    const baseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const key = jsonSecret();
    if (!baseUrl || !key) {
      return new Response("AUTHORITY_UNAVAILABLE", {
        status: 503,
        headers: CORS_HEADERS,
      });
    }

    const now = new Date();
    const since = new Date(now.getTime() - 60_000).toISOString();
    const rateUrl = new URL(`${baseUrl}/rest/v1/tickscalper_mt5_authorization_audit`);
    rateUrl.searchParams.set("select", "request_id");
    rateUrl.searchParams.set("account_login", `eq.${login}`);
    rateUrl.searchParams.set("checked_at", `gte.${since}`);
    rateUrl.searchParams.set("limit", "20");

    const rateResponse = await fetch(rateUrl, {
      headers: { apikey: key, Authorization: `Bearer ${key}` },
    });
    if (!rateResponse.ok) {
      return new Response("AUTHORITY_UNAVAILABLE", {
        status: 503,
        headers: CORS_HEADERS,
      });
    }
    const recent = await rateResponse.json() as unknown[];
    if (recent.length >= 20) {
      return responseBody(429, "DENY", requestId, login, product, 0);
    }

    const lookupUrl = new URL(`${baseUrl}/rest/v1/tickscalper_mt5_account_allowlist`);
    lookupUrl.searchParams.set(
      "select",
      "account_login,broker_company,broker_server,account_mode,allowed_products,status,valid_from,valid_until",
    );
    lookupUrl.searchParams.set("account_login", `eq.${login}`);
    lookupUrl.searchParams.set("limit", "1");

    const lookup = await fetch(lookupUrl, {
      headers: { apikey: key, Authorization: `Bearer ${key}` },
    });
    if (!lookup.ok) {
      return new Response("AUTHORITY_UNAVAILABLE", {
        status: 503,
        headers: CORS_HEADERS,
      });
    }

    const rows = await lookup.json() as AllowlistRow[];
    const row = rows.length === 1 ? rows[0] : null;
    let reason = "ACCOUNT_NOT_AUTHORIZED";
    let allowed = false;

    if (!row) {
      reason = "ACCOUNT_NOT_FOUND";
    } else if (row.status !== "ACTIVE") {
      reason = "ACCOUNT_REVOKED";
    } else if (
      company.toLowerCase().indexOf(row.broker_company.toLowerCase()) < 0 ||
      server !== row.broker_server ||
      accountMode !== row.account_mode
    ) {
      reason = "BROKER_OR_ACCOUNT_MODE_MISMATCH";
    } else if (!Array.isArray(row.allowed_products) || !row.allowed_products.includes(product)) {
      reason = "PRODUCT_NOT_ENTITLED";
    } else if (new Date(row.valid_from).getTime() > now.getTime()) {
      reason = "ACCOUNT_NOT_YET_VALID";
    } else if (
      row.valid_until !== null &&
      new Date(row.valid_until).getTime() <= now.getTime()
    ) {
      reason = "ACCOUNT_ENTITLEMENT_EXPIRED";
    } else {
      allowed = true;
      reason = "AUTHORIZED";
    }

    const auditOk = await writeAudit(baseUrl, key, {
      request_id: requestId,
      account_login: login,
      broker_company: company,
      broker_server: server,
      account_mode: accountMode,
      product,
      decision: allowed ? "ALLOW" : "DENY",
      reason_code: reason,
    });
    if (!auditOk) {
      // Fail closed: a decision that could not be audited is not issued.
      return new Response("AUTHORITY_AUDIT_WRITE_FAILED", {
        status: 503,
        headers: CORS_HEADERS,
      });
    }

    if (!allowed) {
      return responseBody(403, "DENY", requestId, login, product, 0);
    }

    const expires = Math.floor(now.getTime() / 1000) + 15;
    return responseBody(200, "ALLOW", requestId, login, product, expires);
  } catch {
    return new Response("AUTHORITY_INTERNAL_ERROR", {
      status: 503,
      headers: CORS_HEADERS,
    });
  }
});
