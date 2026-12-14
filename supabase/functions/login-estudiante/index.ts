import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const { nombre_usuario } = await req.json();
    if (!nombre_usuario || typeof nombre_usuario !== "string") {
      return new Response(
        JSON.stringify({ error: { codigo: "VALIDATION_ERROR", mensaje: "El campo nombre_usuario es obligatorio.", detalles: {} } }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const cleanUsername = nombre_usuario.trim().toLowerCase();

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const { data: estudiante, error: dbError } = await supabaseAdmin
      .from("estudiante")
      .select("id, nombre_usuario, curso_id, coins, activo, mazo_inicial_entregado")
      .eq("nombre_usuario", cleanUsername)
      .single();

    if (dbError || !estudiante || !estudiante.activo) {
      return new Response(
        JSON.stringify({ error: { codigo: "USER_NOT_FOUND", mensaje: "No existe una cuenta con ese nombre de usuario.", detalles: {} } }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const technicalEmail = `${cleanUsername}@students.clashofwords.local`;
    const technicalPassword = `${Deno.env.get("STUDENT_AUTH_SECRET")}_${cleanUsername}`;

    const supabaseClient = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? ""
    );

    const { data: authData, error: authError } = await supabaseClient.auth.signInWithPassword({
      email: technicalEmail,
      password: technicalPassword,
    });

    if (authError || !authData.session) {
      return new Response(
        JSON.stringify({ error: { codigo: "INVALID_CREDENTIALS", mensaje: "No se pudo iniciar sesión.", detalles: {} } }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    return new Response(
      JSON.stringify({
        access_token: authData.session.access_token,
        refresh_token: authData.session.refresh_token,
        expires_in: authData.session.expires_in,
        estudiante: {
          id: estudiante.id,
          nombre_usuario: estudiante.nombre_usuario,
          curso_id: estudiante.curso_id,
          coins: estudiante.coins,
        },
        mazo_inicial_pendiente: !estudiante.mazo_inicial_entregado,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ error: { codigo: "INTERNAL_ERROR", mensaje: String(err), detalles: {} } }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
