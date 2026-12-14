import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return new Response(
        JSON.stringify({ error: { codigo: "UNAUTHENTICATED", mensaje: "Falta token de sesión.", detalles: {} } }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabaseUser = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: authHeader } } }
    );

    const { data: { user }, error: userError } = await supabaseUser.auth.getUser();
    if (userError || !user) {
      return new Response(
        JSON.stringify({ error: { codigo: "UNAUTHENTICATED", mensaje: "Sesión inválida.", detalles: {} } }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (user.app_metadata?.role !== "profesor") {
      return new Response(
        JSON.stringify({ error: { codigo: "FORBIDDEN", mensaje: "Solo profesores pueden crear estudiantes.", detalles: {} } }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { nombre_usuario, curso_id } = await req.json();
    if (!nombre_usuario || !curso_id) {
      return new Response(
        JSON.stringify({ error: { codigo: "VALIDATION_ERROR", mensaje: "nombre_usuario y curso_id son obligatorios.", detalles: {} } }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const cleanUsername = nombre_usuario.trim().toLowerCase();

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const { data: curso } = await supabaseAdmin
      .from("curso")
      .select("id")
      .eq("id", curso_id)
      .eq("profesor_id", user.id)
      .single();

    if (!curso) {
      return new Response(
        JSON.stringify({ error: { codigo: "COURSE_NOT_FOUND", mensaje: "El curso no existe o no te pertenece.", detalles: {} } }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const technicalEmail = `${cleanUsername}@students.clashofwords.local`;
    const technicalPassword = `${Deno.env.get("STUDENT_AUTH_SECRET")}_${cleanUsername}`;

    const { data: createdAuth, error: authCreateError } = await supabaseAdmin.auth.admin.createUser({
      email: technicalEmail,
      password: technicalPassword,
      email_confirm: true,
      app_metadata: { role: "estudiante" },
    });

    if (authCreateError || !createdAuth.user) {
      return new Response(
        JSON.stringify({ error: { codigo: "USERNAME_TAKEN", mensaje: "Ese nombre de usuario ya está en uso.", detalles: {} } }),
        { status: 409, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { data: estudiante, error: insertError } = await supabaseAdmin
      .from("estudiante")
      .insert({
        id: createdAuth.user.id,
        curso_id,
        nombre_usuario: cleanUsername,
        coins: 100,
      })
      .select("id, nombre_usuario, curso_id, coins")
      .single();

    if (insertError) {
      await supabaseAdmin.auth.admin.deleteUser(createdAuth.user.id);
      throw insertError;
    }

    return new Response(JSON.stringify(estudiante), {
      status: 201,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ error: { codigo: "INTERNAL_ERROR", mensaje: String(err), detalles: {} } }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
