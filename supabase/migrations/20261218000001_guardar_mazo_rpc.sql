-- ============================================================================
-- Clash of Words - Función transaccional para guardar/actualizar mazos (API-13)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.guardar_mazo(
  p_mazo_id uuid,
  p_estudiante_id uuid,
  p_nombre text,
  p_initial_effect_id text,
  p_cartas jsonb
)
RETURNS TABLE (
  id uuid,
  nombre text,
  initial_effect_id text,
  activo boolean,
  actualizado_en timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_dueno uuid;
BEGIN
  SELECT m.estudiante_id
  INTO v_dueno
  FROM public.mazo m
  WHERE m.id = p_mazo_id
  FOR UPDATE;

  IF v_dueno IS NOT NULL AND v_dueno <> p_estudiante_id THEN
    RAISE EXCEPTION 'FORBIDDEN_DECK_OWNER' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.mazo (
    id,
    estudiante_id,
    nombre,
    initial_effect_id,
    activo,
    actualizado_en
  )
  VALUES (
    p_mazo_id,
    p_estudiante_id,
    trim(p_nombre),
    p_initial_effect_id,
    false,
    now()
  )
  -- Se nombra la constraint porque `ON CONFLICT (id)` choca con la columna
  -- `id` de RETURNS TABLE ("column reference id is ambiguous").
  ON CONFLICT ON CONSTRAINT mazo_pkey DO UPDATE SET
    nombre = EXCLUDED.nombre,
    initial_effect_id = EXCLUDED.initial_effect_id,
    actualizado_en = now();

  DELETE FROM public.mazo_carta mc
  WHERE mc.mazo_id = p_mazo_id;

  INSERT INTO public.mazo_carta (mazo_id, carta_id, cantidad)
  SELECT p_mazo_id, x.carta_id, x.cantidad
  FROM jsonb_to_recordset(p_cartas) AS x(carta_id text, cantidad int);

  RETURN QUERY
  SELECT m.id, m.nombre, m.initial_effect_id, m.activo, m.actualizado_en
  FROM public.mazo m
  WHERE m.id = p_mazo_id;
END;
$$;

REVOKE ALL ON FUNCTION public.guardar_mazo(uuid, uuid, text, text, jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.guardar_mazo(uuid, uuid, text, text, jsonb)
  TO service_role;

-- El estudiante puede borrar sus propios mazos desde la app (API-12, CU-05).
-- mazo_carta se borra en cascada.
DROP POLICY IF EXISTS "mazo_delete_propio" ON public.mazo;
CREATE POLICY "mazo_delete_propio" ON public.mazo
  FOR DELETE TO authenticated
  USING (estudiante_id = auth.uid());