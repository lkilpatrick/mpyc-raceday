import { handler } from "./roster.mjs";

// Gateway JWT validation is disabled for asymmetric signing keys. Verify every
// bearer with Supabase Auth and require a club admin in the database as well.
Deno.serve(handler({
  url: Deno.env.get("SUPABASE_URL")!,
  service: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  request: fetch,
}));
