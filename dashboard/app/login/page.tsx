'use client';
import { useState } from 'react';
import { supabase } from '@/lib/supabase';

export default function LoginPage() {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true); setError(null);
    const { error } = await supabase().auth.signInWithPassword({ email: email.trim(), password });
    setBusy(false);
    if (error) setError('البريد أو كلمة المرور غير صحيحة');
  }

  return (
    <div className="grid min-h-screen place-items-center p-4">
      <form onSubmit={submit} className="card w-full max-w-sm space-y-4 p-6">
        <div className="text-center">
          <span className="mx-auto mb-3 grid h-12 w-12 place-items-center rounded-2xl bg-accent text-2xl text-white">✦</span>
          <h1 className="text-xl font-bold">AI Front Desk</h1>
          <p className="text-sm text-slate-500">دخول الموظفين</p>
        </div>
        <input className="input" type="email" dir="ltr" placeholder="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoComplete="username" />
        <input className="input" type="password" dir="ltr" placeholder="password" value={password} onChange={(e) => setPassword(e.target.value)} required autoComplete="current-password" />
        {error && <p className="text-sm text-red-600">{error}</p>}
        <button className="btn-primary w-full" disabled={busy}>{busy ? '…' : 'دخول'}</button>
      </form>
    </div>
  );
}
