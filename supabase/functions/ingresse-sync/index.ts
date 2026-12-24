// Busca na API da Ingresse os pedidos novos ou alterados e entrega ao banco (ingresse_api_receber).
// Chamada a cada minuto pelo pg_cron. Chaves nos Secrets: INGRESSE_CLIENT_ID e INGRESSE_CLIENT_SECRET.
import { createClient } from "npm:@supabase/supabase-js@2";

const AUTH = "https://auth.prod.ingresse.com/realms/ingresse/protocol/openid-connect/token";
const BASE = Deno.env.get("INGRESSE_API_BASE") ?? "https://apigw-backstage-bff.prod.ingresse.com";
const ORG = "0884f6e8-4807-45fd-9a19-fe81a9d46b1f";
const EVENTO = "4f8607b2-b67a-468d-8b24-f8cabc582676";
const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

const resp = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { "content-type": "application/json" } });

async function buscar(url: string, init: RequestInit, passo: string) {
  const r = await fetch(url, { ...init, redirect: "error", signal: AbortSignal.timeout(35000) });
  const t = await r.text();
  if (!r.ok) throw new Error(`${passo}: ${r.status} ${t.slice(0, 200)}`);
  try { return JSON.parse(t); } catch { throw new Error(`${passo}: resposta não é JSON`); }
}

// guarda só o necessário para liberar o acesso: sem documento, telefone ou nascimento
// deno-lint-ignore no-explicit-any
const enxuga = (o: any) => ({
  order_id: o.order_id, order_status: o.order_status, payment_status: o.payment_status, event_title: o.event_title,
  order_created_at: o.order_created_at, order_updated_at: o.order_updated_at, timezone: o.timezone,
  buyer_name: o.buyer_name, buyer_email: o.buyer_email,
  // deno-lint-ignore no-explicit-any
  items: (o.items ?? []).map((i: any) => ({
    product_type: i.product_type, group_name: i.group_name, ticket_name: i.ticket_name, ticket_tier_name: i.ticket_tier_name,
    bundle_name: i.bundle_name, bundle_tier_name: i.bundle_tier_name, product_name: i.product_name, item_quantity: i.item_quantity,
    // deno-lint-ignore no-explicit-any
    holders: (i.holders ?? []).map((h: any) => ({ name: h.name, email: h.email, is_dependent: h.is_dependent, guardian_email: h.guardian?.email ?? null })),
  })),
});

Deno.serve(async (req) => {
  const { data: cfg, error } = await db.from("ingresse_api_estado").select("token, desde").single();
  if (error || !cfg) return resp({ erro: "estado" }, 500);
  if (req.headers.get("x-sync-token") !== cfg.token) return resp({ erro: "não autorizado" }, 401);
  try {
    const id = Deno.env.get("INGRESSE_CLIENT_ID")?.trim(), secret = Deno.env.get("INGRESSE_CLIENT_SECRET")?.trim();
    if (!id || !secret) throw new Error("faltam os secrets INGRESSE_CLIENT_ID e INGRESSE_CLIENT_SECRET");
    const { access_token } = await buscar(AUTH, {
      method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "client_credentials", client_id: id, client_secret: secret }),
    }, "login");
    let cursor = "", total = 0;
    for (let pag = 0; pag < 40; pag++) {
      const q = new URLSearchParams({ limit: "200" });
      if (cfg.desde) q.set("updated_after", cfg.desde);
      if (cursor) q.set("cursor", cursor);
      const r = await buscar(`${BASE}/v1/reports/organizations/${ORG}/events/${EVENTO}/orders?${q}`,
        { headers: { authorization: `Bearer ${access_token}`, accept: "application/json" } }, "pedidos");
      const itens = (r.items ?? []).map(enxuga);
      if (itens.length) {
        const { error: e } = await db.rpc("ingresse_api_receber", { p: itens });
        if (e) throw new Error("banco: " + e.message);
        total += itens.length;
      }
      if (!r.has_more || !r.next_cursor || r.next_cursor === cursor) break;
      cursor = r.next_cursor;
    }
    const { error: e } = await db.rpc("ingresse_api_fim", { p_erro: null, p_total: total });
    if (e) throw new Error("banco: " + e.message);
    return resp({ ok: true, total });
  } catch (e) {
    const m = String((e as Error).message ?? e).slice(0, 300);
    await db.rpc("ingresse_api_fim", { p_erro: m, p_total: 0 });
    return resp({ erro: m }, 502);
  }
});
