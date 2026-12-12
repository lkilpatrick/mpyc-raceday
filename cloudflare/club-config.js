// The club file contains only client-visible settings. Never forward arbitrary
// environment variables or arbitrary JSON keys to Dart or Wrangler.
export function clubConfig(input) {
  const fields = ["CLUB_SLUG", "CLUB_NAME", "CLUB_SHORT_NAME", "SUPABASE_URL",
    "SUPABASE_PUBLISHABLE_KEY", "SITE_URL"];
  const optional = ["CLUB_PRIMARY", "CLUB_SECONDARY", "CLUB_ACCENT", "CLUB_LOGO"];
  if (!fields.every(k => typeof input[k] === "string" && input[k].trim()) ||
      Object.keys(input).some(k => !fields.includes(k) && !optional.includes(k))) {
    throw new Error("Incomplete or unknown club settings");
  }
  const slug = input.CLUB_SLUG;
  if (!/^[a-z][a-z0-9-]{1,40}$/.test(slug) || slug === "mpyc" ||
      !/^https:\/\/[a-z0-9]{20}\.supabase\.co$/.test(input.SUPABASE_URL) ||
      input.SUPABASE_URL.includes("gcwmbckpxspesswvxmeh") ||
      !/^sb_publishable_[\w-]+$/.test(input.SUPABASE_PUBLISHABLE_KEY) ||
      !/^https:\/\/[a-z0-9.-]+$/.test(input.SITE_URL) || input.SITE_URL.includes("mpyc-raceday-trial") || input.SITE_URL === "https://mpyc-raceday.app" ||
      /[<>"&]/.test(input.CLUB_NAME + input.CLUB_SHORT_NAME) ||
      (input.CLUB_LOGO && !/^assets\/images\/[\w-]+\.png$/.test(input.CLUB_LOGO))) {
    throw new Error("Invalid or reserved club settings");
  }
  return { ...input, BACKEND: "supabase" };
}
