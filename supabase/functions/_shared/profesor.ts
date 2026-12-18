// Ayudas para las Edge Functions del panel del profesor.
import { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { crearClienteUsuario } from "./clientes.ts";
import { respuestaError } from "./errores.ts";

/**
 * Comprueba que la petición viene de un profesor. Devuelve su id, o la
 * respuesta de error que hay que devolver.
 */
export async function autenticarProfesor(
  req: Request,
  supabaseAdmin: SupabaseClient,
): Promise<{ profesorId: string } | { error: Response }> {
  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return { error: respuestaError(401, "UNAUTHENTICATED", "Se requiere sesión de profesor.") };
  }
  const supabaseUsuario = crearClienteUsuario(authHeader);
  const { data: userData, error: userError } = await supabaseUsuario.auth.getUser();
  if (userError || !userData.user) {
    return { error: respuestaError(401, "UNAUTHENTICATED", "Sesión inválida o expirada.") };
  }
  const { data: profesor } = await supabaseAdmin
    .from("profesor")
    .select("id")
    .eq("id", userData.user.id)
    .maybeSingle();
  if (!profesor) {
    return { error: respuestaError(403, "FORBIDDEN", "Solo el profesor puede ver estadísticas.") };
  }
  return { profesorId: profesor.id as string };
}

/**
 * Lee un parámetro de la query (GET) o del cuerpo JSON (POST, que es lo que
 * usa `functions.invoke` de supabase_flutter por defecto).
 */
export async function leerParametros(req: Request): Promise<Record<string, unknown>> {
  const url = new URL(req.url);
  const params: Record<string, unknown> = Object.fromEntries(url.searchParams.entries());
  if (req.method === "POST") {
    try {
      const body = await req.json();
      if (body && typeof body === "object" && !Array.isArray(body)) {
        Object.assign(params, body);
      }
    } catch {
      // Sin cuerpo: quedan solo los parámetros de la query.
    }
  }
  return params;
}

/** PostgREST entrega 1000 filas por defecto: lee por páginas hasta el final. */
export async function leerTodo<T>(
  consulta: (desde: number, hasta: number) => PromiseLike<{ data: T[] | null; error: unknown }>,
  tamano = 1000,
): Promise<{ filas: T[]; error: unknown }> {
  const filas: T[] = [];
  for (let desde = 0;; desde += tamano) {
    const { data, error } = await consulta(desde, desde + tamano - 1);
    if (error) return { filas, error };
    filas.push(...(data ?? []));
    if (!data || data.length < tamano) return { filas, error: null };
  }
}
