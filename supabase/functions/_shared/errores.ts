import { corsHeaders } from "./cors.ts";

export function respuestaJson(datos: unknown, status = 200): Response {
  return new Response(JSON.stringify(datos), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

export function respuestaError(
  status: number,
  codigo: string,
  mensaje: string,
  detalles: Record<string, unknown> = {},
): Response {
  return respuestaJson(
    {
      error: {
        codigo,
        mensaje,
        detalles,
      },
    },
    status,
  );
}
