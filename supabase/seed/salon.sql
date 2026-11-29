-- SAMPLE DATA (demo only): «صالون تجريبي» — beauty salon
insert into public.dataset_templates (name, business, services, hours) values (
'salon',
$json${
  "name": "صالون تجريبي",
  "type": "صالون تجميل",
  "timezone": "Asia/Hebron",
  "language_style": "Levantine Arabic (Palestinian), friendly, light and warm",
  "address": "بيت لحم – شارع المهد، بجانب صيدلية النور (عنوان تجريبي)",
  "phone_display": "02-111-1111 (رقم تجريبي)",
  "booking_policy": "المواعيد بالحجز المسبق. إذا تأخرتِ أكثر من 15 دقيقة ممكن ينتقل الموعد.",
  "cancellation_policy": "الإلغاء مجاني حتى ساعتين قبل الموعد.",
  "cancellation_min_hours": 2,
  "payment_methods": "نقداً أو بطاقة بنكية.",
  "handoff_message": "تم تحويل طلبك لفريق الصالون، رح ترد عليكِ وحدة من الموظفات قريباً 🌸",
  "faq": [
    {"q": "بقدر أبعت صورة للقصة اللي بدي ياها؟", "a": "أكيد، ابعتي الصورة هون وبنحجزلك موعد قص، والكوافيرة بتشوفها معك بالموعد."},
    {"q": "شو المنتجات اللي بتستعملوها لتنظيف البشرة؟", "a": "منتجات طبية مناسبة لكل أنواع البشرة. إذا عندك حساسية احكيلنا قبل الموعد."},
    {"q": "مكياج العروس كيف بينحجز؟", "a": "مكياج العروس بيحتاج تنسيق خاص وتجربة مسبقة، فبنحولك لفريق الصالون مباشرة."},
    {"q": "في عروض؟", "a": "العروض بتنعلن على صفحتنا. حالياً ما في عرض فعال."},
    {"q": "الصالون نسائي فقط؟", "a": "نعم، الصالون نسائي بالكامل."},
    {"q": "قديش بياخد قص الشعر؟", "a": "حوالي 45 دقيقة مع السشوار."},
    {"q": "بتصبغوا شعر؟", "a": "الصبغة حالياً بالتنسيق مع الفريق لأنها بتعتمد على طول الشعر ولونه، اطلبي موظفة."},
    {"q": "بتشتغلوا يوم الثلاثاء؟", "a": "لا، الثلاثاء عطلة الصالون."},
    {"q": "في موقف؟", "a": "في مواقف على الشارع جنب الصالون."}
  ]
}$json$::jsonb,
$json$[
  {"name": "قص شعر", "description": "قص وتصفيف مع سشوار.", "duration_min": 45, "price_display": "60 ₪", "bookable": true, "aliases": "قص قصة قصه شعر haircut hair cut"},
  {"name": "تنظيف بشرة", "description": "تنظيف عميق للبشرة مع ماسك مناسب.", "duration_min": 60, "price_display": "120 ₪", "bookable": true, "aliases": "تنظيف بشره وجه facial skin cleaning"},
  {"name": "مكياج سهرة", "description": "مكياج سهرة أو مناسبة.", "duration_min": 60, "price_display": "150 ₪", "bookable": true, "aliases": "مكياج ميكب سهره makeup make-up"},
  {"name": "مكياج عروس", "description": "باقة العروس مع تجربة مسبقة، بالتنسيق مع الفريق.", "duration_min": 120, "price_display": "من 600 ₪ حسب الباقة", "bookable": false, "aliases": "عروس عروسه bridal bride"}
]$json$::jsonb,
$json$[
  {"weekday": 0, "open": "10:00", "close": "20:00", "break_start": "15:00", "break_end": "15:30"},
  {"weekday": 1, "open": "10:00", "close": "20:00", "break_start": "15:00", "break_end": "15:30"},
  {"weekday": 2, "closed": true},
  {"weekday": 3, "open": "10:00", "close": "20:00", "break_start": "15:00", "break_end": "15:30"},
  {"weekday": 4, "open": "10:00", "close": "20:00", "break_start": "15:00", "break_end": "15:30"},
  {"weekday": 5, "open": "12:00", "close": "20:00"},
  {"weekday": 6, "open": "10:00", "close": "20:00", "break_start": "15:00", "break_end": "15:30"}
]$json$::jsonb
) on conflict (name) do update set business = excluded.business, services = excluded.services, hours = excluded.hours;
