'use client';
import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import type { Handoff } from '@/lib/types';
import { REASON_LABEL, day, hm } from '@/lib/format';
import { useStaff } from '@/components/Shell';

export default function HandoffsPage() {
  const { session, staffName } = useStaff();
  const [rows, setRows] = useState<Handoff[]>([]);
  const [drafts, setDrafts] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const [note, setNote] = useState<Record<string, string>>({});

  const load = useCallback(async () => {
    const { data } = await supabase().from('handoffs')
      .select('id, created_at, reason, summary, status, resolved_by, resolved_at, customer_id, customers(tg_first_name, full_name, phone, ai_paused)')
      .order('status', { ascending: true }).order('created_at', { ascending: false }).limit(100);
    setRows((data as unknown as Handoff[]) ?? []);
  }, []);

  useEffect(() => { load(); }, [load]);
  useEffect(() => {
    const sb = supabase();
    const ch = sb.channel('handoffs-page').on('postgres_changes', { event: '*', schema: 'public', table: 'handoffs' }, () => load()).subscribe();
    return () => { sb.removeChannel(ch); };
  }, [load]);

  async function act(h: Handoff, action: 'reply' | 'resolve') {
    const text = (drafts[h.id] ?? '').trim();
    if (action === 'reply' && !text) return;
    setBusy(h.id + action);
    setNote((n) => ({ ...n, [h.id]: '' }));
    const res = await fetch('/api/staff-action', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${session.access_token}` },
      body: JSON.stringify({ action, handoff_id: h.id, text, staff_name: staffName }),
    });
    const body = await res.json().catch(() => ({}));
    setBusy(null);
    if (res.ok && body.ok) {
      setDrafts((d) => ({ ...d, [h.id]: '' }));
      setNote((n) => ({ ...n, [h.id]: action === 'reply' ? (body.delivered === false ? 'انحفظ (عميل تجريبي، ما في تيليجرام)' : 'وصل الرد للعميل ✓') : 'تم الحل ورجع المساعد ✓' }));
      load();
    } else {
      setNote((n) => ({ ...n, [h.id]: 'ما زبط: ' + (body.error ?? res.status) }));
    }
  }

  return (
    <div className="space-y-4">
      <div>
        <h1 className="text-xl font-bold">التحويلات للموظفين</h1>
        <p className="text-sm text-slate-500">المفتوحة أولاً. المساعد الآلي متوقف للعميل لحد ما تنحل التذكرة.</p>
      </div>
      {rows.length === 0 && <div className="card p-8 text-center text-slate-400">لا يوجد تحويلات</div>}
      <div className="grid gap-4 lg:grid-cols-2">
        {rows.map((h) => {
          const open = h.status === 'open';
          return (
            <article key={h.id} className={`card p-5 ${open ? 'border-amber-300' : 'opacity-70'}`}>
              <div className="mb-3 flex flex-wrap items-center gap-2">
                <span className={`chip ${open ? 'bg-amber-100 text-amber-800' : 'bg-slate-200 text-slate-600'}`}>{open ? 'مفتوحة' : 'محلولة'}</span>
                <span className="chip bg-slate-100 text-slate-700">{REASON_LABEL[h.reason] ?? h.reason}</span>
                {open && h.customers?.ai_paused && <span className="chip bg-rose-100 text-rose-700">المساعد متوقف</span>}
                <span className="ms-auto text-xs text-slate-400">{day(h.created_at)} · {hm(h.created_at)}</span>
              </div>
              <div className="mb-2 font-bold">{h.customers?.full_name ?? h.customers?.tg_first_name ?? 'عميل'} <span className="font-mono text-sm font-normal text-slate-500" dir="ltr">{h.customers?.phone ?? ''}</span></div>
              <p className="mb-4 whitespace-pre-line rounded-xl bg-slate-50 p-3 text-sm leading-7 text-slate-700">{h.summary || '—'}</p>
              {open ? (
                <div className="space-y-2">
                  <textarea className="input min-h-[72px]" maxLength={1000} placeholder="اكتب رداً للعميل…" value={drafts[h.id] ?? ''}
                    onChange={(e) => setDrafts((d) => ({ ...d, [h.id]: e.target.value }))} />
                  <div className="flex flex-wrap gap-2">
                    <button className="btn-primary" disabled={!!busy || !(drafts[h.id] ?? '').trim()} onClick={() => act(h, 'reply')}>{busy === h.id + 'reply' ? '…' : 'رد على العميل'}</button>
                    <button className="btn-ghost" disabled={!!busy} onClick={() => act(h, 'resolve')}>{busy === h.id + 'resolve' ? '…' : 'تم الحل وإعادة المساعد'}</button>
                  </div>
                </div>
              ) : (
                <p className="text-xs text-slate-500">حلّها {h.resolved_by} {h.resolved_at ? '· ' + hm(h.resolved_at) : ''}</p>
              )}
              {note[h.id] && <p className="mt-2 text-sm text-accent-ink">{note[h.id]}</p>}
            </article>
          );
        })}
      </div>
    </div>
  );
}
