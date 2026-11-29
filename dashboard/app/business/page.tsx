'use client';
import { useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';

type Biz = { dataset: string; name: string; type: string; address: string | null; phone_display: string | null; booking_policy: string | null; cancellation_policy: string | null; payment_methods: string | null; language_style: string; timezone: string; faq: { q: string; a: string }[] };
type Svc = { id: string; name: string; description: string | null; duration_min: number; price_display: string | null; bookable: boolean };
type Hour = { weekday: number; open_time: string | null; close_time: string | null; break_start: string | null; break_end: string | null; closed: boolean };
const DAYS = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const t = (x: string | null) => (x ? x.slice(0, 5) : '');

export default function BusinessPage() {
  const [biz, setBiz] = useState<Biz | null>(null);
  const [svcs, setSvcs] = useState<Svc[]>([]);
  const [hours, setHours] = useState<Hour[]>([]);

  useEffect(() => {
    const sb = supabase();
    sb.from('business_info').select('*').limit(1).maybeSingle().then(({ data }) => setBiz(data as Biz));
    sb.from('services').select('id, name, description, duration_min, price_display, bookable').eq('active', true).order('sort').then(({ data }) => setSvcs((data as Svc[]) ?? []));
    sb.from('working_hours').select('*').order('weekday').then(({ data }) => setHours((data as Hour[]) ?? []));
  }, []);

  if (!biz) return <div className="text-slate-400">…</div>;
  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-center gap-3">
        <h1 className="text-xl font-bold">{biz.name}</h1>
        <span className="chip bg-accent-soft text-accent-ink">dataset: {biz.dataset}</span>
        <span className="chip bg-amber-100 text-amber-800">بيانات تجريبية</span>
      </div>
      <div className="grid gap-4 lg:grid-cols-3">
        <section className="card space-y-2 p-5 text-sm lg:col-span-1">
          <h2 className="mb-2 font-bold">المعلومات</h2>
          <Row k="النوع" v={biz.type} /><Row k="العنوان" v={biz.address} /><Row k="الهاتف" v={biz.phone_display} />
          <Row k="الحجز" v={biz.booking_policy} /><Row k="الإلغاء" v={biz.cancellation_policy} /><Row k="الدفع" v={biz.payment_methods} />
          <Row k="أسلوب الرد" v={biz.language_style} /><Row k="المنطقة الزمنية" v={biz.timezone} />
        </section>
        <section className="card p-5 lg:col-span-2">
          <h2 className="mb-3 font-bold">الخدمات</h2>
          <ul className="divide-y divide-slate-100 text-sm">
            {svcs.map((s) => (
              <li key={s.id} className="flex flex-wrap items-center gap-2 py-2.5">
                <span className="font-semibold">{s.name}</span>
                <span className="text-slate-500">· {s.duration_min} دقيقة · {s.price_display}</span>
                {!s.bookable && <span className="chip bg-slate-100 text-slate-600">بدون حجز أونلاين</span>}
                {s.description && <p className="w-full text-slate-500">{s.description}</p>}
              </li>
            ))}
          </ul>
        </section>
        <section className="card p-5">
          <h2 className="mb-3 font-bold">ساعات العمل</h2>
          <ul className="space-y-1.5 text-sm">
            {[6, 0, 1, 2, 3, 4, 5].map((d) => {
              const h = hours.find((x) => x.weekday === d);
              return <li key={d} className="flex justify-between"><span>{DAYS[d]}</span>
                <span className="font-mono text-slate-600" dir="ltr">{!h || h.closed ? 'مغلق' : `${t(h.open_time)}–${t(h.close_time)}${h.break_start ? ` (break ${t(h.break_start)}–${t(h.break_end)})` : ''}`}</span></li>;
            })}
          </ul>
        </section>
        <section className="card p-5 lg:col-span-2">
          <h2 className="mb-3 font-bold">الأسئلة الشائعة</h2>
          <dl className="space-y-3 text-sm">{(biz.faq ?? []).map((f, i) => <div key={i}><dt className="font-semibold">{f.q}</dt><dd className="text-slate-600">{f.a}</dd></div>)}</dl>
        </section>
      </div>
      <div className="card border-dashed p-4 text-sm text-slate-600">
        <b>تعديل البيانات:</b> كل المعلومات (الخدمات، الأسعار، الساعات، الأسئلة الشائعة) موجودة بقاعدة البيانات. أي تعديل عليها بيبيّن بردود المساعد من أول رسالة، بدون تعديل على الـ workflows. لإعادة البيانات التجريبية: <code className="rounded bg-slate-100 px-1.5" dir="ltr">select public.load_dataset(&apos;office-services&apos;);</code>
      </div>
    </div>
  );
}

function Row({ k, v }: { k: string; v: string | null }) {
  return <div className="flex gap-2"><span className="w-24 shrink-0 text-slate-500">{k}</span><span>{v || '—'}</span></div>;
}
