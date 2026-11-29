'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import { supabase } from '@/lib/supabase';
import type { EventRow } from '@/lib/types';
import { STAGES, type StageKey, STEP_LABEL, channelIcon, dayBounds, localDate, shortDetail, stageOf, time } from '@/lib/format';

type FeedItem = EventRow & { who: string; fresh?: boolean };
type Kpis = { bookingsToday: number; openHandoffs: number; messagesToday: number };

export default function LivePage() {
  const [feed, setFeed] = useState<FeedItem[]>([]);
  const [kpis, setKpis] = useState<Kpis>({ bookingsToday: 0, openHandoffs: 0, messagesToday: 0 });
  const [run, setRun] = useState<{ id: string | null; who: string; channel: EventRow['channel']; reached: StageKey[]; lit: StageKey | null; litAt: number; result: string | null; blocked: string | null }>(
    { id: null, who: '', channel: null, reached: [], lit: null, litAt: 0, result: null, blocked: null });
  const [live, setLive] = useState(false);
  const names = useRef(new Map<string, string>());

  const nameOf = useCallback(async (customerId: string | null) => {
    if (!customerId) return 'عميل';
    const cached = names.current.get(customerId);
    if (cached) return cached;
    const { data } = await supabase().from('customers').select('tg_first_name, full_name').eq('id', customerId).maybeSingle();
    const n = (data?.full_name || data?.tg_first_name || 'عميل').split(' ')[0];
    names.current.set(customerId, n);
    return n;
  }, []);

  const loadKpis = useCallback(async () => {
    const sb = supabase();
    const { start, end } = dayBounds(localDate());
    const [b, h, m] = await Promise.all([
      sb.from('bookings').select('id', { count: 'exact', head: true }).eq('status', 'confirmed').gte('starts_at', start).lt('starts_at', end),
      sb.from('handoffs').select('id', { count: 'exact', head: true }).eq('status', 'open'),
      sb.from('events').select('id', { count: 'exact', head: true }).eq('step', 'message_received').gte('created_at', start).lt('created_at', end),
    ]);
    setKpis({ bookingsToday: b.count ?? 0, openHandoffs: h.count ?? 0, messagesToday: m.count ?? 0 });
  }, []);

  const applyToRun = useCallback((e: EventRow, who: string) => {
    const stage = stageOf(e.step);
    setRun((r) => {
      const sameRun = e.run_id && r.id === e.run_id;
      if (e.step === 'message_received') {
        return { id: e.run_id, who, channel: e.channel, reached: ['received'], lit: 'received', litAt: Date.now(), result: null, blocked: null };
      }
      if (!sameRun) return r;
      if (e.step === 'guard_blocked') return { ...r, blocked: shortDetail(e) };
      if (!stage) return r;
      const reached = r.reached.includes(stage) ? r.reached : [...r.reached, stage];
      const result = stage === 'result' ? (e.step === 'booking_created' ? `تم الحجز · ${(e.detail as any).code ?? ''}` : e.step === 'handoff_created' ? 'تحويل لموظف' : 'تم الإلغاء') : r.result;
      return { ...r, reached, lit: stage, litAt: Date.now(), result };
    });
  }, []);

  useEffect(() => {
    const sb = supabase();
    let cancelled = false;
    (async () => {
      const { data } = await sb.from('events').select('*').order('created_at', { ascending: false }).limit(40);
      if (cancelled || !data) return;
      const rows: FeedItem[] = [];
      for (const e of data as EventRow[]) rows.push({ ...e, who: await nameOf(e.customer_id) });
      setFeed(rows);
      // rebuild the latest run so the pipeline is not empty on load
      const last = rows.find((x) => x.step === 'message_received');
      const order = (x: EventRow) => (x.step === 'message_received' ? 0 : x.step === 'reply_sent' ? 2 : 1);
      if (last) rows.filter((x) => x.run_id === last.run_id)
        .sort((a, b) => a.created_at.localeCompare(b.created_at) || order(a) - order(b))
        .forEach((x) => applyToRun(x, x.who));
    })();
    loadKpis();

    const channel = sb.channel('live-pipeline')
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'events' }, async (payload) => {
        const e = payload.new as EventRow;
        const who = await nameOf(e.customer_id);
        setFeed((f) => [{ ...e, who, fresh: true }, ...f].slice(0, 60));
        applyToRun(e, who);
        if (['message_received', 'booking_created', 'booking_cancelled', 'handoff_created'].includes(e.step)) loadKpis();
      })
      .on('postgres_changes', { event: '*', schema: 'public', table: 'handoffs' }, () => loadKpis())
      .on('postgres_changes', { event: '*', schema: 'public', table: 'bookings' }, () => loadKpis())
      .subscribe((status) => setLive(status === 'SUBSCRIBED'));
    return () => { cancelled = true; sb.removeChannel(channel); };
  }, [nameOf, loadKpis, applyToRun]);

  return (
    <div className="space-y-6">
      <section className="grid gap-4 sm:grid-cols-3">
        <Kpi label="حجوزات اليوم" value={kpis.bookingsToday} />
        <Kpi label="تحويلات مفتوحة" value={kpis.openHandoffs} warn={kpis.openHandoffs > 0} />
        <Kpi label="رسائل اليوم" value={kpis.messagesToday} />
      </section>

      <section className="card p-5 sm:p-7">
        <div className="mb-6 flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-lg font-bold">المسار المباشر</h2>
            <p className="text-sm text-slate-500">
              {run.id ? <>آخر رسالة: <b className="text-slate-700">{run.who}</b> {channelIcon(run.channel)}</> : 'بانتظار أول رسالة…'}
              {run.blocked && <span className="chip ms-2 bg-amber-100 text-amber-800">{run.blocked}</span>}
            </p>
          </div>
          <span className={`chip ${live ? 'bg-emerald-100 text-emerald-800' : 'bg-slate-100 text-slate-500'}`}>
            <span className={`me-1.5 inline-block h-2 w-2 rounded-full ${live ? 'bg-emerald-500' : 'bg-slate-400'}`} />
            {live ? 'مباشر' : 'جاري الاتصال…'}
          </span>
        </div>

        <ol className="grid grid-cols-2 gap-3 md:grid-cols-6 md:gap-0">
          {STAGES.map((s, i) => {
            const reached = run.reached.includes(s.key);
            const isLit = run.lit === s.key;
            return (
              <li key={s.key} className="relative flex flex-col items-center text-center">
                {i > 0 && (
                  <span aria-hidden className={`absolute left-1/2 top-7 hidden h-1 w-full -translate-y-1/2 rounded-full transition-colors duration-700 md:block ${reached && run.reached.includes(STAGES[i - 1].key) ? 'bg-accent' : 'bg-slate-200'}`} />
                )}
                <span key={isLit ? run.litAt : 'idle'}
                  className={`relative z-10 grid h-14 w-14 place-items-center rounded-full border-2 text-lg font-bold transition-all duration-700
                    ${reached ? 'border-accent bg-accent text-white' : 'border-slate-200 bg-white text-slate-400'}
                    ${isLit ? 'animate-glow scale-110' : ''}`}>
                  {reached ? '✓' : i + 1}
                </span>
                <span className={`mt-3 text-sm font-bold transition-colors duration-700 ${reached ? 'text-slate-900' : 'text-slate-400'}`}>{s.label}</span>
                <span className="text-xs text-slate-400">{s.key === 'result' && run.result ? <b className="text-accent">{run.result}</b> : s.hint}</span>
              </li>
            );
          })}
        </ol>
      </section>

      <section className="card overflow-hidden">
        <div className="border-b border-slate-100 px-5 py-3 font-bold">سجل الأحداث المباشر</div>
        <ul className="max-h-[52vh] divide-y divide-slate-100 overflow-y-auto">
          {feed.length === 0 && <li className="px-5 py-8 text-center text-slate-400">لا يوجد أحداث بعد</li>}
          {feed.map((e) => (
            <li key={e.id} className={`grid grid-cols-[4.5rem_1.5rem_6rem_9rem_1fr] items-center gap-3 px-5 py-2.5 text-sm ${e.fresh ? 'animate-slidein bg-accent-soft/40' : ''}`}>
              <span className="font-mono text-xs text-slate-400" dir="ltr">{time(e.created_at)}</span>
              <span title={e.channel ?? ''}>{channelIcon(e.channel)}</span>
              <span className="truncate font-semibold">{e.who}</span>
              <span className={`chip justify-center ${stepTone(e.step)}`}>{STEP_LABEL[e.step]}</span>
              <span className="truncate text-slate-600">{shortDetail(e)}</span>
            </li>
          ))}
        </ul>
      </section>
    </div>
  );
}

function Kpi({ label, value, warn }: { label: string; value: number; warn?: boolean }) {
  return (
    <div className="card p-5">
      <div className="text-sm text-slate-500">{label}</div>
      <div className={`mt-1 text-4xl font-bold tabular-nums ${warn ? 'text-amber-600' : 'text-slate-900'}`}>{value}</div>
    </div>
  );
}

function stepTone(step: EventRow['step']) {
  if (step === 'booking_created') return 'bg-emerald-100 text-emerald-800';
  if (step === 'handoff_created') return 'bg-amber-100 text-amber-800';
  if (step === 'error') return 'bg-red-100 text-red-700';
  if (step === 'guard_blocked') return 'bg-slate-200 text-slate-700';
  if (step === 'booking_cancelled') return 'bg-rose-100 text-rose-700';
  return 'bg-accent-soft text-accent-ink';
}
