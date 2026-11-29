import { NextResponse } from 'next/server';
import { createClient } from '@supabase/supabase-js';

// Server-only: holds the webhook secret. The browser sends the staff user's access token;
// we verify it with Supabase and check the staff table (RLS) before calling n8n.
export const runtime = 'nodejs';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function POST(req: Request) {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const anon = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
  const hook = process.env.N8N_STAFF_WEBHOOK_URL;
  const secret = process.env.STAFF_WEBHOOK_SECRET;
  if (!url || !anon || !hook || !secret) return NextResponse.json({ ok: false, error: 'server_not_configured' }, { status: 500 });

  const token = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!token) return NextResponse.json({ ok: false, error: 'unauthorized' }, { status: 401 });

  const sb = createClient(url, anon, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } });
  const { data: user, error: userErr } = await sb.auth.getUser(token);
  if (userErr || !user?.user) return NextResponse.json({ ok: false, error: 'unauthorized' }, { status: 401 });
  const { data: staff } = await sb.from('staff').select('display_name').eq('user_id', user.user.id).maybeSingle();
  if (!staff) return NextResponse.json({ ok: false, error: 'forbidden' }, { status: 403 });

  let body: { action?: string; handoff_id?: string; text?: string };
  try { body = await req.json(); } catch { return NextResponse.json({ ok: false, error: 'bad_json' }, { status: 400 }); }
  const action = body.action;
  const handoff_id = String(body.handoff_id ?? '');
  const text = String(body.text ?? '').trim().slice(0, 1000);
  if (action !== 'reply' && action !== 'resolve') return NextResponse.json({ ok: false, error: 'bad_action' }, { status: 400 });
  if (!UUID.test(handoff_id)) return NextResponse.json({ ok: false, error: 'bad_handoff_id' }, { status: 400 });
  if (action === 'reply' && !text) return NextResponse.json({ ok: false, error: 'empty_text' }, { status: 400 });

  const res = await fetch(hook, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-staff-secret': secret },
    // staff name comes from the verified staff row, not from the browser
    body: JSON.stringify({ action, handoff_id, text, staff_name: staff.display_name }),
    cache: 'no-store',
  });
  const out = await res.json().catch(() => ({ ok: false, error: `n8n_${res.status}` }));
  return NextResponse.json(out, { status: res.ok ? 200 : 502 });
}
