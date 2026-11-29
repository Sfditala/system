'use client';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { createContext, useContext, useEffect, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from '@/lib/supabase';

type Ctx = { session: Session; staffName: string };
const StaffContext = createContext<Ctx | null>(null);
export function useStaff() {
  const c = useContext(StaffContext);
  if (!c) throw new Error('useStaff outside Shell');
  return c;
}

const NAV = [
  { href: '/', label: 'المسار المباشر' },
  { href: '/bookings', label: 'الحجوزات' },
  { href: '/handoffs', label: 'التحويلات' },
  { href: '/business', label: 'بيانات المنشأة' },
];

export default function Shell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const [state, setState] = useState<'loading' | 'out' | 'denied' | 'in'>('loading');
  const [ctx, setCtx] = useState<Ctx | null>(null);

  useEffect(() => {
    const sb = supabase();
    async function check(session: Session | null) {
      if (!session) { setState('out'); setCtx(null); return; }
      // Only users listed in public.staff may use the dashboard (RLS returns no row otherwise).
      const { data } = await sb.from('staff').select('display_name').eq('user_id', session.user.id).maybeSingle();
      if (!data) { setState('denied'); return; }
      setCtx({ session, staffName: data.display_name });
      setState('in');
    }
    sb.auth.getSession().then(({ data }) => check(data.session));
    const { data: sub } = sb.auth.onAuthStateChange((_e, s) => { check(s); });
    return () => sub.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (state === 'out' && pathname !== '/login') router.replace('/login');
    if (state === 'in' && pathname === '/login') router.replace('/');
  }, [state, pathname, router]);

  if (pathname === '/login') return <>{children}</>;
  if (state === 'loading' || state === 'out') return <div className="grid min-h-screen place-items-center text-slate-400">…</div>;
  if (state === 'denied') {
    return (
      <div className="grid min-h-screen place-items-center p-6">
        <div className="card max-w-sm p-6 text-center">
          <p className="mb-4 font-semibold">هذا الحساب غير مسجّل كموظف.</p>
          <button className="btn-ghost" onClick={() => supabase().auth.signOut()}>تسجيل الخروج</button>
        </div>
      </div>
    );
  }

  return (
    <StaffContext.Provider value={ctx}>
      <header className="sticky top-0 z-20 border-b border-slate-200 bg-white/90 backdrop-blur">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center gap-3 px-4 py-3">
          <div className="flex items-center gap-2">
            <span className="grid h-9 w-9 place-items-center rounded-xl bg-accent text-lg text-white">✦</span>
            <div className="leading-tight">
              <div className="font-bold">AI Front Desk</div>
              <div className="text-xs text-slate-500">لوحة الاستقبال الذكي</div>
            </div>
          </div>
          <nav className="flex flex-1 flex-wrap gap-1 sm:ms-6">
            {NAV.map((n) => (
              <Link key={n.href} href={n.href}
                className={`rounded-xl px-3 py-2 text-sm font-semibold transition ${pathname === n.href ? 'bg-accent-soft text-accent-ink' : 'text-slate-600 hover:bg-slate-100'}`}>
                {n.label}
              </Link>
            ))}
          </nav>
          <div className="flex items-center gap-2 text-sm text-slate-500">
            <span>{ctx?.staffName}</span>
            <button className="btn-ghost !px-3 !py-1.5" onClick={() => supabase().auth.signOut()}>خروج</button>
          </div>
        </div>
      </header>
      <main className="mx-auto max-w-7xl px-4 py-6">{children}</main>
    </StaffContext.Provider>
  );
}
