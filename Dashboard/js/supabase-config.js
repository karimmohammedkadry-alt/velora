/* Public Supabase client configuration. Never place service-role keys in frontend files. */
window.VELORA_SUPABASE_URL = 'https://sxosvqqfiuggxcpgfmcr.supabase.co';
window.VELORA_SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_a0CaEinE8zNA3frzGc-wVQ_sSGZG4sH';
window.veloraSupabase = window.supabase.createClient(
  window.VELORA_SUPABASE_URL,
  window.VELORA_SUPABASE_PUBLISHABLE_KEY,
  { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } }
);
