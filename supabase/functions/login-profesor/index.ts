import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  try {
    const { email, contrasena } = await req.json();
    if (!email || !contrasena) {
      return new Response(
        JSON.stringify({ error: { codigo: "VALIDATION_ERROR", mensaje: "Email y contraseña obligatorios.", detalles: {} } }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabaseClient = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? ""
    );

    const { data: authData, error: authError } = await supabaseClient.auth.signInWithPassword({
      email: email.trim(),
      password: contrasena,
    });

    if (authError || !authData.session || !authData.user) {
      return new Response(
        JSON.stringify({ error: { codigo: "INVALID_CREDENTIALS", mensaje: "Credenciales incorrectas.", detalles: {} } }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (authData.user.app_metadata?.role !== "profesor") {
      return new Response(
        JSON.stringify({ error: { codigo: "FORBIDDEN", mensaje: "La cuenta no tiene rol de profesor.", detalles: {} } }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const supabaseAuthed = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: `Bearer ${authData.session.access_token}` } } }
    );

    const { data: profesor } = await supabaseAuthed
      .from("profesor")
      .select("id, nombre_usuario")
      .eq("id", authData.user.id)
      .single();

    const { data: factors } = await supabaseAuthed.auth.mfa.listFactors();
    const verifiedTotp = factors?.totp?.find((f) => f.status === "verified");

    return new Response(
      JSON.stringify({
        access_token: authData.session.access_token,
        refresh_token: authData.session.refresh_token,
        expires_in: authData.session.expires_in,
        profesor: profesor ?? { id: authData.user.id, nombre_usuario: email },
        mfa_configurado: Boolean(verifiedTotp),
        factor_id: verifiedTotp?.id ?? null,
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
