export type Step =
  | 'message_received' | 'voice_transcribed' | 'image_described' | 'intent_detected' | 'info_searched'
  | 'availability_checked' | 'summary_shown' | 'booking_created' | 'booking_cancelled' | 'handoff_created'
  | 'reply_sent' | 'guard_blocked' | 'error';

export type EventRow = {
  id: string; created_at: string; customer_id: string | null; conversation_id: string | null;
  run_id: string | null; channel: 'text' | 'voice' | 'image' | 'staff' | 'system' | null;
  step: Step; detail: Record<string, unknown>;
};

export type Customer = { id: string; tg_first_name: string | null; full_name: string | null; phone: string | null; ai_paused: boolean; is_sample: boolean };

export type Booking = {
  id: string; code: string; starts_at: string; ends_at: string;
  status: 'confirmed' | 'cancelled' | 'completed' | 'no_show'; notes: string | null; reminder_sent: boolean;
  customers: { full_name: string | null; phone: string | null; tg_first_name: string | null } | null;
  services: { name: string } | null;
};

export type Handoff = {
  id: string; created_at: string; reason: string; summary: string | null; status: 'open' | 'resolved';
  resolved_by: string | null; resolved_at: string | null; customer_id: string;
  customers: { tg_first_name: string | null; full_name: string | null; phone: string | null; ai_paused: boolean } | null;
};
