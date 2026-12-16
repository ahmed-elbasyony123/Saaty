// Supabase Edge Function: AI Weekly Reflection powered by Gemini API
// Deploy with: supabase functions deploy weekly-reflection
// Set secret: supabase secrets set GEMINI_API_KEY=your_key_here

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

serve(async (req) => {
  try {
    const { entries, goals } = await req.json();
    const apiKey = Deno.env.get("GEMINI_API_KEY");
    if (!apiKey) {
      return new Response(JSON.stringify({ error: "Missing GEMINI_API_KEY" }), {
        status: 500,
        headers: { "Content-Type": "application/json" },
      });
    }

    const prompt = `أنت مدرب إنتاجية عربي ذكي. حلل سجل ساعات الأسبوع والأهداف التالية وأعد ردك بصيغة JSON فقط بالحقول:
    {"headline": "عنوان قصير", "highlights": ["إنجاز 1", "إنجاز 2", "إنجاز 3"], "peakInsight": "تحليل ذروة التركيز", "nextWeekTip": "نصيحة عملية للأسبوع القادم"}.
    الساعات: ${JSON.stringify(entries)}
    الأهداف: ${JSON.stringify(goals)}`;

    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { responseMimeType: "application/json" },
        }),
      },
    );

    const data = await res.json();
    const text = data?.candidates?.[0]?.content?.parts?.[0]?.text ?? "{}";
    return new Response(text, {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }
});
