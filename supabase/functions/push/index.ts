// Función «push» del club AKA: manda a los móviles los avisos pendientes (tabla avisos).
// GET  ?pub=1           -> clave pública VAPID (la crea la primera vez y la guarda en push_cfg)
// POST {"enviar":true}  -> envía los avisos que aún no se han enviado (la llama la base de datos)
// Usa la clave de servicio que Supabase pone sola en el entorno de la función: nunca sale de aquí.
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type", "Content-Type": "application/json" };
const json = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: CORS });

async function claves() {
  const { data } = await db.from("push_cfg").select("pub,priv").eq("id", 1).maybeSingle();
  if (data) return data;
  const k = webpush.generateVAPIDKeys();
  await db.from("push_cfg").upsert({ id: 1, pub: k.publicKey, priv: k.privateKey }, { onConflict: "id", ignoreDuplicates: true });
  const { data: d2 } = await db.from("push_cfg").select("pub,priv").eq("id", 1).single();
  return d2!;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  try {
    const k = await claves();
    if (req.method === "GET") return json({ pub: k.pub });
    webpush.setVapidDetails("mailto:avilakickboxing@gmail.com", k.pub, k.priv);
    // Se marcan como enviados antes de mandarlos: si llegan dos llamadas a la vez, nadie recibe el aviso dos veces
    const { data: av, error } = await db.rpc("avisos_tomar", { n: 300 });
    if (error) throw error;
    if (!av || !av.length) return json({ enviados: 0 });
    const uids = [...new Set(av.map((a: any) => a.user_id))];
    const { data: subs } = await db.from("push_subs").select("endpoint,user_id,p256dh,auth").in("user_id", uids);
    let ok = 0; const muertas: string[] = [];
    await Promise.all(av.flatMap((a: any) => (subs || []).filter((s: any) => s.user_id === a.user_id).map(async (s: any) => {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          JSON.stringify({ t: a.titulo, b: a.cuerpo, tipo: a.tipo, id: a.id }), { TTL: 86400, urgency: a.tipo === "clase" ? "high" : "normal" });
        ok++;
      } catch (e: any) { if (e && (e.statusCode === 404 || e.statusCode === 410)) muertas.push(s.endpoint); }
    })));
    if (muertas.length) await db.from("push_subs").delete().in("endpoint", muertas);
    return json({ avisos: av.length, enviados: ok });
  } catch (e) {
    console.error(e);
    return json({ error: "no se pudo enviar" }, 500);
  }
});
