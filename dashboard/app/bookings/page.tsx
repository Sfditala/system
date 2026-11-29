'use client';
import { useCallback, useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';
import type { Booking } from '@/lib/types';
import { day, dayBounds, hm, localDate } from '@/lib/format';

const STATUS: Record<Booking['status'], { label: string; cls: string }> = {
  confirmed: { label: 'مؤكد', cls: 'bg-emerald-100 text-emerald-800' },
  cancelled: { label: 'ملغي', cls: 'bg-rose-100 text-rose-700' },
  completed: { label: 'مكتمل', cls: 'bg-slate-200 text-slate-700' },
  no_show: { label: 'لم يحضر', cls: 'bg-amber-100 text-amber-800' },
};

export default function BookingsPage() {
  const [date, setDate] = useState<string>('');           // '' = today and upcoming
  const [rows, setRows] = useState<Booking[]>([]);
  const [flash, setFlash] = useState<string | null>(null);

  const load = useCallback(async () => {
    let q = supabase().from('bookings')
      .select('id, code, starts_at, ends_at, status, notes, reminder_sent, customers(full_name, phone, tg_first_name), services(name)')
      .order('starts_at', { ascending: true }).limit(200);
    if (date) { const b = dayBounds(date); q = q.gte('starts_at', b.start).lt('starts_at', b.end); }
    else q = q.gte('starts_at', dayBounds(localDate()).start);
    const { data } = await q;
    setRows((data as unknown as Booking[]) ?? []);
  }, [date]);

  useEffect(() => { load(); }, [load]);
  useEffect(() => {
    const sb = supabase();
    const ch = sb.channel('bookings-page')
      .on('postgres_changes', { event: '*', schema: 'public', table: 'bookings' }, (p) => {
        setFlash((p.new as { id?: string })?.id ?? null);
        load();
        setTimeout(() => setFlash(null), 2500);
      }).subscribe();
    return () => { sb.removeChannel(ch); };
  }, [load]);

  let lastDay = '';
  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-xl font-bold">الحجوزات</h1>
          <p className="text-sm text-slate-500">اليوم والقادم — تتحدث مباشرة</p>
        </div>
        <div className="flex items-center gap-2">
          <input type="date" className="input !w-auto" value={date} onChange={(e) => setDate(e.target.value)} />
          {date && <button className="btn-ghost" onClick={() => setDate('')}>كل القادم</button>}
        </div>
      </div>
      <div className="card overflow-x-auto">
        <table className="w-full min-w-[640px] text-sm">
          <thead className="bg-slate-50 text-right text-xs text-slate-500">
            <tr><th className="p-3">الوقت</th><th className="p-3">الخدمة</th><th className="p-3">العميل</th><th className="p-3">الهاتف</th><th className="p-3">الرمز</th><th className="p-3">الحالة</th></tr>
          </thead>
          <tbody>
            {rows.length === 0 && <tr><td colSpan={6} className="p-8 text-center text-slate-400">لا يوجد حجوزات</td></tr>}
            {rows.map((b) => {
              const d = day(b.starts_at);
              const header = d !== lastDay ? (lastDay = d) : null;
              return [
                header && <tr key={b.id + '-h'}><td colSpan={6} className="bg-slate-50/60 px-3 pt-4 pb-1 text-xs font-bold text-slate-500">{header}</td></tr>,
                <tr key={b.id} className={`border-t border-slate-100 transition-colors duration-700 ${flash === b.id ? 'bg-accent-soft' : ''}`}>
                  <td className="p-3 font-mono" dir="ltr">{hm(b.starts_at)}–{hm(b.ends_at)}</td>
                  <td className="p-3 font-semibold">{b.services?.name}</td>
                  <td className="p-3">{b.customers?.full_name ?? b.customers?.tg_first_name}</td>
                  <td className="p-3 font-mono" dir="ltr">{b.customers?.phone}</td>
                  <td className="p-3 font-mono">{b.code}</td>
                  <td className="p-3"><span className={`chip ${STATUS[b.status].cls}`}>{STATUS[b.status].label}</span></td>
                </tr>,
              ];
            })}
          </tbody>
        </table>
      </div>
    </div>
  );
}
