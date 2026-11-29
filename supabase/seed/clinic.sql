-- SAMPLE DATA (demo only): «عيادة تجريبية» — dental clinic. The assistant never gives medical advice.
insert into public.dataset_templates (name, business, services, hours) values (
'clinic',
$json${
  "name": "عيادة تجريبية",
  "type": "عيادة أسنان",
  "timezone": "Asia/Hebron",
  "language_style": "Levantine Arabic (Palestinian), warm, calm and reassuring; never gives medical advice",
  "address": "نابلس – شارع فيصل، مجمع الشفاء الطبي، الطابق الأول (عنوان تجريبي)",
  "phone_display": "09-000-0000 (رقم تجريبي)",
  "booking_policy": "المواعيد بالحجز المسبق. يرجى الحضور قبل 10 دقائق وإحضار أي صور أشعة سابقة. الحالات الطارئة بتتواصل مع العيادة مباشرة.",
  "cancellation_policy": "الإلغاء مجاني حتى 4 ساعات قبل الموعد.",
  "cancellation_min_hours": 4,
  "payment_methods": "نقداً أو بطاقة بنكية. بنقبل بعض شركات التأمين، اسأل الفريق عن شركتك.",
  "handoff_message": "تم تحويل سؤالك لفريق العيادة، رح يتواصل معك موظف بأقرب وقت. إذا الحالة طارئة اتصل بالعيادة مباشرة.",
  "faq": [
    {"q": "شو بيشمل الفحص الدوري؟", "a": "فحص سريري للأسنان واللثة وخطة علاج مقترحة. صور الأشعة إذا لزمت بتنحسب لحالها."},
    {"q": "قديش بياخد تنظيف الأسنان؟", "a": "حوالي 45 دقيقة، وبينصح فيه كل 6 شهور."},
    {"q": "بتقبلوا تأمين؟", "a": "بنتعامل مع بعض شركات التأمين. الفريق بيأكدلك إذا شركتك مشمولة."},
    {"q": "في طبيبة؟", "a": "نعم، عنا طبيب وطبيبة. اذكر تفضيلك عند الحجز."},
    {"q": "بتعالجوا الأطفال؟", "a": "نعم، من عمر 4 سنين فما فوق."},
    {"q": "عندي وجع قوي، شو أعمل؟", "a": "ما بنقدر نعطي نصيحة طبية بالمحادثة. للحالات الطارئة اتصل بالعيادة مباشرة أو توجه لأقرب طوارئ."},
    {"q": "في موقف؟", "a": "في موقف مجاني للمراجعين تحت المجمع."},
    {"q": "قديش سعر تبييض الأسنان؟", "a": "التبييض بيتحدد بعد فحص واستشارة، احجز استشارة أول."},
    {"q": "بتشتغلوا الجمعة؟", "a": "لا، الجمعة عطلة."}
  ]
}$json$::jsonb,
$json$[
  {"name": "فحص أسنان دوري", "description": "فحص شامل للأسنان واللثة مع خطة علاج مقترحة.", "duration_min": 30, "price_display": "80 ₪", "bookable": true, "aliases": "فحص كشف check-up checkup exam examination"},
  {"name": "تنظيف أسنان", "description": "تنظيف وإزالة الجير وتلميع.", "duration_min": 45, "price_display": "150 ₪", "bookable": true, "aliases": "تنظيف جير cleaning scaling"},
  {"name": "استشارة", "description": "استشارة مع الطبيب لتقييم الحالة (تقويم، تبييض، تركيبات). بدون نصيحة طبية بالمحادثة.", "duration_min": 20, "price_display": "50 ₪ (بتنخصم إذا بلشت العلاج)", "bookable": true, "aliases": "استشاره تقويم تبييض consultation"}
]$json$::jsonb,
$json$[
  {"weekday": 0, "open": "10:00", "close": "18:00", "break_start": "14:00", "break_end": "15:00"},
  {"weekday": 1, "open": "10:00", "close": "18:00", "break_start": "14:00", "break_end": "15:00"},
  {"weekday": 2, "open": "10:00", "close": "18:00", "break_start": "14:00", "break_end": "15:00"},
  {"weekday": 3, "open": "10:00", "close": "18:00", "break_start": "14:00", "break_end": "15:00"},
  {"weekday": 4, "open": "10:00", "close": "16:00", "break_start": "13:00", "break_end": "13:30"},
  {"weekday": 5, "closed": true},
  {"weekday": 6, "open": "10:00", "close": "18:00", "break_start": "14:00", "break_end": "15:00"}
]$json$::jsonb
) on conflict (name) do update set business = excluded.business, services = excluded.services, hours = excluded.hours;
