import type { EventRow, Step } from './types';

export const TZ = 'Asia/Hebron';

export function time(iso: string) {
  return new Intl.DateTimeFormat('ar-PS-u-nu-latn', { hour: '2-digit', minute: '2-digit', second: '2-digit', hour12: false, timeZone: TZ }).format(new Date(iso));
}
export function hm(iso: string) {
  return new Intl.DateTimeFormat('ar-PS-u-nu-latn', { hour: '2-digit', minute: '2-digit', hour12: false, timeZone: TZ }).format(new Date(iso));
}
export function day(iso: string) {
  return new Intl.DateTimeFormat('ar-PS-u-nu-latn', { weekday: 'long', day: 'numeric', month: 'long', timeZone: TZ }).format(new Date(iso));
}
/** YYYY-MM-DD in the business timezone */
export function localDate(d: Date = new Date()) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit' }).format(d);
}
/** Offset of the business timezone from UTC at a given instant, in ms (independent of the viewer's machine zone). */
function tzOffsetMs(at: Date) {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: TZ, hourCycle: 'h23', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit' })
    .formatToParts(at).map((x) => [x.type, x.value]));
  return Date.UTC(+p.year, +p.month - 1, +p.day, +p.hour, +p.minute, +p.second) - Math.floor(at.getTime() / 1000) * 1000;
}
/** UTC ISO bounds of a local day in the business timezone */
export function dayBounds(ymd: string) {
  const [y, m, d] = ymd.split('-').map(Number);
  const midnightUtc = Date.UTC(y, m - 1, d);
  const start = new Date(midnightUtc - tzOffsetMs(new Date(midnightUtc)));
  const end = new Date(Date.UTC(y, m - 1, d + 1) - tzOffsetMs(new Date(Date.UTC(y, m - 1, d + 1))));
  return { start: start.toISOString(), end: end.toISOString() };
}

/** The six pipeline stages shown on the live page */
export const STAGES = [
  { key: 'received', label: 'استلام الرسالة', hint: 'نص، صوت أو صورة' },
  { key: 'understood', label: 'فهم الطلب', hint: 'تفريغ / وصف / نية' },
  { key: 'info', label: 'البحث بالمعلومات', hint: 'من بيانات المنشأة' },
  { key: 'availability', label: 'فحص المواعيد', hint: 'من قاعدة البيانات' },
  { key: 'confirmation', label: 'التأكيد', hint: 'ملخص ← نأكد؟' },
  { key: 'result', label: 'حجز / تحويل', hint: 'رمز الحجز أو موظف' },
] as const;
export type StageKey = (typeof STAGES)[number]['key'];

export function stageOf(step: Step): StageKey | null {
  switch (step) {
    case 'message_received': return 'received';
    case 'voice_transcribed': case 'image_described': case 'intent_detected': return 'understood';
    case 'info_searched': return 'info';
    case 'availability_checked': return 'availability';
    case 'summary_shown': return 'confirmation';
    case 'booking_created': case 'booking_cancelled': case 'handoff_created': return 'result';
    default: return null;
  }
}

export const STEP_LABEL: Record<Step, string> = {
  message_received: 'وصلت رسالة',
  voice_transcribed: 'تفريغ الرسالة الصوتية',
  image_described: 'وصف الصورة',
  intent_detected: 'تحديد الطلب',
  info_searched: 'بحث بالمعلومات',
  availability_checked: 'فحص المواعيد',
  summary_shown: 'عرض ملخص للتأكيد',
  booking_created: 'تم الحجز',
  booking_cancelled: 'تم إلغاء حجز',
  handoff_created: 'تحويل لموظف',
  reply_sent: 'تم إرسال الرد',
  guard_blocked: 'إيقاف بالحماية',
  error: 'خطأ',
};

const INTENT: Record<string, string> = { inquiry: 'استفسار', booking: 'حجز', my_bookings: 'حجوزاتي', cancel: 'إلغاء', handoff: 'طلب موظف', chat: 'دردشة' };
const GUARD: Record<string, string> = { rate_limit: 'تجاوز حد الرسائل', ai_paused: 'المحادثة عند موظف', too_long: 'رسالة طويلة', voice_too_long: 'صوت أطول من دقيقتين', file_too_big: 'ملف كبير', bad_type: 'نوع غير مدعوم' };
const SOURCE: Record<string, string> = { get_business_info: 'معلومات المنشأة', list_services: 'قائمة الخدمات', list_my_bookings: 'حجوزات العميل' };

export function shortDetail(e: EventRow): string {
  const d = e.detail as Record<string, any>;
  switch (e.step) {
    case 'message_received': return String(d.preview ?? '');
    case 'voice_transcribed': case 'image_described': return String(d.preview ?? '');
    case 'intent_detected': return INTENT[d.intent] ?? String(d.intent ?? '');
    case 'info_searched': return SOURCE[d.source] ?? '';
    case 'availability_checked': return d.ok ? `${d.service ?? ''} · ${d.date ?? ''} · ${d.free ?? 0} أوقات متاحة` : (d.error_code === 'SLOT_TAKEN' ? 'الموعد انحجز ← بدائل' : 'وقت غير متاح ← بدائل');
    case 'summary_shown': return `${d.service ?? ''} · ${d.date ?? ''} ${d.time ?? ''}`;
    case 'booking_created': return `${d.code ?? ''} · ${d.service ?? ''} · ${d.date ?? ''} ${d.time ?? ''}`;
    case 'booking_cancelled': return `${d.code ?? ''} · ${d.service ?? ''}`;
    case 'handoff_created': return REASON_LABEL[d.reason] ?? String(d.reason ?? '');
    case 'reply_sent': return (d.by === 'staff' ? `👤 ${d.staff ?? 'موظف'}: ` : '') + String(d.preview ?? '');
    case 'guard_blocked': return GUARD[d.reason] ?? String(d.error_code ?? d.reason ?? '');
    case 'error': return String(d.message ?? d.error_code ?? '');
  }
  return '';
}

export function channelIcon(c: EventRow['channel']) {
  return c === 'voice' ? '🎤' : c === 'image' ? '🖼️' : c === 'staff' ? '👤' : '💬';
}

export const REASON_LABEL: Record<string, string> = {
  customer_request: 'العميل طلب موظف', complaint: 'شكوى', sensitive: 'موضوع حساس', payment_dispute: 'دفع / استرجاع',
  repeated_failure: 'تعثّر المساعد', unknown_answer: 'سؤال غير موجود بالبيانات', other: 'أخرى',
};
