// Supabase Edge Function: AI Weekly Reflection powered by Gemini API
// Deploy with: supabase functions deploy weekly-reflection
// Set secret: supabase secrets set GEMINI_API_KEY=your_key_here
//
// Honesty contract (root-cause audit for #48, section 6 and 9.6):
//  - the function computes the sample coverage itself and refuses to call the
//    model when the week is too thin to support a claim;
//  - the prompt forbids inventing numbers and tells the model what it may not
//    claim;
//  - the response is validated before it is returned.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const FOCUS_CATEGORIES = new Set(["عمل", "دراسة"]);
const MIN_ENTRIES = 5;
const MIN_DAYS = 3;
const MIN_PEAK_HOUR_ENTRIES = 3;
const MIN_PEAK_HOUR_DAYS = 2;

type Entry = {
  date?: string;
  hour?: number;
  category?: string;
  mood?: string;
  text?: string;
};

function computeCoverage(entries: Entry[]) {
  const days = new Set<string>();
  const workHours = new Map<number, number>();
  const workHourDays = new Map<number, Set<string>>();
  const categories = new Map<string, number>();

  for (const e of entries) {
    if (!e || typeof e.date !== "string") continue;
    days.add(e.date);
    const category = typeof e.category === "string" ? e.category : "";
    categories.set(category, (categories.get(category) ?? 0) + 1);
    const hour = typeof e.hour === "number" ? e.hour : null;
    if (hour !== null && FOCUS_CATEGORIES.has(category)) {
      workHours.set(hour, (workHours.get(hour) ?? 0) + 1);
      const set = workHourDays.get(hour) ?? new Set<string>();
      set.add(e.date);
      workHourDays.set(hour, set);
    }
  }

  let peakHour: number | null = null;
  let peakEntries = 0;
  let peakDays = 0;
  for (const hour of [...workHours.keys()].sort((a, b) => a - b)) {
    const count = workHours.get(hour) ?? 0;
    if (count > peakEntries) {
      peakEntries = count;
      peakDays = workHourDays.get(hour)?.size ?? 0;
      peakHour = hour;
    }
  }

  return {
    entries: entries.length,
    days: days.size,
    workStudyEntries: [...workHours.values()].reduce((a, b) => a + b, 0),
    peakHour,
    peakHourEntries: peakEntries,
    peakHourDays: peakDays,
    peakSupported:
      peakHour !== null &&
      peakEntries >= MIN_PEAK_HOUR_ENTRIES &&
      peakDays >= MIN_PEAK_HOUR_DAYS,
    categories: Object.fromEntries(categories),
  };
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

const MAX_BODY_BYTES = 64 * 1024;
const MAX_ENTRIES = 200;
const MAX_GOALS = 50;
const MAX_TEXT_LEN = 300;

function truncate(v: unknown, max = MAX_TEXT_LEN): string {
  return typeof v === "string" ? v.trim().slice(0, max) : "";
}

serve(async (req) => {
  try {
    const rawBody = await req.text();
    if (rawBody.length > MAX_BODY_BYTES) {
      return json({ error: "Payload too large" }, 413);
    }
    const { entries, goals } = JSON.parse(rawBody);
    const list: Entry[] = (Array.isArray(entries) ? entries : [])
      .slice(0, MAX_ENTRIES)
      .map((e) => ({
        date: truncate(e?.date, 16),
        hour: Number.isFinite(Number(e?.hour)) ? Number(e.hour) : 0,
        category: truncate(e?.category, 40),
        mood: truncate(e?.mood, 40),
        text: truncate(e?.text, MAX_TEXT_LEN),
      }));
    const safeGoals = (Array.isArray(goals) ? goals : [])
      .slice(0, MAX_GOALS)
      .map((g) => ({
        title: truncate(g?.title, MAX_TEXT_LEN),
        progress: Number.isFinite(Number(g?.progress)) ? Number(g.progress) : 0,
      }));
    const coverage = computeCoverage(list);

    // Below the minimum: no model call, no invented reflection.
    if (coverage.entries < MIN_ENTRIES || coverage.days < MIN_DAYS) {
      return json({
        insufficientData: true,
        coverage,
        headline: "",
        highlights: [],
        peakInsight: "",
        nextWeekTip: "",
      });
    }

    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) {
      return json({ error: "Missing GEMINI_API_KEY" }, 500);
    }

    const peakRule = coverage.peakSupported
      ? `ذروة التركيز الوحيدة المسموح ذكرها هي الساعة ${coverage.peakHour} لأن عندها ${coverage.peakHourEntries} ساعة عمل/مذاكرة في ${coverage.peakHourDays} أيام.`
      : "ممنوع تذكر أي ساعة ذروة: البيانات مش كفاية (محتاج 3 ساعات عمل/مذاكرة على الأقل في نفس الساعة، في يومين مختلفين). اكتب في peakInsight إن البيانات مش كفاية.";

    const prompt = `أنت مدرب إنتاجية عربي. حلل سجل ساعات الأسبوع والأهداف التالية وأعد ردك بصيغة JSON فقط بالحقول:
{"headline": "عنوان قصير", "highlights": ["إنجاز 1", "إنجاز 2"], "peakInsight": "تحليل ذروة التركيز", "nextWeekTip": "نصيحة عملية للأسبوع القادم"}.

قواعد صارمة (لا تكسرها):
1. ممنوع تأليف أي رقم. كل رقم تكتبه لازم يكون موجود في البيانات تحت أو محسوب منها مباشرة.
2. ممنوع أي نسبة مئوية للتركيز (زي "+55%")؛ التركيز مقياس من 1 إلى 4، فاذكر الفرق المطلق لو احتجت.
3. ${peakRule}
4. متذكرش متوسط نوم أو خطوات أو نشاط: البيانات دي مش موجودة في الرد ده.
5. لو حقل مش عنده بيانات كفاية، سيبه فاضي (""). ممنوع تخترع محتوى عشان تكمّل الشكل.
6. اتكلم بلهجة مصرية بسيطة، من غير مبالغة.

البيانات: ${coverage.entries} ساعة مسجّلة في ${coverage.days} يوم.
توزيع التصنيفات: ${JSON.stringify(coverage.categories)}
الساعات: ${JSON.stringify(list)}
الأهداف: ${JSON.stringify(safeGoals)}`;

    const res = await fetch(
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { responseMimeType: "application/json" },
        }),
      },
    );

    const data = await res.json();
    const raw = data?.candidates?.[0]?.content?.parts?.[0]?.text ?? "{}";

    let parsed: Record<string, unknown> = {};
    try {
      parsed = JSON.parse(raw);
    } catch {
      parsed = {};
    }

    const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");
    const headline = str(parsed.headline);
    const highlights = Array.isArray(parsed.highlights)
      ? parsed.highlights.map(str).filter((s) => s.length > 0)
      : [];
    const peakInsight = str(parsed.peakInsight);
    const nextWeekTip = str(parsed.nextWeekTip);

    // A response with nothing usable is reported as such rather than shown.
    const usable = headline.length > 0 || highlights.length > 0;

    return json({
      insufficientData: !usable,
      coverage,
      headline,
      highlights,
      peakInsight,
      nextWeekTip,
    });
  } catch {
    return json({ error: "Invalid request" }, 400);
  }
});
