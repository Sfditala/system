'use client';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';

// Browser client: anon/publishable key + the staff user's session. RLS does the rest.
// The service_role key is never used here.
let client: SupabaseClient | null = null;

export function supabase(): SupabaseClient {
  if (client) return client;
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  if (!url || !key) throw new Error('Missing NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY in .env.local');
  client = createClient(url, key, { auth: { persistSession: true, autoRefreshToken: true } });
  return client;
}
